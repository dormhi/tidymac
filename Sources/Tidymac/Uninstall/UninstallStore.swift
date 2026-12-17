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
    /// Tam kaldırma: modelin kararları (dosya yolu → karar), ilerleme ve tam taraması yapılmış uygulamalar.
    @Published private(set) var verdicts: [String: BrainVerdict] = [:]
    @Published private(set) var fullProgress: FullProgress?
    @Published private(set) var fullDone: Set<String> = []
    @Published private(set) var modelReady = false
    @Published private(set) var feedbackResults: [String: AIFeedback.Outcome] = [:]
    @Published private(set) var feedbackBusy: Set<String> = []

    struct FullProgress: Equatable {
        var done = 0
        var total = 0
    }

    /// Modelin bakacağı en fazla öğe (her biri ~0,6 s).
    static let fullReviewLimit = 60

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
        if !modelReady {
            modelReady = await Task.detached(priority: .utility) { ModelBrain.isModelUsable }.value
        }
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
        verdicts = [:]
        feedbackResults = [:]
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

    var isFullBusy: Bool { fullProgress != nil }

    /// Tam kaldırma: kuralların bakmadığı yerleri arar, bulunanları ve ad eşleşmelerini modele sordurur. Yalnızca
    /// kimliğiyle eşleşen ve modelin "silinebilir, kişisel değil" dediği ek bulgular seçili gelir; gerisini kullanıcı seçer.
    func fullUninstall() async {
        guard let app = selectedApp, let sel = selection, modelReady, fullProgress == nil, !loadingFiles else { return }
        fullProgress = FullProgress()
        let known = files
        let deep: [AppFile] = await Task.detached(priority: .userInitiated) {
            AppUninstaller.measure(AppUninstaller.deepFiles(for: app, known: known))
        }.value
        guard selection == sel else { fullProgress = nil; return }
        files += deep.sorted { ($0.kind.rawValue, -$0.size) < ($1.kind.rawValue, -$1.size) }
        fullDone.insert(app.id)
        // macOS'un gizli önbellek klasöründeki kimlik adlı klasörler önbellektir: kural seçer.
        for f in deep where f.skipModel && f.match == .bundleID { checked.insert(f.id) }

        let review = Array((deep.filter { !$0.skipModel } + known.filter { $0.match == .name })
            .filter { !AppUninstaller.isHomeConfigDir($0.path) }
            .sorted { $0.size > $1.size }.prefix(Self.fullReviewLimit))
        fullProgress = FullProgress(done: 0, total: review.count)
        let lang = Lang.current
        for f in review {
            guard selection == sel else { fullProgress = nil; return }
            let q = BrainQuery(path: Fmt.displayPath(f.path), context: AIReview.context(for: f, appName: app.name, language: lang))
            if let v = await ModelBrain.shared.classify(q, language: lang), selection == sel {
                var v = v
                AIFeedback.applyMemory(path: f.path, to: &v)
                v.reason = Self.uninstallReason(v, appName: app.name)
                verdicts[f.id] = v
                if Self.modelMaySelect(f, v) { checked.insert(f.id) }
            }
            fullProgress?.done += 1
        }
        guard selection == sel else { fullProgress = nil; return }
        let extra = deep.reduce(Int64(0)) { $0 + $1.size }
        message = deep.isEmpty
            ? L("Tam kaldırma: \(app.name) için başka bir yerde kalıntı bulunmadı.", "Full uninstall: no other leftovers of \(app.name) were found.", "Полное удаление: других остатков \(app.name) не найдено.")
            : L("Tam kaldırma: \(deep.count) ek öğe bulundu (\(Fmt.bytes(extra))). Listeye bak, onaylayınca silinir.",
                "Full uninstall: found \(deep.count) more items (\(Fmt.bytes(extra))). Check the list; nothing is deleted until you confirm.",
                "Полное удаление: найдено ещё \(deep.count) объектов (\(Fmt.bytes(extra))). Проверьте список; ничего не удаляется без подтверждения.")
        fullProgress = nil
    }

    /// Model yalnızca kimlikle eşleşen ek bulguyu seçebilir; kurulum dosyaları, ad eşleşmeleri ve kişisel veri hep kullanıcıda.
    static func modelMaySelect(_ f: AppFile, _ v: BrainVerdict) -> Bool {
        f.deep && f.match == .bundleID && f.kind != .installers && v.safeToDelete && !v.personal
    }

    var allChecked: Bool { !files.isEmpty && checked.count == files.count }

    /// "Tümünü seç": ad eşleşmeleri ve ek bulgular dahil her şey; silmeden önce onay penceresi yine çıkar.
    func toggleAll() {
        checked = allChecked ? [] : Set(files.map(\.id))
    }

    /// Modelin gerekçesi temizlik için yazılmış ("önbellek değil, silinmez"). Kaldırırken uygulama verisi zaten gidecek
    /// şeydir: kullanıcıya ne kaybedeceğini söyleyen bir cümle gösterilir.
    static func uninstallReason(_ v: BrainVerdict, appName: String) -> String {
        guard v.kind == "app_data", !v.safeToDelete else { return v.reason }
        return L("\(appName) uygulamasının kendi verisi (ayarlar, hesap, indirdiklerin); silersen geri gelmez. Uygulamayı bir daha kullanmayacaksan silebilirsin.",
                 "\(appName)'s own data (settings, account, downloaded content); it can't be brought back once deleted. Delete it if you won't use the app again.",
                 "Собственные данные \(appName) (настройки, аккаунт, загруженное); после удаления не вернуть. Удаляйте, если больше не будете пользоваться приложением.")
    }

    /// Belirsiz karar (sarı ünlem): model silinebilir dedi ama seçilmedi, ya da güvenlik kuralı kararı değiştirdi.
    func isUncertain(_ f: AppFile) -> Bool {
        guard let v = verdicts[f.id], feedbackResults[f.id] == nil else { return false }
        return v.source == .gate || (v.safeToDelete != checked.contains(f.id))
    }

    func sendFeedback(_ f: AppFile, claim: AIFeedback.Claim, note: String) async {
        guard !feedbackBusy.contains(f.id) else { return }
        feedbackBusy.insert(f.id)
        defer { feedbackBusy.remove(f.id) }
        guard let out = await AIFeedback.recheck(path: f.path, inUse: false, lastUsed: f.modified, previous: verdicts[f.id],
                                                  claim: claim, note: note, language: Lang.current) else { return }
        feedbackResults[f.id] = out
        verdicts[f.id] = out.verdict
        if claim == .keep { checked.remove(f.id) } else if out.agrees { checked.insert(f.id) }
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
        verdicts = [:]
        feedbackResults = [:]
        await load()
        progressCard = nil
        onRemoved?()
    }
}
