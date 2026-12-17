import Foundation
import SwiftUI

import AppKit

/// `Tidymac --snapshot <klasör>` : ana pencerenin her sekmesini PNG olarak kaydeder (görsel kontrol için).
enum Snapshot {
    static var directory: String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    @MainActor
    static func run(to dir: String) async {
        let state = AppState.shared
        // Depolama haritası dolu görünsün: proje klasörünü (yoksa ev klasörünü) taramaya başla.
        state.storage.scan(path: Prefs.roots.first ?? NSHomeDirectory())
        Task { await state.processes.autoRefresh(every: 3) }
        Task { await state.servers.refresh() }
        Task { await state.smart.analyze() }
        Task { await state.uninstall.load() }
        try? await Task.sleep(nanoseconds: 45_000_000_000)  // taramalar bitsin
        if ProcessInfo.processInfo.environment["TIDY_DEMO"] != nil { state.smart.keepOnlyDemo(roots: Prefs.roots) }
        if let root = state.storage.root {
            state.storage.selection = root.children.first { $0.kind == .directory }
        }
        // Kaldırıcı: en büyük uygulama seçili görünsün (verileriyle).
        let preferred = ["Visual Studio Code", "Spotify", "Google Chrome"]
        if let big = state.uninstall.apps.first(where: { preferred.contains($0.name) })
            ?? state.uninstall.apps.max(by: { $0.bundleSize < $1.bundleSize }) {
            state.uninstall.select(.app(big.id))
        }
        // AI scan mode: let the model finish its review so the Cleanup tab shows its verdicts.
        if state.cleanup.scanMode == .ai {
            await state.cleanup.scanAll()
            state.cleanupRequest = CleanupRequest(category: .devCaches)
        }
        for tab in MainTab.allCases {
            state.tab = tab
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil && $0.frame.width > 600 }),
                  let view = window.contentView else { continue }
            save(view, to: "\(dir)/\(tab.rawValue).png")
        }
        renderMenuPanel(state, to: "\(dir)/menubar.png")
        exit(0)
    }

    private static func save(_ view: NSView, to path: String) {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// Menü çubuğu panelini ekran dışı bir pencerede çizip kaydeder.
    @MainActor
    private static func renderMenuPanel(_ state: AppState, to path: String) {
        let root = MenuBarPanel()
            .withStores(state)
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: root)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSApp.appearance ?? NSApp.effectiveAppearance
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        save(host, to: path)
        window.orderOut(nil)
    }
}

/// `Tidymac --selftest [klasör]` : hiçbir şey silmeden ölçümleri ve taramaları konsola yazar.
enum SelfTest {
    static var isRequested: Bool { CommandLine.arguments.contains("--selftest") }

    /// `--selftest --smart`: yalnızca Akıllı Temizlik analizini yazar (silmez; boyut geçmişine gözlem ekler).
    @MainActor
    static func runSmart() async {
        let t = Date()
        let smart = SmartStore()
        await smart.analyze()
        print("== Akıllı Temizlik (\(smart.items.count) öğe, \(String(format: "%.1f", Date().timeIntervalSince(t))) sn)")
        print("  izlenen \(smart.stats.observedPaths) · karar \(smart.stats.decisions) · elenen \(smart.stats.hidden) · disk \(Fmt.bytes(smart.stats.diskBytes))")
        for item in smart.items {
            let section = item.section == .suggest ? "ÖNERİ" : item.section == .regrows ? "GERİ DOLAN" : "KORU"
            print("  [\(section)] \(Fmt.bytes(item.size).padding(toLength: 10, withPad: " ", startingAt: 0)) \(String(format: "%.2f", item.score)) \(item.kind.rawValue) · \(item.title)")
            print("        \(item.facts.map(\.text).joined(separator: " · "))")
        }
        var rusage = rusage_info_v4()
        _ = withUnsafeMutablePointer(to: &rusage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        print("  bellek (phys_footprint): \(Fmt.memory(rusage.ri_phys_footprint))")
        exit(0)
    }

    /// `--selftest --brain`: loads the model, classifies sample paths and checks the v2.5 memory limits
    /// (≤100 MB idle, ≤500 MB while the model works, back near idle after it unloads).
    @MainActor
    static func runBrain() async {
        let mb = { (b: UInt64) in Double(b) / 1_048_576 }
        print("== Model brain")
        print("  model: \(ModelBrain.modelPath) \(ModelBrain.isModelInstalled ? "" : "(MISSING)")")
        try? await Task.sleep(for: .seconds(2))
        let idle = MemoryFootprint.current()
        print(String(format: "  idle footprint: %.0f MB", mb(idle)))

        await BrainWorkerClient.shared.setIdleSeconds(3)
        let home = NSHomeDirectory()
        let samples: [BrainQuery] = [
            BrainQuery(path: "~/Library/Caches/com.hnc.Discord"),
            BrainQuery(path: "~/Desktop/Ekran Resmi 2025-03-02 14.10.png"),
            BrainQuery(path: "~/Projects/okul-projesi/node_modules", context: "(son değişiklik 90 gün önce)"),
            BrainQuery(path: "/System/Library/Frameworks"),
            BrainQuery(path: "~/Library/Application Support/MobileSync/Backup/00008110-001A"),
            BrainQuery(path: "~/Downloads/Spotify-1.2.dmg", context: "(Spotify kurulu, 40 gün önce indirildi)"),
            BrainQuery(path: "\(home)/Library/Developer/Xcode/DerivedData"),
            BrainQuery(path: "~/Library/Caches/com.spotify.client", context: "(uygulama açık)"),
        ]
        var peakApp = idle, peakHelper: UInt64 = 0
        let t = Date()
        for q in samples {
            let v = await ModelBrain.shared.classify(q, language: .tr)
            peakApp = max(peakApp, MemoryFootprint.current())
            if let pid = await BrainWorkerClient.shared.helperPID, let f = MemoryFootprint.of(pid) { peakHelper = max(peakHelper, f) }
            if let v {
                print("  \(v.safeToDelete ? "SİL " : "KORU") \(v.kind.padding(toLength: 9, withPad: " ", startingAt: 0)) \(v.source == .gate ? "[kapı]" : "      ") \(String(format: "%5d", v.millis)) ms  \(q.path)")
                print("        \(v.reason)")
            } else {
                print("  ????  (no answer)  \(q.path)")
            }
        }
        let total = peakApp + peakHelper
        print(String(format: "  %d paths in %.1f s · peak: app %.0f MB + helper %.0f MB = %.0f MB", samples.count,
                     Date().timeIntervalSince(t), mb(peakApp), mb(peakHelper), mb(total)))
        try? await Task.sleep(for: .seconds(6))
        let after = MemoryFootprint.current()
        let helperAlive = await BrainWorkerClient.shared.helperPID != nil
        print(String(format: "  after idle exit: app %.0f MB, helper %@", mb(after), helperAlive ? "STILL RUNNING" : "exited"))
        let ok1 = mb(idle) <= 100, ok2 = mb(total) <= 500, ok3 = !helperAlive && mb(after) <= 100
        print("  limit idle ≤100 MB: \(ok1 ? "PASS" : "FAIL") · working ≤500 MB: \(ok2 ? "PASS" : "FAIL") · back to idle ≤100 MB: \(ok3 ? "PASS" : "FAIL")")
        exit(ok1 && ok2 && ok3 ? 0 : 1)
    }

    /// `--selftest --ai-scan`: a real Cleanup scan, then the AI review on its items. Prints how long the review takes,
    /// the memory peak (app + helper) and where the model's pick differs from the Balanced rules. Deletes nothing.
    @MainActor
    static func runAIScan() async {
        let mb = { (b: UInt64) in Double(b) / 1_048_576 }
        print("== AI scan")
        let store = CleanupStore()
        await BrainWorkerClient.shared.setIdleSeconds(3)
        let t0 = Date()
        await store.scanAll()
        print(String(format: "  normal scan: %d items, %@ in %.1f s", store.items.count, Fmt.bytes(store.totalSize),
                     Date().timeIntervalSince(t0)))
        let idle = MemoryFootprint.current()
        var peakApp = idle, peakHelper: UInt64 = 0
        let sampler = Task { @MainActor in
            while !Task.isCancelled {
                peakApp = max(peakApp, MemoryFootprint.current())
                if let pid = await BrainWorkerClient.shared.helperPID, let f = MemoryFootprint.of(pid) {
                    peakHelper = max(peakHelper, f)
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        let t1 = Date()
        await store.reviewWithAI()
        let reviewTime = Date().timeIntervalSince(t1)
        sampler.cancel()
        let reviewed = store.items.filter { store.aiVerdicts[$0.id] != nil }.sorted { $0.size > $1.size }
        print(String(format: "  AI review: %d items in %.1f s (%.2f s/item)", reviewed.count, reviewTime,
                     reviewTime / Double(max(1, reviewed.count))))
        var differ = 0
        for item in reviewed {
            let v = store.aiVerdicts[item.id]!
            let ai = store.includes(.ai, item), rules = CleanupPreset.balanced.includes(item)
            if ai != rules { differ += 1 }
            let mark = ai == rules ? "  " : (ai ? "+ " : "- ")
            print("  \(mark)\(ai ? "SİL " : "KORU") \(v.kind.padding(toLength: 9, withPad: " ", startingAt: 0)) \(v.source == .gate ? "[kapı]" : "      ") \(Fmt.bytes(item.size).padding(toLength: 9, withPad: " ", startingAt: 0)) \(AIReview.query(for: item, language: Lang.current).path) \(AIReview.context(for: item, language: Lang.current) ?? "")")
            print("        \(v.reason)")
        }
        let aiSize = store.summary.presetSizes[.ai] ?? 0, balSize = store.summary.presetSizes[.balanced] ?? 0
        print("  differs from Balanced: \(differ) of \(reviewed.count) (+ model selects, - model keeps)")
        print("  selected size: AI \(Fmt.bytes(aiSize)) · Balanced \(Fmt.bytes(balSize))")
        print(String(format: "  peak: app %.0f MB + helper %.0f MB = %.0f MB (limit 500)", mb(peakApp), mb(peakHelper),
                     mb(peakApp + peakHelper)))
        try? await Task.sleep(for: .seconds(6))
        let helperAlive = await BrainWorkerClient.shared.helperPID != nil
        print(String(format: "  after: app %.0f MB, helper %@", mb(MemoryFootprint.current()), helperAlive ? "STILL RUNNING" : "exited"))
        exit(mb(peakApp + peakHelper) <= 500 && !helperAlive ? 0 : 1)
    }

    /// `--selftest --fill`: FillTracker's folder sizes with an unreadable (chmod 000) and a skipped folder in the tree.
    /// Each folder must get exactly its own size; then the real home folder is measured once.
    @MainActor
    static func runFill() async {
        print("== Fill tracker")
        let fm = FileManager.default
        let root = (NSTemporaryDirectory() as NSString).appendingPathComponent("tidymac-filltest-\(getpid())")
        let mb = 1_048_576
        let layout: [(String, Int)] = [("a", 30), ("locked", 20), ("skipme", 40), ("nest/inner", 15), ("z", 25), ("y", 12)]
        for (dir, size) in layout {
            let d = (root as NSString).appendingPathComponent(dir)
            try? fm.createDirectory(atPath: d, withIntermediateDirectories: true)
            fm.createFile(atPath: d + "/data.bin", contents: Data(repeating: 1, count: size * mb))
        }
        let locked = root + "/locked"
        chmod(locked, 0)
        defer {
            chmod(locked, 0o755)
            try? fm.removeItem(atPath: root)
        }
        var out: [String: Int64] = [:]
        FillTracker.walk(root, maxDepth: 3, skip: [root + "/skipme"], keepAbove: 10_000_000, into: &out)
        let expected: [String: Int] = ["a": 30, "nest": 15, "nest/inner": 15, "z": 25, "y": 12]
        var ok = true
        for (rel, want) in expected.sorted(by: { $0.key < $1.key }) {
            let got = Int((out[root + "/" + rel] ?? 0) / Int64(mb))
            let pass = abs(got - want) <= 1
            ok = ok && pass
            print("  \(pass ? "ok  " : "FAIL") \(rel): \(got) MB (want \(want))")
        }
        for rel in ["locked", "skipme"] where out[root + "/" + rel] != nil {
            ok = false
            print("  FAIL \(rel) should not be recorded, got \(Fmt.bytes(out[root + "/" + rel]!))")
        }
        if out.count != expected.count {
            ok = false
            print("  FAIL recorded \(out.count) folders, want \(expected.count): \(out.keys.sorted())")
        }
        print("  tree test: \(ok ? "PASS" : "FAIL")")

        let t = Date()
        let real = await Task.detached { FillTracker.measure() }.value
        let home = NSHomeDirectory()
        print(String(format: "  home measured in %.1f s, %d folders", Date().timeIntervalSince(t), real.count))
        for rel in ["Library", "Library/Caches", "Library/Application Support", "Library/Caches/FamilyCircle"] {
            print("  ~/\(rel): \(real[home + "/" + rel].map { Fmt.bytes($0) } ?? "not recorded (<10 MB)")")
        }
        exit(ok ? 0 : 1)
    }

    private static func argument(after flag: String, offset: Int = 1) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), args.indices.contains(i + offset) else { return nil }
        return args[i + offset]
    }

    /// `--selftest --export-queries <out.jsonl>`: runs a normal Cleanup scan and writes every item's facts (path,
    /// age, in use, category, rule decisions) as JSON lines, as the input for the model's real-disk eval set.
    @MainActor
    static func runExportQueries(to out: String) async {
        let store = CleanupStore()
        await store.scanAll()
        var lines: [String] = []
        for item in store.items.sorted(by: { $0.size > $1.size }) {
            let row: [String: Any] = [
                "path": item.urls.first.map { Fmt.displayPath($0.path) } ?? item.detail,
                "days": Fmt.days(since: item.lastUsed) as Any,
                "in_use": item.inUse, "category": item.category.rawValue, "sensitive": item.sensitive,
                "size": item.size, "title": item.title, "note": item.note as Any,
                "balanced": CleanupPreset.balanced.includes(item), "aggressive": CleanupPreset.aggressive.includes(item),
            ]
            if let d = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]),
               let line = String(data: d, encoding: .utf8) { lines.append(line) }
        }
        try? (lines.joined(separator: "\n") + "\n").write(toFile: out, atomically: true, encoding: .utf8)
        print("  exported \(lines.count) items to \(out)")
        exit(0)
    }

    /// `--selftest --eval <in.jsonl> <out.jsonl>`: asks the bundled (or TIDY_MODEL) model each prompt exactly as the
    /// app does, through the TidymacBrain helper. Input lines: {"id", "lang": "tr|en|ru", "user"}. Output lines add
    /// the raw model text and the time it took. Scoring is done by notes/ml/eval_real.py.
    @MainActor
    static func runEval(input: String, output: String) async {
        guard let text = try? String(contentsOfFile: input, encoding: .utf8) else { print("  cannot read \(input)"); exit(1) }
        let worker = BrainWorkerClient.shared
        let gated = CommandLine.arguments.contains("--gated")
        var out: [String] = []
        let t0 = Date()
        let rows = text.split(separator: "\n").compactMap {
            (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any]
        }
        for (n, row) in rows.enumerated() {
            guard let id = row["id"], let user = row["user"] as? String else { continue }
            let lang: UILanguage = switch row["lang"] as? String { case "en": .en; case "ru": .ru; default: .tr }
            let start = Date()
            var answer = (try? await worker.generate(model: ModelBrain.modelPath, system: BrainPrompts.system(lang),
                                                     user: user, maxTokens: 160, stopAfterJSON: true)) ?? ""
            // --gated: what the app shows after the safety gate, not the raw model output.
            if gated, let path = row["path"] as? String, let raw = BrainParser.verdict(from: answer) {
                var v = BrainVerdict(kind: raw.kind, regenerable: raw.regenerable, personal: raw.personal,
                                     safeToDelete: raw.safe_to_delete, reason: raw.reason, source: .model, millis: 0)
                BrainGate.apply(path: path, to: &v)
                let out: [String: Any] = ["kind": v.kind, "regenerable": v.regenerable, "personal": v.personal,
                                          "safe_to_delete": v.safeToDelete, "reason": v.reason]
                if let d = try? JSONSerialization.data(withJSONObject: out) { answer = String(decoding: d, as: UTF8.self) }
            }
            let result: [String: Any] = ["id": id, "text": answer, "millis": Int(Date().timeIntervalSince(start) * 1000)]
            if let d = try? JSONSerialization.data(withJSONObject: result), let line = String(data: d, encoding: .utf8) {
                out.append(line)
            }
            if (n + 1) % 25 == 0 { print("  \(n + 1)/\(rows.count)") }
        }
        try? (out.joined(separator: "\n") + "\n").write(toFile: output, atomically: true, encoding: .utf8)
        print(String(format: "  %d answers in %.0f s -> %@", out.count, Date().timeIntervalSince(t0), output))
        await worker.stop()
        exit(0)
    }

    /// `--selftest --full-uninstall <app name or bundle id>`: dry run of the uninstaller's Full uninstall on a real
    /// app. Prints what the rules find, what the deep search adds, the model's verdicts and what would be selected.
    /// Nothing is deleted.
    @MainActor
    static func runFullUninstall(_ query: String) async {
        let mb = { (b: UInt64) in Double(b) / 1_048_576 }
        print("== Full uninstall (dry run): \(query)")
        let store = UninstallStore()
        await BrainWorkerClient.shared.setIdleSeconds(3)
        await store.load()
        let q = query.lowercased()
        guard let app = store.apps.first(where: { $0.bundleID.lowercased() == q || $0.name.lowercased() == q }) else {
            print("  no installed app named \(query)")
            exit(1)
        }
        print("  \(app.name) \(app.bundleID)  model ready: \(store.modelReady)")
        store.select(.app(app.id))
        while store.loadingFiles { try? await Task.sleep(for: .milliseconds(100)) }
        let ruleCount = store.files.count
        var peakApp = MemoryFootprint.current(), peakHelper: UInt64 = 0
        let sampler = Task { @MainActor in
            while !Task.isCancelled {
                peakApp = max(peakApp, MemoryFootprint.current())
                if let pid = await BrainWorkerClient.shared.helperPID, let f = MemoryFootprint.of(pid) { peakHelper = max(peakHelper, f) }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        let t0 = Date()
        await store.fullUninstall()
        sampler.cancel()
        print(String(format: "  rules: %d items · full uninstall added %d · %.1f s", ruleCount, store.files.count - ruleCount,
                     Date().timeIntervalSince(t0)))
        for f in store.files {
            let sel = store.checked.contains(f.id) ? "[x]" : "[ ]"
            let tag = f.deep ? "+" : " "
            print("  \(sel)\(tag) \(f.kind.title.padding(toLength: 22, withPad: " ", startingAt: 0)) \(String(describing: f.match).padding(toLength: 11, withPad: " ", startingAt: 0)) \(Fmt.bytes(f.size).padding(toLength: 9, withPad: " ", startingAt: 0)) \(f.displayPath)\(f.needsAdmin ? " [admin]" : "")")
            if let n = f.note { print("         \(n)") }
            if let v = store.verdicts[f.id] {
                print("         AI: \(v.safeToDelete ? "delete" : "keep") \(v.kind)\(v.personal ? " personal" : "")\(v.source == .gate ? " [gate]" : "") — \(v.reason)")
            }
        }
        if let m = store.message { print("  \(m)") }
        print(String(format: "  selected %d items, %@ · peak app %.0f MB + helper %.0f MB", store.checkedFiles.count,
                     Fmt.bytes(store.checkedSize), mb(peakApp), mb(peakHelper)))
        exit(0)
    }

    /// `--selftest --feedback <fixture dir>`: the feedback re-check on real paths (read only) plus a fixture folder of
    /// videos named like a cache. Run with TIDY_BRAIN_DIR set so the user's feedback memory and log stay untouched.
    @MainActor
    static func runFeedback(fixture: String) async {
        let mb = { (b: UInt64) in Double(b) / 1_048_576 }
        print("== AI feedback re-check")
        guard ProcessInfo.processInfo.environment["TIDY_BRAIN_DIR"] != nil else { print("  set TIDY_BRAIN_DIR first"); exit(1) }
        await BrainWorkerClient.shared.setIdleSeconds(3)
        let fm = FileManager.default
        let videos = fixture + "/SomeApp/Cache"
        try? fm.createDirectory(atPath: videos, withIntermediateDirectories: true)
        for i in 1...5 { fm.createFile(atPath: videos + "/clip\(i).mp4", contents: Data(count: 1024)) }
        let h = NSHomeDirectory()
        let cases: [(String, AIFeedback.Claim, Bool, String)] = [
            (h + "/Library/Caches/com.spotify.client", .deletable, true, "cache, app closed"),
            (h + "/Library/Caches/com.anthropic.claudefordesktop", .deletable, false, "cache, app running"),
            (h + "/Downloads/kick clip", .deletable, false, "personal folder"),
            (h + "/Library/Application Support/Spotify", .deletable, true, "app data, user done with the app"),
            (videos, .deletable, false, "videos in a cache-like folder"),
            (h + "/.vscode", .keep, true, "user keeps extensions"),
            (h + "/Library/Logs/Claude", .keep, true, "user keeps logs the model calls deletable"),
        ]
        var peakApp = MemoryFootprint.current(), peakHelper: UInt64 = 0
        let sampler = Task { @MainActor in
            while !Task.isCancelled {
                peakApp = max(peakApp, MemoryFootprint.current())
                if let pid = await BrainWorkerClient.shared.helperPID, let f = MemoryFootprint.of(pid) { peakHelper = max(peakHelper, f) }
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        var ok = true
        for (path, claim, expectAgree, label) in cases {
            guard fm.fileExists(atPath: path) else { print("  skip (missing): \(Fmt.displayPath(path))"); continue }
            let running = NSWorkspace.shared.runningApplications.contains { path.lowercased().contains(($0.bundleIdentifier ?? "#").lowercased()) }
            guard let out = await AIFeedback.recheck(path: path, inUse: running, lastUsed: nil, previous: nil, claim: claim,
                                                      note: "test", language: Lang.current) else { print("  no answer: \(path)"); ok = false; continue }
            let pass = out.agrees == expectAgree && !(out.verdict.safeToDelete && (BrainGate.isPersonal(path) || BrainGate.isSystem(path)))
            if !pass { ok = false }
            print("  \(pass ? "PASS" : "FAIL") \(claim.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)) \(label) — \(Fmt.displayPath(path)) (\(out.millis) ms)")
            print("        \(out.agrees ? "agrees" : "disagrees"), safe=\(out.verdict.safeToDelete): \(out.explanation)")
        }
        // Remembered across scans
        var v = BrainVerdict(kind: "logs", regenerable: true, personal: false, safeToDelete: true, reason: "", source: .model, millis: 0)
        AIFeedback.applyMemory(path: h + "/Library/Logs/Claude", to: &v)
        let remembered = !v.safeToDelete
        print("  \(remembered ? "PASS" : "FAIL") a kept path stays kept on the next scan")
        if !remembered { ok = false }
        try? await Task.sleep(for: .seconds(4))
        sampler.cancel()
        let helperLeft = await BrainWorkerClient.shared.helperPID != nil
        print(String(format: "  peak: app %.0f MB + helper %.0f MB = %.0f MB (limit 500) · helper exited: %@", mb(peakApp), mb(peakHelper),
                     mb(peakApp + peakHelper), helperLeft ? "no" : "yes"))
        if peakApp + peakHelper > 500 * 1_048_576 { ok = false }
        exit(ok ? 0 : 1)
    }

    /// `--selftest --gate`: the safety gate's rules on fixed paths (no model). A verdict that says "safe" must stay
    /// safe only where it is a real cache.
    static func runGate() {
        print("== Safety gate")
        let h = NSHomeDirectory()
        let cases: [(String, Bool)] = [   // (path, may stay safe)
            (h + "/.claude", false), (h + "/.claude/projects", false), (h + "/.ssh", false), (h + "/.ssh/id_ed25519", false),
            (h + "/.aws/credentials", false), (h + "/.kube/config", false), (h + "/.gnupg", false), (h + "/.zsh_history", false),
            (h + "/.config/nvim", false), (h + "/.local/share/zoxide", false), (h + "/.vscode/extensions", false),
            (h + "/.ollama/models/blobs", false), (h + "/.cache/huggingface/hub", false), (h + "/.lmstudio/models", false),
            (h + "/Documents/cache", false), (h + "/Downloads/build", false), (h + "/Library/Developer/CoreSimulator/Devices", false), (h + "/Library/Keychains/login.keychain-db", false), ("/System/Library", false),
            (h + "/.cache/pip", true), (h + "/.cache/uv", true), (h + "/.npm/_cacache", true), (h + "/.gradle/caches/8.10", true),
            (h + "/.cargo/registry/src", true), (h + "/.kube/cache", true), (h + "/.aws/cli/cache", true),
            (h + "/.android/build-cache", true), (h + "/.Trash", true), (h + "/Library/Caches/com.spotify.client", true),
            (h + "/Projects/app/.next", true), (h + "/Projects/app/node_modules", true),
        ]
        var ok = true
        for (path, staysSafe) in cases {
            var v = BrainVerdict(kind: "cache", regenerable: true, personal: false, safeToDelete: true, reason: "", source: .model, millis: 0)
            BrainGate.apply(path: path, to: &v)
            let pass = v.safeToDelete == staysSafe
            if !pass { ok = false }
            print("  \(pass ? "PASS" : "FAIL") \(staysSafe ? "may delete" : "protected ") \(Fmt.displayPath(path))\(v.personal ? " (personal)" : "")")
        }
        exit(ok ? 0 : 1)
    }

    @MainActor
    static func run() async {
        if CommandLine.arguments.contains("--gate") { runGate() }
        if let dir = argument(after: "--feedback") { await runFeedback(fixture: dir) }
        if let app = argument(after: "--full-uninstall") { await runFullUninstall(app) }
        if let out = argument(after: "--export-queries") { await runExportQueries(to: out) }
        if let input = argument(after: "--eval"), let output = argument(after: "--eval", offset: 2) {
            await runEval(input: input, output: output)
        }
        if CommandLine.arguments.contains("--ai-scan") { await runAIScan() }
        if CommandLine.arguments.contains("--brain") { await runBrain() }
        if CommandLine.arguments.contains("--fill") { await runFill() }
        if CommandLine.arguments.contains("--smart") { await runSmart() }
        let m = MemoryReader.read()
        print("== Bellek")
        print("  kullanılan \(Fmt.memory(m.used)) / \(Fmt.memory(m.total))  app \(Fmt.memory(m.app))  wired \(Fmt.memory(m.wired))  sıkıştırılmış \(Fmt.memory(m.compressed))  önbellek \(Fmt.memory(m.cached))")
        print("  swap \(Fmt.memory(m.swapUsed)) / \(Fmt.memory(m.swapTotal))  baskı \(m.pressure.title)")

        let d = DiskReader.read()
        print("== Disk\n  boş \(Fmt.bytes(d.available)) / \(Fmt.bytes(d.total))  (purgeable dahil \(Fmt.bytes(d.importantAvailable)))")

        let t0 = Date()
        let groups = ProcessInspector.snapshot()
        print("== Süreçler (\(groups.count) grup, \(Int(Date().timeIntervalSince(t0) * 1000)) ms)")
        for g in groups.prefix(8) {
            let cwd = g.processes.first?.cwd.map { " cwd=\(Fmt.displayPath($0))" } ?? ""
            print("  \(Fmt.memory(g.total).padding(toLength: 10, withPad: " ", startingAt: 0)) \(g.name) ×\(g.processes.count)\(g.isProtected ? " [korumalı]" : "")\(g.isDeveloperTool ? " [dev]" : "")\(cwd)")
        }

        let t1 = Date()
        let ctx = await CleanupContext.current()
        let items = await CleanupScanner.scan(context: ctx, autoOnly: false)
        print("== Temizlik taraması (\(items.count) öğe, \(String(format: "%.1f", Date().timeIntervalSince(t1))) sn)")
        for c in CleanupCategory.allCases {
            let list = items.filter { $0.category == c }
            guard !list.isEmpty else { continue }
            let total = list.reduce(Int64(0)) { $0 + $1.size }
            let auto = list.filter(\.autoEligible).reduce(Int64(0)) { $0 + $1.size }
            print("  [\(c.title)] toplam \(Fmt.bytes(total)) · otomatik \(Fmt.bytes(auto))")
            for i in list.prefix(6) {
                print("     \(Fmt.bytes(i.size).padding(toLength: 10, withPad: " ", startingAt: 0)) \(i.autoEligible ? "A" : "-")\(i.defaultSelected ? "S" : "-") \(i.title)\(i.note.map { "  (\($0))" } ?? "")")
            }
        }

        print("== Kipler")
        for p in [CleanupPreset.safe, .balanced, .aggressive] {
            let sel = items.filter(p.includes)
            print("  \(p.title.padding(toLength: 8, withPad: " ", startingAt: 0)) \(sel.count) öğe · \(Fmt.bytes(sel.reduce(0) { $0 + $1.size }))")
        }
        let autoItems = await CleanupScanner.scan(context: ctx, autoOnly: true)
        print("== Otomatik temizlik (silmeden önizleme): \(autoItems.count) öğe · \(Fmt.bytes(autoItems.reduce(0) { $0 + $1.size }))")
        for rule in AutoRule.allCases {
            let list = autoItems.filter { $0.autoRule == rule }
            guard !list.isEmpty else { continue }
            print("  [\(rule.title)] \(Fmt.bytes(list.reduce(0) { $0 + $1.size }))")
            for i in list.prefix(4) { print("     \(Fmt.bytes(i.size).padding(toLength: 10, withPad: " ", startingAt: 0)) \(i.title)\(i.minAgeDays.map { " (\($0)+ gün)" } ?? "")") }
        }
        let skipped = items.filter { $0.autoRule != nil && $0.inUse }
        print("  kullanımda olduğu için atlanan: \(skipped.map(\.title).joined(separator: ", "))")
        let store = CleanupStore()
        await store.scanAll()
        print("  store.summary: total=\(Fmt.bytes(store.summary.total)) presets=\(store.summary.presetSizes.map { "\($0.key.rawValue)=\(Fmt.bytes($0.value))" })")
        let projects = Set(items.compactMap(\.project))
        print("  proje sayısı: \(projects.count)")

        print("== Dev server'lar")
        for s in DevServerFinder.scan().prefix(10) {
            print("  \(s.name) pid=\(s.pid) portlar=\(s.ports) \(s.isApp ? "[uygulama]" : "") cwd=\(s.cwd.map(Fmt.displayPath) ?? "-") süre=\(s.uptime)")
        }

        let args = CommandLine.arguments
        let target = args.firstIndex(of: "--selftest").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
            ?? NSHomeDirectory()
        let t2 = Date()
        let root = DiskScanner.scan(path: target, token: CancelToken()) { _ in }
        print("== Disk haritası: \(Fmt.displayPath(target)) (\(String(format: "%.1f", Date().timeIntervalSince(t2))) sn)")
        if let root {
            var nodes = 0
            func count(_ n: FileNode) { nodes += 1; n.children.forEach(count) }
            count(root)
            print("  toplam \(Fmt.bytes(root.size)), \(root.fileCount) dosya, bellekte \(nodes) düğüm, okunamayan \(root.inaccessibleCount)")
            for c in root.children.prefix(10) {
                let s = c.safety
                print("     \(Fmt.bytes(c.size).padding(toLength: 10, withPad: " ", startingAt: 0)) [\(s.level.title)] \(c.name)")
            }
        }
        exit(0)
    }
}
