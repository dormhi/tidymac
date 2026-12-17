import AppKit

/// The user's feedback on one of the model's verdicts, and the re-check that answers it.
///
/// v1 of the model was trained only on "path (context)" questions. Given extra facts or the user's note it gets
/// confused (it called Spotify's data folder an "installer", and a cache in use "safe to delete" with a reason that
/// said "don't delete"). So the re-check asks the model again in the trained format with fresh context, checks the
/// facts it can't see (in use, what's inside, the owner app), and combines the two. Every feedback is logged so a
/// later dataset can teach the model the real re-check format.
///
/// The safety gate still has the last word: no feedback makes a system or personal file deletable.
enum AIFeedback {
    enum Claim: String, Codable, Sendable {
        /// "Bu gereksiz, silinebilir"
        case deletable
        /// "Bu önemli, silinmemeli"
        case keep
    }

    /// What the re-check could find out about the path besides its name.
    struct Facts: Codable, Sendable {
        var exists = true
        var inUse = false
        var days: Int?
        var files = 0
        /// Photos, videos, music and documents among the files.
        var personalFiles = 0
        var topExtensions: [String] = []
        var ownerApp: String?
        var ownerInstalled: Bool?
        var ownerRunning = false
        var personalPath = false
        var systemPath = false
        var homeConfig = false

        var personalShare: Double { files > 0 ? Double(personalFiles) / Double(files) : 0 }
    }

    struct Outcome: Sendable {
        /// The verdict to show from now on (after the gate).
        var verdict: BrainVerdict
        /// The re-check agrees with the user.
        var agrees: Bool
        /// One sentence for the user: why it agrees or not.
        var explanation: String
        var millis: Int
    }

    // MARK: Re-check

    static func recheck(path: String, inUse: Bool, lastUsed: Date?, previous: BrainVerdict?, claim: Claim,
                        note: String, language: UILanguage) async -> Outcome? {
        let start = Date()
        let facts = await Task.detached(priority: .userInitiated) { gather(path: path, inUse: inUse, lastUsed: lastUsed) }.value
        let display = Fmt.displayPath(path)

        // The user wants to keep it: keeping is always safe, the model only explains what it had thought.
        if claim == .keep {
            var v = previous ?? BrainVerdict(kind: "personal", regenerable: false, personal: false, safeToDelete: false,
                                             reason: "", source: .model, millis: 0)
            let modelThoughtSafe = v.safeToDelete
            v.safeToDelete = false
            v.source = .model
            v.reason = L("Senin kararınla korunuyor; bir daha seçilmez.", "Kept by your decision; it won't be selected again.",
                         "Сохраняется по вашему решению; больше не будет выбрано.")
            let explanation = modelThoughtSafe
                ? L("Tamam. Model bunu silinebilir saymıştı (\(previous?.reason ?? "")), ama senin kararın geçerli: bundan sonra seçilmeyecek.",
                    "OK. The model had called it deletable (\(previous?.reason ?? "")), but your decision wins: it won't be selected from now on.",
                    "Хорошо. Модель считала это удаляемым (\(previous?.reason ?? "")), но решает ваш выбор: больше не будет выбираться.")
                : previous == nil
                ? L("Tamam, bundan sonra seçilmeyecek.", "OK, it won't be selected from now on.", "Хорошо, больше не будет выбираться.")
                : L("Tamam, model de korunması gerektiğini düşünüyordu. Bundan sonra seçilmeyecek.",
                    "OK, the model thought so too. It won't be selected from now on.",
                    "Хорошо, модель тоже так считала. Больше не будет выбираться.")
            let out = Outcome(verdict: v, agrees: true, explanation: explanation, millis: ms(since: start))
            log(path: display, claim: claim, note: note, previous: previous, outcome: out, facts: facts)
            return out
        }

        // The user says it can go. Facts first: they are certain, the model is not.
        var blocker: String?
        if !facts.exists {
            blocker = L("Bu öğe artık diskte yok.", "This item is no longer on the disk.", "Этого объекта больше нет на диске.")
        } else if facts.systemPath {
            blocker = L("Bu bir macOS konumu; güvenlik kuralı gereği silinebilir sayılmaz.", "This is a macOS location; the safety rules never treat it as deletable.",
                        "Это расположение macOS; по правилам безопасности оно не считается удаляемым.")
        } else if facts.homeConfig {
            blocker = L("Bu bir aracın ayar ya da veri klasörü (anahtarlar, eklentiler, geçmiş olabilir), önbellek değil; güvenlik kuralı gereği silinebilir sayılmaz.",
                        "This is a tool's settings or data folder (it may hold keys, extensions or history), not a cache; the safety rules never treat it as deletable.",
                        "Это папка настроек или данных программы (там могут быть ключи, расширения, история), а не кэш; по правилам безопасности она не считается удаляемой.")
        } else if facts.personalPath {
            blocker = L("Bu kişisel dosyaların durduğu bir yer; güvenlik kuralı gereği seçmeyi sana bırakıyorum.", "This is where your own files live; by the safety rules, selecting it stays with you.",
                        "Здесь хранятся ваши личные файлы; по правилам безопасности выбор остаётся за вами.")
        } else if facts.inUse || facts.ownerRunning {
            let app = facts.ownerApp.map { " (\($0))" } ?? ""
            blocker = L("Kullanan uygulama şu an açık\(app); kapatıp tekrar dene.", "The app using it is running\(app); quit it and try again.",
                        "Приложение, которое его использует, запущено\(app); закройте его и попробуйте снова.")
        } else if facts.files >= 3 && facts.personalShare >= 0.3 {
            blocker = L("İçinde \(facts.personalFiles) fotoğraf, video, müzik ya da belge var; bunlar senin dosyaların olabilir.",
                        "It holds \(facts.personalFiles) photos, videos, music files or documents; they may be your own files.",
                        "Внутри \(facts.personalFiles) фото, видео, музыки или документов; это могут быть ваши файлы.")
        }

        let context: String?
        if facts.inUse || facts.ownerRunning {
            context = pick(language, "(uygulama açık)", "(app running)", "(приложение запущено)")
        } else if let d = facts.days {
            context = d <= 0 ? pick(language, "(bugün değişti)", "(modified today)", "(изменено сегодня)")
                : pick(language, "(son değişiklik \(d) gün önce)", "(last modified \(d) days ago)", "(изменено \(d) дн. назад)")
        } else {
            context = nil
        }
        let fresh = await ModelBrain.shared.classify(BrainQuery(path: display, context: context), language: language)

        var v = fresh ?? previous ?? BrainVerdict(kind: "unknown", regenerable: false, personal: false, safeToDelete: false,
                                                    reason: "", source: .model, millis: 0)
        let agrees: Bool
        let explanation: String
        if let blocker {
            v.safeToDelete = false
            agrees = false
            explanation = L("Katılmıyorum: \(blocker)", "I don't agree: \(blocker)", "Не согласен: \(blocker)")
        } else if v.safeToDelete {
            agrees = true
            explanation = L("Katılıyorum: \(v.reason)", "I agree: \(v.reason)", "Согласен: \(v.reason)")
        } else if v.kind == "app_data" || v.kind == "leftover" || (facts.ownerInstalled == false) {
            // Data of an app: deletable if the user is done with the app; the facts didn't find personal files.
            v.safeToDelete = true
            v.source = .model
            agrees = true
            let owner = facts.ownerInstalled == false
                ? L(" Sahibi olan uygulama kurulu değil.", " The app it belongs to isn't installed.", " Приложение-владелец не установлено.") : ""
            explanation = L("Katılıyorum: içinde kişisel dosya görünmüyor.\(owner) Uygulamanın verisi; silersen ayarları gider.",
                            "I agree: no personal files show up inside.\(owner) It's app data; deleting it resets the app.",
                            "Согласен: личных файлов внутри не видно.\(owner) Это данные приложения; удаление сбросит его.")
            v.reason = explanation
        } else {
            agrees = false
            explanation = L("Katılmıyorum: \(v.reason) Yine de istersen kendin seçebilirsin.",
                            "I don't agree: \(v.reason) You can still select it yourself.",
                            "Не согласен: \(v.reason) Вы всё равно можете выбрать это сами.")
        }
        BrainGate.apply(path: (path as NSString).expandingTildeInPath, to: &v)
        if !v.safeToDelete && agrees {
            // The gate overruled: never report agreement on something that stays protected.
            let out = Outcome(verdict: v, agrees: false,
                              explanation: L("Katılmıyorum: güvenlik kuralı kişisel ve sistem dosyalarını silinebilir saymaz.",
                                             "I don't agree: the safety rules never treat personal or system files as deletable.",
                                             "Не согласен: правила безопасности не считают личные и системные файлы удаляемыми."),
                              millis: ms(since: start))
            log(path: display, claim: claim, note: note, previous: previous, outcome: out, facts: facts)
            return out
        }
        let out = Outcome(verdict: v, agrees: agrees, explanation: explanation, millis: ms(since: start))
        if agrees { FeedbackMemory.set(path, claim: .deletable) }
        log(path: display, claim: claim, note: note, previous: previous, outcome: out, facts: facts)
        return out
    }

    /// Applies what the user decided earlier to a fresh verdict (a new scan).
    static func applyMemory(path: String, to v: inout BrainVerdict) {
        guard let claim = FeedbackMemory.claim(for: path) else { return }
        switch claim {
        case .keep:
            v.safeToDelete = false
            v.reason = L("Senin kararınla korunuyor; bir daha seçilmez.", "Kept by your decision; it won't be selected again.",
                         "Сохраняется по вашему решению; больше не будет выбрано.")
        case .deletable:
            if !v.safeToDelete {
                v.safeToDelete = true
                v.reason = L("Daha önce silinebilir dedin ve kontrol de bunu doğruladı.", "You said earlier it can go, and the re-check agreed.",
                             "Ранее вы отметили, что можно удалить, и проверка это подтвердила.")
            }
        }
        BrainGate.apply(path: (path as NSString).expandingTildeInPath, to: &v)
    }

    // MARK: Facts

    private static let personalExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "gif", "tif", "tiff", "raw", "cr2", "nef", "dng", "psd", "ai", "sketch", "fig",
        "mov", "mp4", "m4v", "mkv", "avi", "webm", "m4a", "mp3", "wav", "aiff", "flac",
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "key", "pages", "numbers", "rtf", "odt", "txt", "md", "tex", "csv",
    ]

    static func gather(path: String, inUse: Bool, lastUsed: Date?) -> Facts {
        let fm = FileManager.default
        let full = (path as NSString).expandingTildeInPath
        var f = Facts()
        f.inUse = inUse
        f.personalPath = BrainGate.isPersonal(full)
        f.systemPath = BrainGate.isSystem(full)
        f.homeConfig = BrainGate.isHomeConfig(full)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: full, isDirectory: &isDir) else { f.exists = false; return f }
        f.days = Fmt.days(since: lastUsed ?? (try? fm.attributesOfItem(atPath: full))?[.modificationDate] as? Date)

        var counts: [String: Int] = [:]
        func count(_ name: String) {
            let ext = (name as NSString).pathExtension.lowercased()
            f.files += 1
            if personalExtensions.contains(ext) { f.personalFiles += 1 }
            if !ext.isEmpty { counts[ext, default: 0] += 1 }
        }
        if isDir.boolValue {
            if let e = fm.enumerator(at: URL(fileURLWithPath: full), includingPropertiesForKeys: [.isRegularFileKey],
                                     options: [.skipsPackageDescendants]) {
                for case let url as URL in e {
                    if (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { count(url.lastPathComponent) }
                    if f.files >= 5000 { break }
                }
            }
        } else {
            count(full)
        }
        f.topExtensions = counts.sorted { $0.value > $1.value }.prefix(3).map(\.key)

        // Owner app: a bundle id among the path's parts (com.spotify.client, com.spotify.client.helper…).
        for part in full.split(separator: "/").reversed() {
            let id = part.lowercased().replacingOccurrences(of: ".savedstate", with: "")
            let pieces = id.split(separator: ".")
            guard pieces.count >= 3, pieces.allSatisfy({ !$0.isEmpty }) else { continue }
            for n in stride(from: pieces.count, through: 3, by: -1) {
                let candidate = pieces.prefix(n).joined(separator: ".")
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: candidate) {
                    f.ownerApp = (url.lastPathComponent as NSString).deletingPathExtension
                    f.ownerInstalled = true
                    f.ownerRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: candidate).isEmpty
                    return f
                }
            }
            f.ownerInstalled = false
            return f
        }
        return f
    }

    // MARK: Log

    private struct Entry: Encodable {
        var t: Int
        var path: String
        var claim: Claim
        var note: String
        var previous: BrainVerdict?
        var after: BrainVerdict
        var agrees: Bool
        var facts: Facts
    }

    /// `brain-feedback.jsonl`: the material for teaching the model the re-check (dataset v2).
    private static func log(path: String, claim: Claim, note: String, previous: BrainVerdict?, outcome: Outcome, facts: Facts) {
        if claim == .keep { FeedbackMemory.set((path as NSString).expandingTildeInPath, claim: .keep) }
        let entry = Entry(t: Int(Date().timeIntervalSince1970), path: path, claim: claim, note: note, previous: previous,
                          after: outcome.verdict, agrees: outcome.agrees, facts: facts)
        guard var data = try? JSONEncoder().encode(entry) else { return }
        data.append(0x0A)
        let url = BrainStorage.dir.appendingPathComponent("brain-feedback.jsonl")
        try? FileManager.default.createDirectory(at: BrainStorage.dir, withIntermediateDirectories: true)
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(data)
            try? h.close()
        } else {
            try? data.write(to: url)
        }
    }

    private static func ms(since d: Date) -> Int { Int(Date().timeIntervalSince(d) * 1000) }

    private static func pick(_ l: UILanguage, _ tr: String, _ en: String, _ ru: String) -> String {
        switch l {
        case .tr: tr
        case .en: en
        case .ru: ru
        }
    }
}

/// What the user decided about a path (keep / can go), remembered across scans. A few KB at most.
enum FeedbackMemory {
    private static var url: URL { BrainStorage.dir.appendingPathComponent("feedback-memory.json") }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: AIFeedback.Claim]?

    private static func load() -> [String: AIFeedback.Claim] {
        if let cache { return cache }
        let m = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([String: AIFeedback.Claim].self, from: $0) } ?? [:]
        cache = m
        return m
    }

    static func claim(for path: String) -> AIFeedback.Claim? {
        lock.lock(); defer { lock.unlock() }
        return load()[(path as NSString).expandingTildeInPath]
    }

    static func set(_ path: String, claim: AIFeedback.Claim?) {
        lock.lock(); defer { lock.unlock() }
        var m = load()
        m[(path as NSString).expandingTildeInPath] = claim
        if m.count > 2000 { m = Dictionary(uniqueKeysWithValues: m.prefix(2000).map { ($0.key, $0.value) }) }
        cache = m
        try? FileManager.default.createDirectory(at: BrainStorage.dir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(m).write(to: url, options: .atomic)
    }
}
