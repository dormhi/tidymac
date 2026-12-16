import AppKit
import Darwin

/// Kurulu bir uygulama.
struct InstalledApp: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    let teamID: String?
    let isAppStore: Bool
    /// Veri klasörlerinin olası adları: Finder adı, CFBundleName, çalıştırılabilir dosya adı (küçük harf, boşluk/tire varyantlarıyla).
    var nameKeys: Set<String> = []
    var bundleSize: Int64 = 0
    var lastUsed: Date?
    var id: String { url.path }
}

/// Bir uygulamaya ait, kaldırırken silinebilecek tek bir dosya ya da klasör.
struct AppFile: Identifiable, Hashable {
    enum Kind: Int, CaseIterable {
        case bundle, support, caches, preferences, containers, groupContainers, webData, savedState, logs, launchItems, helpers, other

        var title: String {
            switch self {
            case .bundle: L("Uygulama", "Application", "Приложение")
            case .support: L("Uygulama verisi", "App data", "Данные приложения")
            case .caches: L("Önbellekler", "Caches", "Кэши")
            case .preferences: L("Ayarlar", "Preferences", "Настройки")
            case .containers: L("Korumalı alan (Container)", "Sandbox container", "Контейнер песочницы")
            case .groupContainers: L("Paylaşılan grup verisi", "Shared group data", "Общие данные группы")
            case .webData: L("Web verisi ve çerezler", "Web data and cookies", "Веб-данные и cookie")
            case .savedState: L("Pencere durumu", "Saved window state", "Состояние окон")
            case .logs: L("Günlükler ve çökme raporları", "Logs and crash reports", "Журналы и отчёты о сбоях")
            case .launchItems: L("Arka planda başlayanlar", "Launch agents and daemons", "Агенты и демоны запуска")
            case .helpers: L("Yardımcı araçlar", "Helper tools", "Вспомогательные программы")
            case .other: L("Diğer", "Other", "Другое")
            }
        }

        var symbol: String {
            switch self {
            case .bundle: "app"
            case .support: "folder"
            case .caches: "square.stack.3d.up"
            case .preferences: "slider.horizontal.3"
            case .containers, .groupContainers: "shippingbox"
            case .webData: "globe"
            case .savedState: "macwindow"
            case .logs: "doc.text"
            case .launchItems: "bolt.horizontal"
            case .helpers: "wrench.and.screwdriver"
            case .other: "questionmark.folder"
            }
        }
    }

    enum Match { case bundleID, name, team, launchPlist }

    let path: String
    let kind: Kind
    let match: Match
    var size: Int64 = 0
    /// Sahibi root ya da yazma izni yok: yönetici parolasıyla silinir.
    var needsAdmin = false
    var id: String { path }
    var displayPath: String { Fmt.displayPath(path) }
    /// Ad eşleşmesi tahmine dayanır: ön seçili gelmez, kullanıcı bakıp işaretler.
    var preselected: Bool { match != .name }
}

/// Uygulama kaldırma: veriler dahil tam kapsamlı. Bulma, ölçme ve silme burada; ekran UninstallView.
enum AppUninstaller {
    private static let fm = FileManager.default
    static var home: String { NSHomeDirectory() }

    static let appRoots: [String] = ["/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications", "/Applications/Setapp"]

    /// Silmeye izin verilen üst klasörler: bulunan her yol bunlardan birinin *doğrudan* içinde olmalı.
    static var allowedParents: Set<String> {
        let lib = home + "/Library"
        var set: Set<String> = [
            lib + "/Application Support", lib + "/Caches", lib + "/Preferences", lib + "/Preferences/ByHost",
            lib + "/Containers", lib + "/Group Containers", lib + "/Saved Application State", lib + "/HTTPStorages",
            lib + "/Cookies", lib + "/WebKit", lib + "/Logs", lib + "/Logs/DiagnosticReports", lib + "/Application Scripts",
            lib + "/LaunchAgents",
            "/Library/Application Support", "/Library/Caches", "/Library/Preferences", "/Library/LaunchAgents",
            "/Library/LaunchDaemons", "/Library/PrivilegedHelperTools", "/Library/Logs",
        ]
        set.formUnion(appRoots)
        return set
    }

    /// Asla dokunulmayacak adlar: ortak üretici klasörleri ve genel adlar (yanlışlıkla başka uygulamanın verisi silinmesin).
    private static let genericNames: Set<String> = [
        "google", "microsoft", "apple", "adobe", "mozilla", "jetbrains", "data", "cache", "caches", "logs", "app", "application",
        "helper", "updater", "update", "default", "config", "settings", "user", "shared", "common", "temp", "tmp", "crashpad",
        "client", "desktop", "mac", "macos", "osx", "app", "free", "lite", "beta", "launcher", "agent", "studio", "visual", "local",
    ]

    /// Ev klasöründeki gizli klasörlerden asla dokunulmayacaklar (paylaşılan araçlar ve sistem).
    private static let protectedDotFolders: Set<String> = [
        ".ssh", ".gnupg", ".trash", ".config", ".local", ".cache", ".npm", ".cargo", ".rustup", ".docker", ".kube", ".aws",
        ".git", ".zsh_sessions", ".bash_sessions", ".cups", ".swiftpm", ".gradle", ".m2", ".nvm", ".pyenv", ".rbenv", ".oh-my-zsh",
    ]

    // MARK: Uygulamalar

    static func installedApps() -> [InstalledApp] {
        var out: [InstalledApp] = []
        var seen = Set<String>()
        for root in appRoots {
            for entry in (try? fm.contentsOfDirectory(atPath: root)) ?? [] where entry.hasSuffix(".app") {
                let url = URL(fileURLWithPath: root + "/" + entry)
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                      !id.lowercased().hasPrefix("com.apple."), id != Bundle.main.bundleIdentifier,
                      seen.insert(id.lowercased()).inserted else { continue }
                let info = bundle.infoDictionary ?? [:]
                // Finder'daki ad: veri klasörleri çoğunlukla bu adla açılır (ör. "Spotify").
                let name = (entry as NSString).deletingPathExtension
                let version = (info["CFBundleShortVersionString"] as? String) ?? ""
                let isMAS = fm.fileExists(atPath: url.path + "/Contents/_MASReceipt/receipt")
                var keys = Set<String>()
                var raws = [name, info["CFBundleName"] as? String, info["CFBundleExecutable"] as? String].compactMap { $0 }
                // "Hermes Agent" → "Hermes", com.microsoft.VSCode → "VSCode": veri klasörleri çoğu zaman böyle adlanır.
                if let first = name.split(separator: " ").first, first.count >= 5, name.contains(" ") { raws.append(String(first)) }
                if let last = id.split(separator: ".").last { raws.append(String(last)) }
                for raw in raws {
                    let l = raw.lowercased()
                    keys.formUnion([l, l.replacingOccurrences(of: " ", with: "-"), l.replacingOccurrences(of: " ", with: ""),
                                    l.replacingOccurrences(of: " ", with: "_")])
                }
                keys = keys.filter(isDistinctive)
                out.append(InstalledApp(url: url, name: name,
                                        bundleID: id, version: version, teamID: teamID(of: url),
                                        isAppStore: isMAS, nameKeys: keys, lastUsed: SmartMeasure.lastUsedDate(url.path)))
            }
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// İmzadaki ekip kimliği (grup klasörlerini eşleştirmek için).
    private static func teamID(of url: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return nil }
        return dict[kSecCodeInfoTeamIdentifier as String] as? String
    }

    // MARK: Verileri bul

    /// Uygulamanın kendisi ve kullanıcı + sistem kütüphanesindeki bütün verileri.
    static func files(for app: InstalledApp) -> [AppFile] {
        var out: [AppFile] = [AppFile(path: app.url.path, kind: .bundle, match: .bundleID)]
        let id = app.bundleID
        let idLower = id.lowercased()
        let nameOK = !app.nameKeys.isEmpty
        let lib = home + "/Library"

        func add(_ path: String, _ kind: AppFile.Kind, _ match: AppFile.Match) {
            guard fm.fileExists(atPath: path), !out.contains(where: { $0.path == path }) else { return }
            out.append(AppFile(path: path, kind: kind, match: match))
        }
        /// Bir klasörde: tam kimlik, kimlik + uzantı (eklentiler), ya da (ayırt ediciyse) tam uygulama adı.
        let embedded = embeddedBundleIDs(app.url)
        func scan(_ dir: String, _ kind: AppFile.Kind, suffixes: [String] = [""], prefixMatch: Bool = true, byName: Bool = true) {
            for entry in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
                let lower = entry.lowercased()
                var base = lower
                for s in suffixes where !s.isEmpty && lower.hasSuffix(s) { base = String(lower.dropLast(s.count)) }
                if base == idLower || embedded.contains(base) {
                    add(dir + "/" + entry, kind, .bundleID)
                } else if prefixMatch && base.hasPrefix(idLower + ".") {
                    // com.firma.app.bir.sey: uygulamanın içinde böyle bir parça yoksa başka bir uygulamaya ait olabilir.
                    add(dir + "/" + entry, kind, .name)
                } else if byName, app.nameKeys.contains(lower), !nameTakenByOtherApp(lower, except: app.bundleID) {
                    add(dir + "/" + entry, kind, .name)
                }
            }
        }

        for base in [lib, "/Library"] {
            scan(base + "/Application Support", .support)
            scan(base + "/Caches", .caches)
            scan(base + "/Preferences", .preferences, suffixes: [".plist"], byName: false)
            scan(base + "/Logs", .logs)
        }
        scan(lib + "/Preferences/ByHost", .preferences, suffixes: [".plist"], byName: false)
        for entry in (try? fm.contentsOfDirectory(atPath: lib + "/Preferences/ByHost")) ?? [] where entry.lowercased().hasPrefix(idLower + ".") {
            add(lib + "/Preferences/ByHost/" + entry, .preferences, .bundleID)
        }
        scan(lib + "/Containers", .containers, byName: false)
        scan(lib + "/Application Scripts", .containers, byName: false)
        scan(lib + "/Saved Application State", .savedState, suffixes: [".savedstate"], byName: false)
        scan(lib + "/HTTPStorages", .webData, suffixes: [".binarycookies"], byName: false)
        scan(lib + "/Cookies", .webData, suffixes: [".binarycookies"], byName: false)
        scan(lib + "/WebKit", .webData, byName: false)

        // Grup klasörleri: "TAKIM.com.firma.x" ya da "group.com.firma.x"
        for entry in (try? fm.contentsOfDirectory(atPath: lib + "/Group Containers")) ?? [] {
            let lower = entry.lowercased()
            if lower.contains(idLower) {
                add(lib + "/Group Containers/" + entry, .groupContainers, .bundleID)
            } else if let team = app.teamID, entry.hasPrefix(team + "."), !otherAppsShareTeam(team, except: id) {
                add(lib + "/Group Containers/" + entry, .groupContainers, .team)
            }
        }

        // Ev klasöründeki gizli klasör: ~/.hermes, ~/.vscode gibi (ad eşleşmesi: seçili gelmez).
        for entry in (try? fm.contentsOfDirectory(atPath: home)) ?? [] where entry.hasPrefix(".") {
            let lower = entry.lowercased()
            let key = String(lower.dropFirst())
            var isDir: ObjCBool = false
            guard !protectedDotFolders.contains(lower), app.nameKeys.contains(key),
                  !nameTakenByOtherApp(key, except: app.bundleID),
                  fm.fileExists(atPath: home + "/" + entry, isDirectory: &isDir), isDir.boolValue else { continue }
            add(home + "/" + entry, .support, .name)
        }

        // Üretici klasörü: ~/Library/Application Support/Google/Chrome, …/Nous Research
        let vendor = id.split(separator: ".").dropFirst().first.map { $0.lowercased() } ?? ""
        if vendor.count >= 4 {
            for base in [lib + "/Application Support", lib + "/Caches"] {
                for entry in (try? fm.contentsOfDirectory(atPath: base)) ?? []
                where entry.lowercased().replacingOccurrences(of: " ", with: "") == vendor {
                    let vdir = base + "/" + entry
                    let inside = ((try? fm.contentsOfDirectory(atPath: vdir)) ?? []).filter { !$0.hasPrefix(".") }
                    let own = inside.filter { app.nameKeys.contains($0.lowercased()) }
                    if !own.isEmpty {
                        own.forEach { add(vdir + "/" + $0, base.hasSuffix("Caches") ? .caches : .support, .name) }
                    } else if !genericNames.contains(vendor), !installedVendorShared(vendor, except: app.bundleID) {
                        add(vdir, base.hasSuffix("Caches") ? .caches : .support, .name)
                    }
                }
            }
        }

        // Çökme raporları: "Ad-2026-12-16-101010.ips"
        if nameOK {
            for entry in (try? fm.contentsOfDirectory(atPath: lib + "/Logs/DiagnosticReports")) ?? []
            where entry.hasPrefix(app.name + "-") || entry.hasPrefix(app.name + "_") {
                add(lib + "/Logs/DiagnosticReports/" + entry, .logs, .name)
            }
        }

        // Başlangıç ajanları ve servisler: adı kimliği içeren ya da programı uygulamanın içinde olan plist'ler.
        for dir in [lib + "/LaunchAgents", "/Library/LaunchAgents", "/Library/LaunchDaemons"] {
            for entry in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where entry.hasSuffix(".plist") {
                let path = dir + "/" + entry
                if entry.lowercased().hasPrefix(idLower) {
                    add(path, .launchItems, .bundleID)
                } else if let plist = NSDictionary(contentsOfFile: path) as? [String: Any], launchPlist(plist, pointsInto: app.url.path) {
                    add(path, .launchItems, .launchPlist)
                }
            }
        }
        for entry in (try? fm.contentsOfDirectory(atPath: "/Library/PrivilegedHelperTools")) ?? [] where entry.lowercased().hasPrefix(idLower) {
            add("/Library/PrivilegedHelperTools/" + entry, .helpers, .bundleID)
        }

        return out.map { f in
            var f = f
            f.needsAdmin = !canRemove(f.path)
            return f
        }
    }

    /// Uygulamanın içindeki eklenti, yardımcı ve giriş öğelerinin kimlikleri (küçük harf).
    static func embeddedBundleIDs(_ app: URL) -> Set<String> {
        var ids = Set<String>()
        let contents = app.appendingPathComponent("Contents")
        guard let e = fm.enumerator(at: contents, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return ids }
        var visited = 0
        for case let url as URL in e {
            visited += 1
            if visited > 4000 { break }
            let name = url.lastPathComponent
            if name == "Resources" || name == "_CodeSignature" || name == "MacOS" { e.skipDescendants(); continue }
            if ["app", "appex", "xpc", "bundle", "framework", "plugin"].contains(url.pathExtension),
               let id = Bundle(url: url)?.bundleIdentifier {
                ids.insert(id.lowercased())
                if url.pathExtension == "framework" { e.skipDescendants() }
            }
        }
        return ids
    }

    private static func launchPlist(_ plist: [String: Any], pointsInto appPath: String) -> Bool {
        if let program = plist["Program"] as? String, program.hasPrefix(appPath + "/") { return true }
        if let args = plist["ProgramArguments"] as? [String], let first = args.first, first.hasPrefix(appPath + "/") { return true }
        return false
    }

    private static func isDistinctive(_ name: String) -> Bool {
        name.count >= 4 && !genericNames.contains(name.lowercased())
    }

    /// Aynı adı taşıyan başka bir kurulu uygulama varsa klasör ona da ait olabilir.
    nonisolated(unsafe) static var installedNameKeys: [(id: String, keys: Set<String>)] = []
    private static func nameTakenByOtherApp(_ key: String, except id: String) -> Bool {
        installedNameKeys.contains { $0.id != id && $0.keys.contains(key) }
    }

    /// Aynı üreticinin (com.FIRMA.…) başka bir uygulaması kuruluysa üretici klasörü bütünüyle önerilmez.
    private static func installedVendorShared(_ vendor: String, except id: String) -> Bool {
        installedNameKeys.contains { $0.id != id && $0.id.split(separator: ".").dropFirst().first.map { $0.lowercased() } == vendor }
    }

    private static func otherAppsShareTeam(_ team: String, except id: String) -> Bool {
        // Aynı ekibin başka bir uygulaması kuruluysa ortak grup klasörü ona da ait olabilir: dokunma.
        installedTeamIDs.contains { $0.team == team && $0.id != id }
    }

    /// Ekip kimlikleri pahalı (imza okuma): ekran açıldığında bir kez doldurulur.
    nonisolated(unsafe) static var installedTeamIDs: [(id: String, team: String)] = []

    /// Kullanıcının kendi izinleriyle silebilir mi? (Üst klasöre yazma izni yeterli; Çöp Kutusu'na taşıma da bunu ister.)
    static func canRemove(_ path: String) -> Bool {
        fm.isWritableFile(atPath: (path as NSString).deletingLastPathComponent)
    }

    // MARK: Silinmiş uygulamaların kalıntıları

    struct Orphan: Identifiable {
        let bundleID: String
        var files: [AppFile]
        var idleDays: Int
        var id: String { "orphan:" + bundleID }
        var size: Int64 { files.reduce(0) { $0 + $1.size } }
    }

    /// Kimliği (com.firma.uygulama) olan ama uygulaması artık kurulu olmayan veri klasörleri.
    static func orphans(installed: [InstalledApp]) -> [Orphan] {
        let lib = home + "/Library"
        let roots: [(String, AppFile.Kind, String)] = [
            (lib + "/Application Support", .support, ""), (lib + "/Caches", .caches, ""), (lib + "/Preferences", .preferences, ".plist"),
            (lib + "/Containers", .containers, ""), (lib + "/Saved Application State", .savedState, ".savedstate"),
            (lib + "/HTTPStorages", .webData, ""), (lib + "/WebKit", .webData, ""), (lib + "/Cookies", .webData, ".binarycookies"),
            (lib + "/Logs", .logs, ""), (lib + "/Application Scripts", .containers, ""),
        ]
        let ids = Set(installed.map { $0.bundleID.lowercased() }).union(SmartDetectors.installedBundleIDs())
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        func installedOrRunning(_ id: String) -> Bool {
            if ids.contains(id) || running.contains(id) { return true }
            if ids.contains(where: { id.hasPrefix($0 + ".") || $0.hasPrefix(id + ".") }) { return true }
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
        }
        var groups: [String: Orphan] = [:]
        let now = Date().timeIntervalSince1970
        for (dir, kind, suffix) in roots {
            for entry in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
                var id = entry.lowercased()
                if !suffix.isEmpty, id.hasSuffix(suffix) { id = String(id.dropLast(suffix.count)) }
                if id.hasSuffix(".binarycookies") { id = String(id.dropLast(".binarycookies".count)) }
                // Apple'a ait hiçbir şey (group.com.apple…, TAKIM.com.apple… dahil).
                guard isBundleID(id), !id.hasPrefix("com.apple."), !id.contains(".com.apple."), !id.hasPrefix("apple."),
                      id != Bundle.main.bundleIdentifier?.lowercased(),
                      !installedOrRunning(id) else { continue }
                let path = dir + "/" + entry
                var st = stat()
                let idle = lstat(path, &st) == 0 ? Int((now - Double(st.st_mtimespec.tv_sec)) / 86_400) : 0
                var g = groups[id] ?? Orphan(bundleID: id, files: [], idleDays: idle)
                g.files.append(AppFile(path: path, kind: kind, match: .bundleID))
                g.idleDays = min(g.idleDays, idle)
                groups[id] = g
            }
        }
        return Array(groups.values)
    }

    private static func isBundleID(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }) else { return false }
        return s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_" }
    }

    // MARK: Ölç

    static func measure(_ files: [AppFile]) -> [AppFile] {
        files.map { f in
            var f = f
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: f.path, isDirectory: &isDir), isDir.boolValue {
                f.size = DirectorySizer.allocatedSize(f.path)
            } else {
                var st = stat()
                f.size = lstat(f.path, &st) == 0 ? Int64(st.st_blocks) * 512 : 0
            }
            return f
        }
    }

    // MARK: Sil

    /// Son güvenlik kapısı: yalnızca izinli üst klasörlerin doğrudan içindeki yollar; Apple'a ait hiçbir şey.
    static func isSafeTarget(_ path: String) -> Bool {
        let p = (path as NSString).standardizingPath
        guard !p.contains("/../"), p.hasPrefix("/") else { return false }
        let parent = (p as NSString).deletingLastPathComponent
        let name = (p as NSString).lastPathComponent.lowercased()
        // Ev klasöründeki gizli uygulama klasörü (~/.hermes); paylaşılan araç klasörleri asla.
        if parent == home {
            return name.hasPrefix(".") && name.count > 2 && !protectedDotFolders.contains(name)
                && !Exclusions.isExcluded(p, in: Exclusions.all)
        }
        // Üretici klasörünün içi (~/Library/Application Support/Google/Chrome) ya da üretici klasörü
        let grand = (parent as NSString).deletingLastPathComponent
        if [home + "/Library/Application Support", home + "/Library/Caches"].contains(grand) {
            let vendorName = (parent as NSString).lastPathComponent.lowercased()
            return !vendorName.hasPrefix("com.apple") && vendorName != "apple" && !name.hasPrefix("com.apple.")
                && !Exclusions.isExcluded(p, in: Exclusions.all)
        }
        guard allowedParents.contains(parent), !name.hasPrefix("com.apple."), !name.contains(".com.apple."), !name.isEmpty else { return false }
        if appRoots.contains(parent) {
            guard p.hasSuffix(".app"), let id = Bundle(path: p)?.bundleIdentifier,
                  !id.lowercased().hasPrefix("com.apple."), id != Bundle.main.bundleIdentifier else { return false }
        }
        return !Exclusions.isExcluded(p, in: Exclusions.all)
    }

    struct Result {
        var removed = 0
        var freed: Int64 = 0
        var failed: [String] = []
        var cancelledAdmin = false
    }

    /// Önce uygulamayı kapatır, arka planda başlayanları durdurur, sonra siler.
    /// Kullanıcının silebildikleri Çöp Kutusu'na (ya da kalıcı); yönetici gerektirenler tek parola penceresiyle kalıcı silinir.
    @MainActor
    static func remove(_ app: InstalledApp?, files: [AppFile], toTrash: Bool) async -> Result {
        var result = Result()
        let targets = files.filter { isSafeTarget($0.path) }
        result.failed = files.filter { !isSafeTarget($0.path) }.map(\.displayPath)

        if let app { await quit(app) }

        let uid = getuid()
        var userFiles: [AppFile] = []
        var adminFiles: [AppFile] = []
        for f in targets { if f.needsAdmin { adminFiles.append(f) } else { userFiles.append(f) } }

        // Kullanıcı ajanlarını durdur (silinen plist bir sonraki girişe kadar yüklü kalmasın).
        for f in userFiles where f.kind == .launchItems {
            _ = await shell("/bin/launchctl", ["bootout", "gui/\(uid)", f.path])
        }

        let userDone: [(AppFile, Bool)] = await Task.detached(priority: .userInitiated) {
            userFiles.map { f in
                let url = URL(fileURLWithPath: f.path)
                do {
                    if toTrash { try fm.trashItem(at: url, resultingItemURL: nil) } else { try fm.removeItem(at: url) }
                    return (f, true)
                } catch {
                    return (f, false)
                }
            }
        }.value
        for (f, ok) in userDone {
            if ok { result.removed += 1; result.freed += f.size } else { adminFiles.append(f) }   // izin hatası: yöneticiyle dene
        }

        if !adminFiles.isEmpty {
            var commands: [String] = []
            for f in adminFiles where f.kind == .launchItems && f.path.hasPrefix("/Library/") {
                commands.append("/bin/launchctl bootout system \(quote(f.path)) 2>/dev/null")
            }
            commands.append("/bin/rm -rf " + adminFiles.map { quote($0.path) }.joined(separator: " "))
            let prompt = L("Tidymac, \(app?.name ?? "uygulama") ve sistem genelindeki verilerini kaldırmak için yönetici izni istiyor.",
                           "Tidymac needs administrator permission to remove \(app?.name ?? "the app") and its system-wide data.",
                           "Tidymac запрашивает права администратора, чтобы удалить \(app?.name ?? "приложение") и его системные данные.")
            switch await AdminShell.run(commands.joined(separator: "; "), prompt: prompt) {
            case .ok:
                for f in adminFiles where !fm.fileExists(atPath: f.path) { result.removed += 1; result.freed += f.size }
                result.failed += adminFiles.filter { fm.fileExists(atPath: $0.path) }.map(\.displayPath)
            case .cancelled:
                result.cancelledAdmin = true
                result.failed += adminFiles.map(\.displayPath)
            case .failed:
                result.failed += adminFiles.map(\.displayPath)
            }
        }
        return result
    }

    @MainActor
    private static func quit(_ app: InstalledApp) async {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        guard !running.isEmpty else { return }
        running.forEach { $0.terminate() }
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if running.allSatisfy(\.isTerminated) { return }
        }
        running.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
        try? await Task.sleep(nanoseconds: 500_000_000)
    }

    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    private static func shell(_ exe: String, _ args: [String]) async -> Int32 {
        await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return -1 }
            p.waitUntilExit()
            return p.terminationStatus
        }.value
    }
}

/// macOS'un standart yönetici parolası penceresiyle bir kabuk komutu çalıştırır (parolayı uygulama görmez).
enum AdminShell {
    enum Outcome { case ok, cancelled, failed(String) }

    static func run(_ command: String, prompt: String) async -> Outcome {
        func lit(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let script = "do shell script \(lit(command)) with prompt \(lit(prompt)) with administrator privileges"
        let (status, err): (Int32, String) = await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            let pipe = Pipe()
            p.standardError = pipe
            p.standardOutput = FileHandle.nullDevice
            do { try p.run() } catch { return (-1, error.localizedDescription) }
            p.waitUntilExit()
            return (p.terminationStatus, String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        }.value
        if status == 0 { return .ok }
        return err.contains("-128") ? .cancelled : .failed(err.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
