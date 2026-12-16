import AppKit

@MainActor
final class StorageStore: ObservableObject {
    enum Scope: String, CaseIterable, Identifiable {
        case disk, home, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .disk: L("Tüm Disk", "Entire Disk", "Весь диск")
            case .home: L("Ev Klasörü", "Home Folder", "Домашняя папка")
            case .custom: L("Klasör…", "Folder…", "Папка…")
            }
        }
    }

    @Published var scope: Scope = .disk
    @Published var customURL: URL?
    @Published private(set) var root: FileNode?
    @Published var focus: FileNode?
    @Published var selection: FileNode?
    @Published private(set) var isScanning = false
    @Published private(set) var expanding = false
    @Published private(set) var progress = ScanProgress()
    @Published private(set) var version = 0
    @Published var lastError: String?
    @Published private(set) var scannedAt: Date?
    @Published private(set) var adminScanning = false
    /// Son taramada yönetici taraması yapıldı mı (banner bir daha önerilmesin).
    @Published private(set) var adminDone = false

    private var token: CancelToken?
    /// Haritadan silinen her şey Akıllı Temizlik'e "kullanıcı bunu temizledi" kararı olarak gider.
    var onUserDeleted: (([UserCleanRecord]) -> Void)?

    var scanPath: String? {
        switch scope {
        case .disk:
            let data = SafetyClassifier.dataPrefix
            return FileManager.default.fileExists(atPath: data) ? data : "/"
        case .home: return NSHomeDirectory()
        case .custom: return customURL?.path
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("Tara", "Scan", "Сканировать")
        if panel.runModal() == .OK, let url = panel.url {
            customURL = url
            scope = .custom
            startScan()
        }
    }

    func startScan() {
        guard let path = scanPath else { chooseFolder(); return }
        cancel()
        let token = CancelToken()
        self.token = token
        isScanning = true
        progress = ScanProgress()
        selection = nil
        focus = nil
        root = nil
        adminDone = false
        let isDisk = scope == .disk

        Task.detached(priority: .userInitiated) {
            let result = DiskScanner.scan(path: path, token: token) { p in
                Task { @MainActor [weak self] in
                    guard let self, self.token === token else { return }
                    self.progress = p
                }
            }
            if let result, isDisk {
                // macOS'un mühürlü sistem birimi ayrı bir birim: onu da tarayıp haritaya ekle.
                if let system = SystemVolume.scan(token: token) {
                    system.parent = result
                    result.children.append(system)
                    result.size += system.size
                    result.fileCount += system.fileCount
                }
                // Taranan toplam ile kapsayıcının dolu alanı arasındaki fark: snapshot'lar, swap, okunamayan alanlar vs.
                let used = DiskReader.read().used
                let hidden = used - result.size
                if hidden > 500_000_000 {
                    let pseudo = FileNode(name: L("Sistem ve gizli veriler", "System and hidden data", "Системные и скрытые данные"), kind: .unscanned, size: hidden)
                    pseudo.parent = result
                    result.children.append(pseudo)
                    result.children.sort { $0.size > $1.size }
                }
            }
            await MainActor.run { [weak self] in
                guard let self, self.token === token else { return }
                self.isScanning = false
                self.root = result
                self.focus = result
                self.scannedAt = Date()
                self.version += 1
            }
        }
    }

    /// Yalnızca root'un okuyabildiği klasörleri yönetici parolasıyla tarar ve haritadaki boşlukları doldurur.
    func adminScan() {
        guard let root, !adminScanning, !root.deniedPaths.isEmpty else { return }
        adminScanning = true
        let paths = root.deniedPaths
        Task {
            let outcome = await AdminScan.run(paths: paths)
            adminScanning = false
            guard self.root === root else { return }
            switch outcome {
            case .done(let results):
                let pseudo = root.children.first { $0.kind == .unscanned }
                let added = AdminScan.graft(results, into: root)
                if let pseudo {
                    // Yeni ölçülen bayt "gizli veriler" tahmininden düşülür; toplam değişmez.
                    let take = min(pseudo.size, max(0, added))
                    pseudo.size -= take
                    root.size -= take
                    if pseudo.size < 100_000_000 {
                        root.size -= pseudo.size
                        root.children.removeAll { $0 === pseudo }
                    }
                    root.children.sort { $0.size > $1.size }
                }
                root.deniedPaths = []
                adminDone = true
                version += 1
            case .cancelled:
                break
            case .failed(let message):
                lastError = L("Yönetici taraması başarısız: \(message)", "Administrator scan failed: \(message)", "Сканирование от имени администратора не удалось: \(message)")
            }
        }
    }

    /// Belirli bir klasörü tarar (Genel Bakış'tan gelen istekler için).
    func scan(path: String) {
        if path == NSHomeDirectory() {
            scope = .home
        } else {
            customURL = URL(fileURLWithPath: path)
            scope = .custom
        }
        startScan()
    }

    func cancel() {
        token?.cancel()
        token = nil
        isScanning = false
    }

    func open(_ node: FileNode) {
        guard node.kind == .directory else { return }
        if node.isCollapsed {
            expand(node)
        } else if !node.children.isEmpty {
            focus = node
            selection = nil
        }
    }

    func goUp() {
        if let parent = focus?.parent {
            selection = focus
            focus = parent
        }
    }

    /// Bellekten atılmış küçük klasörü ayrıntılı olarak yeniden tarar.
    private func expand(_ node: FileNode) {
        guard !expanding else { return }
        expanding = true
        let path = node.path
        Task.detached(priority: .userInitiated) {
            let fresh = DiskScanner.scan(path: path, pruneBelow: 0, fileThreshold: 0,
                                         token: CancelToken()) { _ in }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.expanding = false
                guard let fresh else { return }
                node.children = fresh.children
                node.children.forEach { $0.parent = node }
                node.isCollapsed = false
                self.version += 1
                if !node.children.isEmpty {
                    self.focus = node
                    self.selection = nil
                }
            }
        }
    }

    func reveal(_ node: FileNode) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: node.path)])
    }

    func delete(_ node: FileNode, permanently: Bool) {
        guard node.isDeletable else { return }
        let url = URL(fileURLWithPath: node.path)
        let size = node.size
        // Büyük bir klasörü (node_modules gibi) kalıcı silmek saniyeler sürebilir: arayüz donmasın diye arka planda.
        Task {
            let (message, learned): (String?, UserCleanRecord?) = await Task.detached(priority: .userInitiated) {
                // Silmeden önce: tarihler hâlâ okunabilirken Akıllı Temizlik için kararı çıkar.
                let record = SmartUserLearning.storageDeletion(path: url.path, size: size)
                do {
                    if permanently {
                        try FileManager.default.removeItem(at: url)
                    } else {
                        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    }
                    return (nil, record)
                } catch {
                    return (error.localizedDescription, nil)
                }
            }.value
            if let learned { onUserDeleted?([learned]) }
            if let message {
                lastError = L("\(node.displayName) silinemedi: \(message)", "Couldn't delete \(node.displayName): \(message)", "Не удалось удалить \(node.displayName): \(message)")
            } else {
                removeFromTree(node)
            }
        }
    }

    private func removeFromTree(_ node: FileNode) {
        guard let parent = node.parent else { return }
        parent.children.removeAll { $0 === node }
        var p: FileNode? = parent
        while let x = p {
            x.size -= node.size
            x.fileCount -= node.fileCount
            p = x.parent
        }
        if selection === node { selection = nil }
        if let f = focus, f.ancestors.contains(where: { $0 === node }) { focus = parent }
        version += 1
    }
}

enum FullDiskAccess {
    static var isGranted: Bool {
        let probes = [NSHomeDirectory() + "/Library/Safari", "/Library/Application Support/com.apple.TCC"]
        return probes.contains { (try? FileManager.default.contentsOfDirectory(atPath: $0)) != nil }
    }

    /// Anahtar açık görünüp izin işlemiyorsa: macOS izni eski bir kopyaya bağlı tutuyordur (her derlemede imza değişir).
    static var staleHint: String {
        L("Listede Tidymac zaten açıksa: onu seçip − ile kaldır, + ile /Applications/Tidymac.app'i yeniden ekle ve Tidymac'i yeniden başlat.",
          "If Tidymac is already switched on in the list: select it, remove it with −, add /Applications/Tidymac.app again with +, then relaunch Tidymac.",
          "Если Tidymac в списке уже включён: выделите его, удалите кнопкой −, снова добавьте /Applications/Tidymac.app кнопкой + и перезапустите Tidymac.")
    }

    /// Uygulamayı kapatıp yeniden açar: macOS bazı izinleri ancak yeni açılışta uygular.
    @MainActor static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
