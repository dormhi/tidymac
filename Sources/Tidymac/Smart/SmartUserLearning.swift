import Foundation
import Darwin

/// Akıllı Temizlik dışında (Detaylı Temizlik, Depolama haritası) verilen kararlar.
/// Silmeden önce, Akıllı Temizlik'in kullandığı özelliklerin dosya sisteminden okunabilen kısmı çıkarılır;
/// geçmişe bağlı olanlar (büyüme, geri dolma, önceki temizlikler) SmartDisk içinde eklenir.
struct UserCleanRecord: Sendable {
    var id: String
    var size: Int64
    var x: FeatureVector
    var kind: SmartKind
    /// 1 = temizledi, 0 = önerildiği halde bilerek bıraktı
    var label: Double
    /// Kararın ağırlığı: Detaylı Temizlik 1, Depolama haritası 0.8, seçimden kaldırma 0.3
    var weight: Double
}

enum SmartUserLearning {
    /// Detaylı Temizlik'te silinen öğeler.
    static func cleaned(_ items: [CleanupItem]) -> [UserCleanRecord] {
        items.compactMap { record(for: $0, label: 1, weight: 1) }
    }

    /// Kipin önceden seçtiği ama kullanıcının bilerek seçimden çıkardığı öğeler: zayıf "dokunma" sinyali.
    static func keptOnPurpose(_ items: [CleanupItem]) -> [UserCleanRecord] {
        items.compactMap { record(for: $0, label: 0, weight: 0.3) }
    }

    private static func record(for item: CleanupItem, label: Double, weight: Double) -> UserCleanRecord? {
        let kind: SmartKind
        var regenerable = true
        switch item.category {
        case .buildArtifacts:
            kind = .projectLeftover
            let name = item.urls.first?.lastPathComponent ?? ""
            regenerable = name != ".venv" && name != "venv"
        case .appCaches, .devCaches:
            kind = .cache
            regenerable = !item.sensitive
        case .xcode:
            kind = .xcode
            regenerable = !item.sensitive
        case .downloads:
            let ext = item.urls.first?.pathExtension.lowercased() ?? ""
            let installer = ["dmg", "pkg", "xip", "iso", "mpkg"].contains(ext)
            kind = installer ? .download : .largeFile
            regenerable = installer
        case .largeFiles:
            kind = .largeFile
            regenerable = false
        case .logs, .trash:
            return nil   // günlük ve Çöp Kutusu boşaltmak "bu tür şeyi silerim" bilgisi vermez
        }
        let idle = Fmt.days(since: item.lastUsed)
        var x = FeatureVector.zeroFeatures
        x[.idle] = FeatureScale.days(idle)
        x[.unopened] = FeatureScale.days(idle)
        x[.lastUsedUnknown] = item.lastUsed == nil ? 1 : 0
        x[.size] = FeatureScale.bytes(item.size)
        x[.regenerable] = regenerable ? 1 : 0
        if kind == .projectLeftover {
            x[.projectBusy] = item.inUse ? 1 : 0
            x[.projectIdle] = FeatureScale.days(idle)
        } else {
            x[.ownerRunning] = item.inUse ? 1 : 0
        }
        return UserCleanRecord(id: item.id, size: item.size, x: x, kind: kind, label: label, weight: weight)
    }

    /// Depolama haritasından silinen dosya ya da klasör. Silmeden önce çağrılmalı (tarihler okunur).
    static func storageDeletion(path: String, size: Int64) -> UserCleanRecord? {
        let home = NSHomeDirectory()
        guard path.hasPrefix(home + "/") else { return nil }
        let name = (path as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()
        let buildNames: Set<String> = ["node_modules", ".next", ".nuxt", "dist", "build", "target", ".turbo",
                                       ".parcel-cache", ".svelte-kit", "DerivedData", ".gradle", "Pods"]
        let kind: SmartKind
        var regenerable = false
        if buildNames.contains(name) || name == ".venv" || name == "venv" {
            kind = .projectLeftover
            regenerable = name != ".venv" && name != "venv"
        } else if path.hasPrefix(home + "/Library/Caches/") || path.contains("/Cache") {
            kind = .cache
            regenerable = true
        } else if path.hasPrefix(home + "/Library/Developer/Xcode/") || path.hasPrefix(home + "/Library/Developer/CoreSimulator/") {
            kind = .xcode
            regenerable = true
        } else if ["dmg", "pkg", "xip", "iso", "mpkg"].contains(ext) {
            kind = .download
            regenerable = true
        } else {
            kind = .largeFile
        }
        var st = stat()
        let modified: Date? = lstat(path, &st) == 0 ? Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)) : nil
        let used = SmartMeasure.lastUsedDate(path)
        let idle = Fmt.days(since: modified)
        let unopened = Fmt.days(since: used) ?? idle
        var x = FeatureVector.zeroFeatures
        x[.idle] = FeatureScale.days(idle)
        x[.unopened] = FeatureScale.days(unopened)
        x[.lastUsedUnknown] = used == nil ? 1 : 0
        x[.size] = FeatureScale.bytes(size)
        x[.regenerable] = regenerable ? 1 : 0
        if kind == .projectLeftover { x[.projectIdle] = FeatureScale.days(idle) }
        return UserCleanRecord(id: path, size: size, x: x, kind: kind, label: 1, weight: 0.8)
    }
}

extension SmartDisk {
    /// Dışarıdan gelen kararları öğrenir. Temizlenenler "temizlendi" olarak da kaydedilir:
    /// sonra geri dolup dolmadıkları da öğrenilir. Dönüş: (güncelleme sayısı, sinir ağı payı, öğrenilen karar)
    func learnFromUser(_ records: [UserCleanRecord]) -> (updates: Int, share: Double, learned: Int) {
        guard !records.isEmpty else { return (0, 0, 0) }
        let diskUsed = SmartExtras.diskUsedFraction
        return update { h, m in
            for r in records {
                var x = r.x
                if let regrow = h.regrowth(r.id) { x[.regrows] = regrow.days <= 7 ? 1 : regrow.days <= 14 ? 0.5 : 0 }
                x[.recentGrowth] = min(1, Double(h.growth(r.id)) / Double(max(1, r.size)))
                x[.burstThenIdle] = h.burst(r.id) == nil ? 0 : 1
                x[.cleanedBefore] = Double(min(h.timesCleaned(r.id), 5)) / 5
                let extras = SmartExtras.make(path: r.id, kind: r.kind, history: h, diskUsed: diskUsed)
                if r.label >= 0.5 {
                    h.recordCleaned(path: r.id, size: r.size, features: x, kind: r.kind)
                }
                // Zayıf "dokunma" sinyali tür/grup istatistiklerini bozmasın: yalnızca güçlü kararlar sayılır.
                if r.label >= 0.5 || r.weight >= 0.5 {
                    h.recordDecision(path: r.id, kind: r.kind, accepted: r.label >= 0.5)
                }
                m.learn(x, kind: r.kind, label: r.label, weight: r.weight, extras: extras)
            }
            return (m.updates, m.netShare ?? 0, records.count)
        }
    }
}
