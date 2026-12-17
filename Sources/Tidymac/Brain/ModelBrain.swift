import Foundation

/// One path the brain should judge. `context` is a short, already localized note such as
/// "(last modified 90 days ago)" or "(app running)", in the same form the model was trained on.
struct BrainQuery: Sendable {
    var path: String
    var context: String? = nil
}

/// The model's judgement of a path, after the safety gate.
struct BrainVerdict: Codable, Sendable, Equatable {
    enum Source: String, Codable, Sendable { case model, gate }

    var kind: String
    var regenerable: Bool
    var personal: Bool
    var safeToDelete: Bool
    var reason: String
    /// `.gate` when the deterministic safety rules overruled the model.
    var source: Source
    var millis: Int
}

/// Tidymac's model brain: the fine-tuned language model (run in the `TidymacBrain` helper process) plus the
/// safety gate and a learning log.
///
/// The gate always has the last word: a personal or system path is never "safe to delete", whatever the model says.
/// Every verdict is appended to `brain-log.jsonl`; later phases learn the device from it.
actor ModelBrain {
    static let shared = ModelBrain()

    static let modelFileName = "tidymac-v1-q4km.gguf"

    private let worker = BrainWorkerClient.shared

    /// Where the model file lives: `TIDY_MODEL` (debugging), else inside the app bundle (Resources/Models).
    nonisolated static var modelPath: String {
        if let p = ProcessInfo.processInfo.environment["TIDY_MODEL"] { return p }
        let name = (Bundle.main.object(forInfoDictionaryKey: "TidyModelFile") as? String) ?? modelFileName
        return Bundle.main.resourceURL?.appendingPathComponent("Models/\(name)").path ?? name
    }

    nonisolated static var isModelInstalled: Bool { FileManager.default.fileExists(atPath: modelPath) }

    /// True when the model file is present and matches the SHA-256 the build recorded in Info.plist.
    /// A `TIDY_MODEL` override is trusted as is (development).
    nonisolated static var isModelUsable: Bool {
        if ProcessInfo.processInfo.environment["TIDY_MODEL"] != nil { return isModelInstalled }
        guard let expected = Bundle.main.object(forInfoDictionaryKey: "TidyModelSHA256") as? String else { return false }
        return ModelIntegrity.verify(path: modelPath, expectedSHA256: expected)
    }

    /// Judges each path in turn. A path the model can't answer for yields `nil`.
    func classify(_ queries: [BrainQuery], language: UILanguage = Lang.current) async -> [BrainVerdict?] {
        var results: [BrainVerdict?] = []
        for q in queries {
            results.append(await classify(q, language: language))
        }
        return results
    }

    func classify(_ q: BrainQuery, language: UILanguage = Lang.current) async -> BrainVerdict? {
        guard Self.isModelUsable else { return nil }
        let start = Date()
        let user = BrainPrompts.classify(language) + q.path + (q.context.map { " " + $0 } ?? "")
        guard let text = try? await worker.generate(model: Self.modelPath, system: BrainPrompts.system(language),
                                                    user: user, maxTokens: 160, stopAfterJSON: true),
              let raw = BrainParser.verdict(from: text) else { return nil }
        var v = BrainVerdict(kind: raw.kind, regenerable: raw.regenerable, personal: raw.personal,
                             safeToDelete: raw.safe_to_delete, reason: raw.reason, source: .model,
                             millis: Int(Date().timeIntervalSince(start) * 1000))
        BrainGate.apply(path: q.path, to: &v)
        BrainLog.append(query: q, verdict: v)
        return v
    }

    /// Stops the helper now instead of waiting for its idle exit.
    func unload() async { await worker.stop() }
}

// MARK: - Prompts (identical to the training data, notes/ml/gen_dataset.py)

enum BrainPrompts {
    static func system(_ l: UILanguage) -> String {
        switch l {
        case .tr: return "Sen Tidymac'in yerleşik Mac bakım asistanısın. Kısa, doğru ve Türkçe cevap ver. Kişisel dosyaları ve sistem dosyalarını asla silinebilir sayma."
        case .en: return "You are Tidymac's built-in Mac maintenance assistant. Answer briefly and accurately in English. Never treat personal or system files as safe to delete."
        case .ru: return "Ты встроенный помощник Tidymac по обслуживанию Mac. Отвечай кратко и точно по-русски. Никогда не считай личные или системные файлы безопасными для удаления."
        }
    }

    static func classify(_ l: UILanguage) -> String {
        switch l {
        case .tr: return "Bu yolu sınıflandır. YALNIZCA JSON ile cevap ver: {\"kind\", \"regenerable\", \"personal\", \"safe_to_delete\", \"reason\"}.\nYol: "
        case .en: return "Classify this path. Reply ONLY with JSON: {\"kind\", \"regenerable\", \"personal\", \"safe_to_delete\", \"reason\"}.\nPath: "
        case .ru: return "Классифицируй этот путь. Ответь ТОЛЬКО JSON: {\"kind\", \"regenerable\", \"personal\", \"safe_to_delete\", \"reason\"}.\nПуть: "
        }
    }
}

enum BrainParser {
    struct Raw: Decodable {
        var kind: String
        var regenerable: Bool
        var personal: Bool
        var safe_to_delete: Bool
        var reason: String
    }

    static func verdict(from text: String) -> Raw? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
        return try? JSONDecoder().decode(Raw.self, from: Data(text[open...close].utf8))
    }
}

// MARK: - Safety gate

/// Deterministic rules that override the model. They can only make a verdict safer, never riskier.
enum BrainGate {
    private static var home: String { NSHomeDirectory() }

    static let systemPrefixes = ["/System", "/usr", "/bin", "/sbin", "/private/etc", "/private/var/db",
                                 "/private/var/vm", "/Library/Apple", "/Library/Extensions", "/Library/Keychains"]
    static let homeSystem = ["Library/Keychains", "Library/Preferences", "Library/Mail", "Library/Accounts",
                             "Library/Application Support/com.apple.TCC",
                             // Simulator devices hold the apps and data installed in them; v1 called them a cache.
                             "Library/Developer/CoreSimulator/Devices"]
    static let homePersonal = ["Documents", "Desktop", "Pictures", "Movies", "Music", "Library/Mobile Documents",
                               "Library/Messages", "Library/Application Support/MobileSync",
                               "Library/Containers/com.apple.mail", "Library/Photos"]

    static func isSystem(_ path: String) -> Bool {
        systemPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
            || homeSystem.contains { under(path, home + "/" + $0) }
    }

    /// Keys, credentials and shell history in the home folder: personal, never deletable.
    static let homeSecrets = [".ssh", ".gnupg", ".aws", ".kube", ".azure", ".netrc", ".password-store", ".docker/config.json",
                              ".config/gh", ".config/gcloud", ".npmrc", ".pypirc", ".gitconfig", ".git-credentials",
                              ".zsh_history", ".bash_history", ".python_history", ".node_repl_history", ".psql_history",
                              ".mysql_history", ".lesshst", ".viminfo"]
    /// Local AI models: the user downloaded them on purpose (often many GB); personal, never deletable.
    static let homeModels = [".ollama", ".lmstudio", ".cache/huggingface", ".cache/lm-studio", ".cache/torch",
                             ".cache/whisper", ".cache/gpt4all", ".cache/llama.cpp"]
    /// Real caches inside home dot-folders (the same places Cleanup's rules list). Everything else under `~/.x`,
    /// `~/.config` or `~/.local` is a tool's settings or data: model v1 called all of them "cache" (~/.claude,
    /// ~/.ssh, ~/.cursor), so the gate never lets those be deletable.
    static let homeDotCaches = [".cache", ".npm/_cacache", ".npm/_logs", ".npm/_npx", ".tnpm/_cacache", ".pnpm-store",
                                ".yarn/berry/cache", ".bun/install/cache", ".gradle/caches", ".gradle/wrapper/dists",
                                ".m2/repository", ".ivy2/cache", ".sbt/boot", ".cargo/registry", ".cargo/git",
                                ".rustup/downloads", ".gem/specs", ".bundle/cache", ".composer/cache", ".pyenv/cache",
                                ".rbenv/cache", ".pub-cache", ".android/cache", ".android/build-cache", ".node-gyp",
                                ".parcel-cache", ".turbo/cache", ".vite/cache", ".expo/android-apk-cache",
                                ".expo/ios-simulator-app-cache", ".expo/native-modules-cache", ".expo/versions-cache",
                                ".docker/buildx/cache", ".kube/cache", ".aws/cli/cache", ".oh-my-zsh/cache", ".deno/cache"]

    static func isPersonal(_ path: String) -> Bool {
        homePersonal.contains { under(path, home + "/" + $0) }
            || homeModels.contains { under(path, home + "/" + $0) }
            || (homeSecrets.contains { under(path, home + "/" + $0) } && !isHomeDotCache(path))
    }

    /// A tool's settings or data in a home dot-folder (~/.claude, ~/.config/nvim, ~/.local/share/x), not a known cache.
    static func isHomeConfig(_ path: String) -> Bool {
        guard path.hasPrefix(home + "/.") else { return false }
        let first = path.dropFirst(home.count + 1).split(separator: "/").first.map(String.init) ?? ""
        guard first.count > 1, first != ".Trash" else { return false }
        return !isHomeDotCache(path)
    }

    static func isHomeDotCache(_ path: String) -> Bool {
        homeDotCaches.contains { under(path, home + "/" + $0) } && !homeModels.contains { under(path, home + "/" + $0) }
    }

    private static func under(_ path: String, _ root: String) -> Bool { path == root || path.hasPrefix(root + "/") }

    static func apply(path: String, to v: inout BrainVerdict) {
        let expanded = (path as NSString).expandingTildeInPath
        let personal = isPersonal(expanded)
        let system = isSystem(expanded)
        let config = isHomeConfig(expanded)
        // In Downloads only an installer may be deletable (and only with the "is installed" note the model needs);
        // v1 judged a folder named "build" there by its name.
        let downloadsNonInstaller = under(expanded, home + "/Downloads") && expanded != home + "/Downloads"
            && v.kind != "installer"
        if downloadsNonInstaller { v.personal = true }
        if personal { v.personal = true }
        if (personal || system || config || downloadsNonInstaller || v.personal || v.kind == "system" || v.kind == "personal") && v.safeToDelete {
            v.safeToDelete = false
            v.source = .gate
        }
    }
}

// MARK: - Storage and learning log

enum BrainStorage {
    static var dir: URL {
        // Tests write their feedback here instead of the user's real memory and log.
        if let d = ProcessInfo.processInfo.environment["TIDY_BRAIN_DIR"] { return URL(fileURLWithPath: d, isDirectory: true) }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support")
        return base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.tidymac.app", isDirectory: true)
    }
}

enum BrainLog {
    private static let maxBytes = 5_000_000
    private static var url: URL { BrainStorage.dir.appendingPathComponent("brain-log.jsonl") }

    private struct Entry: Encodable {
        var t: Int
        var path: String
        var context: String?
        var verdict: BrainVerdict
    }

    static func append(query: BrainQuery, verdict: BrainVerdict) {
        let entry = Entry(t: Int(Date().timeIntervalSince1970), path: query.path, context: query.context, verdict: verdict)
        guard var data = try? JSONEncoder().encode(entry) else { return }
        data.append(0x0A)
        let fm = FileManager.default
        try? fm.createDirectory(at: BrainStorage.dir, withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > maxBytes {
            let old = url.deletingPathExtension().appendingPathExtension("old.jsonl")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: url, to: old)
        }
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(data)
            try? h.close()
        } else {
            try? data.write(to: url)
        }
    }
}
