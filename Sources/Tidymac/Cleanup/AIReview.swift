import Foundation

/// Turns a cleanup item into the question the model was trained on: a home-relative path plus a short context note
/// in the same wording as the training data (notes/ml/gen_dataset.py, CTX).
enum AIReview {
    static func query(for item: CleanupItem, language: UILanguage) -> BrainQuery {
        let path = item.urls.first.map { Fmt.displayPath($0.path) } ?? item.detail
        return BrainQuery(path: path, context: context(for: item, language: language))
    }

    /// Items the model may select on its own when the rules don't. Large and old files, downloads, the Trash and
    /// unrecognized (sensitive) items can hold personal data, so only the user selects those. On real disks v0 of the
    /// model called a project's data archive and a folder of videos in Downloads "safe to delete".
    static func mayAdd(_ item: CleanupItem) -> Bool {
        !item.sensitive && ![.largeFiles, .downloads, .trash].contains(item.category)
    }

    static func context(for item: CleanupItem, language: UILanguage) -> String? {
        if item.inUse {
            return pick(language, "(uygulama açık)", "(app running)", "(приложение запущено)")
        }
        guard let days = Fmt.days(since: item.lastUsed) else { return nil }
        if days <= 0 {
            return pick(language, "(bugün değişti)", "(modified today)", "(изменено сегодня)")
        }
        return pick(language, "(son değişiklik \(days) gün önce)", "(last modified \(days) days ago)",
                    "(изменено \(days) дн. назад)")
    }

    /// Context for an uninstaller find, in the training wording: installers and old copies of the app get the
    /// "is installed" note (the app is installed until it's removed), everything else its last-modified age.
    static func context(for file: AppFile, appName: String, language: UILanguage) -> String? {
        guard let days = Fmt.days(since: file.modified) else { return nil }
        if file.kind == .installers {
            return pick(language, "(\(appName) kurulu, \(days) gün önce indirildi)", "(\(appName) is installed, downloaded \(days) days ago)",
                        "(\(appName) установлено, скачано \(days) дн. назад)")
        }
        if days <= 0 {
            return pick(language, "(bugün değişti)", "(modified today)", "(изменено сегодня)")
        }
        return pick(language, "(son değişiklik \(days) gün önce)", "(last modified \(days) days ago)",
                    "(изменено \(days) дн. назад)")
    }

    private static func pick(_ l: UILanguage, _ tr: String, _ en: String, _ ru: String) -> String {
        switch l {
        case .tr: tr
        case .en: en
        case .ru: ru
        }
    }
}
