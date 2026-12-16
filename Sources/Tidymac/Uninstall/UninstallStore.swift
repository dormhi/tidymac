import AppKit

@MainActor
final class UninstallStore: ObservableObject {
    enum Selection: Hashable { case app(String), orphan(String) }

    @Published private(set) var apps: [InstalledApp] = []
    @Published private(set) var orphans: [AppUninstaller.Orphan] = []
    @Published private(set) var isLoading = false
    @Published var selection: Selection?
    @Published private(set) var files: [AppFile] = []
    @Published private(set) var loadingFiles = false
    @Published var checked: Set<String> = []
    @Published private(set) var progressCard: CleaningProgress?
    @Published var message: String?
    @Published private(set) var loadedAt: Date?

    /// Kaldırma bitince: "ne doldu" başlangıç noktası ve disk göstergeleri yenilensin.
    var onRemoved: (() -> Void)?
    private var loadToken = 0

    var selectedApp: InstalledApp? {
        if case .app(let id) = selection { return apps.first { $0.id == id } }
        return nil
    }
    var selectedOrphan: AppUninstaller.Orphan? {
        if case .orphan(let id) = selection { return orphans.first { $0.id == id } }
        return nil
    }
    var checkedFiles: [AppFile] { files.filter { checked.contains($0.id) } }
    var checkedSize: Int64 { checkedFiles.reduce(0) { $0 + $1.size } }

    func loadIfNeeded() async {
        if loadedAt == nil { await load() }
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        loadToken += 1
        let token = loadToken
        let found = await Task.detached(priority: .userInitiated) { AppUninstaller.installedApps() }.value
        apps = found
        AppUninstaller.installedTeamIDs = found.compactMap { a in a.teamID.map { (a.bundleID, $0) } }
        AppUninstaller.installedNameKeys = found.map { ($0.bundleID, $0.nameKeys) }
        isLoading = false
        loadedAt = Date()
        // Boyutlar ve kalıntılar arkadan gelir: liste hemen görünsün.
        Task {
            let ors = await Task.detached(priority: .utility) { () -> [AppUninstaller.Orphan] in
                AppUninstaller.orphans(installed: found).map { o in
                    var o = o
                    o.files = AppUninstaller.measure(o.files)
                    return o
                }.filter { $0.size >= 1_000_000 }.sorted { $0.size > $1.size }
            }.value
            guard token == loadToken else { return }
            orphans = ors
        }
        await withTaskGroup(of: (String, Int64).self) { group in
            var next = 0
            func add() {
                let app = found[next]
                next += 1
                group.addTask(priority: .background) { (app.id, DirectorySizer.allocatedSize(app.url.path)) }
            }
            for _ in 0..<min(2, found.count) { add() }
            var pending: [String: Int64] = [:]
            var last = Date()
            while let (id, size) = await group.next() {
                guard token == loadToken else { group.cancelAll(); return }
                pending[id] = size
                if Date().timeIntervalSince(last) > 0.5 || next >= found.count {
                    for (pid, s) in pending { if let i = apps.firstIndex(where: { $0.id == pid }) { apps[i].bundleSize = s } }
                    pending = [:]
                    last = Date()
                }
                if next < found.count { add() }
            }
            for (pid, s) in pending { if let i = apps.firstIndex(where: { $0.id == pid }) { apps[i].bundleSize = s } }
        }
    }

    func select(_ sel: Selection) {
        guard sel != selection else { return }
        selection = sel
        files = []
        checked = []
        loadingFiles = true
        let app = selectedApp
        let orphan = selectedOrphan
        Task {
            let measured: [AppFile] = await Task.detached(priority: .userInitiated) {
                if let app { return AppUninstaller.measure(AppUninstaller.files(for: app)) }
                if let orphan { return orphan.files }
                return []
            }.value
            guard selection == sel else { return }
            files = measured.sorted { ($0.kind.rawValue, -$0.size) < ($1.kind.rawValue, -$1.size) }
            // Ad eşleşmeleri ve çok yeni kalıntılar ön seçili gelmez: kullanıcı bakıp karar verir.
            let freshOrphan = (orphan?.idleDays ?? 999) < 30
            checked = Set(files.filter { $0.preselected && !freshOrphan }.map(\.id))
            loadingFiles = false
        }
    }

    func toggle(_ f: AppFile) {
        if checked.contains(f.id) { checked.remove(f.id) } else { checked.insert(f.id) }
    }

    func remove(toTrash: Bool) async {
        let targets = checkedFiles
        guard !targets.isEmpty, progressCard == nil else { return }
        let app = selectedApp
        var card = CleaningProgress(total: targets.count, toTrash: toTrash, goal: targets.reduce(0) { $0 + $1.size })
        card.current = app?.name ?? selectedOrphan?.bundleID ?? ""
        progressCard = card
        let removingBundle = targets.contains { $0.kind == .bundle }
        let result = await AppUninstaller.remove(removingBundle ? app : nil, files: targets, toTrash: toTrash)
        progressCard?.done = result.removed
        progressCard?.freed = result.freed
        progressCard?.phase = .refreshing

        let name = app?.name ?? selectedOrphan?.bundleID ?? ""
        if result.failed.isEmpty {
            message = L("\(name) kaldırıldı: \(result.removed) öğe, \(Fmt.bytes(result.freed)).",
                        "Removed \(name): \(result.removed) items, \(Fmt.bytes(result.freed)).",
                        "\(name) удалено: объектов \(result.removed), \(Fmt.bytes(result.freed)).")
        } else {
            message = L("\(result.removed) öğe kaldırıldı; \(result.failed.count) öğe kaldırılamadı\(result.cancelledAdmin ? " (yönetici izni verilmedi)" : ""): \(result.failed.prefix(3).joined(separator: ", "))",
                        "Removed \(result.removed) items; \(result.failed.count) couldn't be removed\(result.cancelledAdmin ? " (administrator permission was not given)" : ""): \(result.failed.prefix(3).joined(separator: ", "))",
                        "Удалено объектов: \(result.removed); не удалось удалить: \(result.failed.count)\(result.cancelledAdmin ? " (права администратора не предоставлены)" : ""): \(result.failed.prefix(3).joined(separator: ", "))")
        }
        selection = nil
        files = []
        checked = []
        await load()
        progressCard = nil
        onRemoved?()
    }
}
