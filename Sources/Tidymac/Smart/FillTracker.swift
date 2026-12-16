import AppKit
import Darwin

/// "Son temizlikten bu yana ne doldu?": temizlik bitince klasör boyutlarının fotoğrafı çekilir,
/// sonra bugünkü boyutlarla karşılaştırılır. Akıllı Temizlik modelinden tamamen bağımsızdır.
struct FillSnapshot: Codable {
    var date: Double
    var free: Int64
    /// Mutlak yol → bayt (ev klasöründe 3 seviyeye kadar, /Applications'ta 1 seviye; 10 MB altı tutulmaz)
    var dirs: [String: Int64]
}

struct FillRow: Identifiable {
    var path: String
    var growth: Int64
    var now: Int64
    var isNew: Bool
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
    var parent: String { Fmt.displayPath((path as NSString).deletingLastPathComponent) }
}

enum FillTracker {
    static let keepAbove: Int64 = 10_000_000
    static let showAbove: Int64 = 50_000_000

    /// Okunması macOS'ta gizlilik penceresi açtıran ya da buluttan indirme tetikleyebilen yerler.
    private static var skip: Set<String> {
        let home = NSHomeDirectory()
        return [home + "/Library/Containers", home + "/Library/Group Containers", home + "/Library/Mobile Documents",
                home + "/Library/CloudStorage", home + "/.Trash"]
    }

    /// Tek geçişte klasör boyutları. Arka planda çalışır; ev klasörü için onlarca saniye sürebilir.
    static func measure() -> [String: Int64] {
        var out: [String: Int64] = [:]
        walk(NSHomeDirectory(), maxDepth: 3, into: &out)
        walk("/Applications", maxDepth: 1, into: &out)
        return out
    }

    private static func walk(_ root: String, maxDepth: Int, into out: inout [String: Int64]) {
        let skipSet = skip
        var stack: [(path: String, level: Int, size: Int64)] = []
        var seen = Set<UInt64>()
        FTSWalker.walkSkipping(root) { ent in
            let info = Int32(ent.pointee.fts_info)
            let level = Int(ent.pointee.fts_level)
            switch info {
            case FTS_D:
                let path = String(cString: ent.pointee.fts_path)
                if skipSet.contains(path) { return .skip }
                stack.append((path, level, 0))
            case FTS_DP:
                guard let top = stack.popLast() else { break }
                if top.level >= 1, top.level <= maxDepth, top.size >= keepAbove { out[top.path] = top.size }
                if !stack.isEmpty { stack[stack.count - 1].size += top.size }
            case FTS_F, FTS_SL, FTS_DEFAULT:
                if let st = ent.pointee.fts_statp, st.pointee.st_nlink > 1, info == FTS_F,
                   !seen.insert(st.pointee.st_ino).inserted { break }
                if !stack.isEmpty { stack[stack.count - 1].size += FTSWalker.allocated(ent) }
            default:
                break
            }
            return .continue
        }
    }

    /// Büyüyen klasörler. Büyümesi büyük ölçüde (%70) tek bir alt klasörden gelen üst klasör yerine o alt klasör gösterilir.
    static func diff(base: FillSnapshot, now: [String: Int64]) -> [FillRow] {
        var growth: [String: Int64] = [:]
        for (p, size) in now {
            let d = size - (base.dirs[p] ?? 0)
            if d >= showAbove { growth[p] = d }
        }
        let depth: (String) -> Int = { $0.split(separator: "/").count }
        var chosen: [String] = []
        for p in growth.keys.sorted(by: { depth($0) > depth($1) }) {
            let inside = chosen.filter { $0.hasPrefix(p + "/") }
            let explained = inside.reduce(Int64(0)) { $0 + (growth[$1] ?? 0) }
            if explained >= growth[p]! * 7 / 10 { continue }
            chosen.removeAll { $0.hasPrefix(p + "/") }
            chosen.append(p)
        }
        return chosen.map { FillRow(path: $0, growth: growth[$0]!, now: now[$0] ?? 0, isNew: base.dirs[$0] == nil) }
            .sorted { $0.growth > $1.growth }
    }

    // MARK: Disk

    private static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.tidymac", isDirectory: true)
            .appendingPathComponent("fill-baseline.json")
    }

    static func load() -> FillSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FillSnapshot.self, from: data)
    }

    static func save(_ s: FillSnapshot) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: url, options: .atomic) }
    }
}

@MainActor
final class FillStore: ObservableObject {
    @Published private(set) var baseline: FillSnapshot?
    @Published private(set) var rows: [FillRow] = []
    @Published private(set) var filled: Int64 = 0
    @Published private(set) var isMeasuring = false
    @Published private(set) var isCapturing = false
    @Published private(set) var measuredAt: Date?
    private var pendingCapture: Task<Void, Never>?

    init() { baseline = FillTracker.load() }

    var baselineDate: Date? { baseline.map { Date(timeIntervalSince1970: $0.date) } }

    /// Temizlik bittiğinde çağrılır. Art arda silmeler tek bir ölçüme toplanır (20 sn bekler).
    func scheduleBaseline() {
        pendingCapture?.cancel()
        pendingCapture = Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            await captureBaseline()
        }
    }

    func captureBaseline() async {
        guard !isCapturing else { return }
        isCapturing = true
        let snap = await Task.detached(priority: .background) {
            FillSnapshot(date: Date().timeIntervalSince1970, free: DiskReader.read().available, dirs: FillTracker.measure())
        }.value
        FillTracker.save(snap)
        baseline = snap
        rows = []
        filled = 0
        measuredAt = nil
        isCapturing = false
    }

    /// Bugünkü boyutları ölçüp başlangıç noktasıyla karşılaştırır (en fazla 10 dakikada bir).
    func refresh(force: Bool = false) async {
        guard let base = baseline, !isMeasuring else { return }
        if !force, let at = measuredAt, Date().timeIntervalSince(at) < 600 { return }
        isMeasuring = true
        let now = await Task.detached(priority: .utility) { FillTracker.measure() }.value
        var result = FillTracker.diff(base: base, now: now)
        if ProcessInfo.processInfo.environment["TIDY_DEMO"] != nil {
            // README görsellerinde kullanıcının klasör adları görünmesin.
            result = result.filter { r in Prefs.roots.contains { r.path.hasPrefix($0 + "/") } || r.path.hasPrefix("/Applications/") }
        }
        rows = result
        filled = max(0, base.free - DiskReader.read().available)
        measuredAt = Date()
        isMeasuring = false
    }
}
