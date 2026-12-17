import SwiftUI
import AppKit

/// Uygulama kaldırıcı: solda uygulamalar ve silinmiş uygulamaların kalıntıları, sağda seçilenin bütün verileri.
struct UninstallView: View {
    enum Sort: String, CaseIterable, Identifiable {
        case size, name, lastUsed
        var id: String { rawValue }
        var title: String {
            switch self {
            case .size: L("Boyut", "Size", "Размер")
            case .name: L("Ad", "Name", "Имя")
            case .lastUsed: L("Son kullanım", "Last used", "Последнее использование")
            }
        }
    }

    @EnvironmentObject private var store: UninstallStore
    @State private var search = ""
    @State private var sort: Sort = .size
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: MainTab.uninstall.title,
                       subtitle: L("Uygulamaları verileriyle birlikte tamamen kaldır", "Remove apps completely, data included", "Полностью удаляйте приложения вместе с данными")) {
                Button {
                    Task { await store.load() }
                } label: {
                    Label(L("Yenile", "Refresh", "Обновить"), systemImage: "arrow.clockwise")
                }
                .disabled(store.isLoading)
            }
            if let m = store.message {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(m).font(.callout).lineLimit(2)
                    Spacer()
                    Button { store.message = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                }
                .padding(.horizontal, 24).padding(.vertical, 8)
                .background(Color.green.opacity(0.08))
            }
            HSplitView {
                appList
                    .frame(minWidth: 300, idealWidth: 340, maxWidth: 460)
                detail
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await store.loadIfNeeded() }
        .overlay {
            if let p = store.progressCard { CleaningOverlay(progress: p) }
        }
        .alert(confirmTitle, isPresented: $confirm) {
            Button(L("Çöp Kutusuna Taşı", "Move to Trash", "Переместить в Корзину")) { Task { await store.remove(toTrash: true) } }
            Button(L("Kalıcı Olarak Sil", "Delete Permanently", "Удалить навсегда"), role: .destructive) { Task { await store.remove(toTrash: false) } }
            Button(L("Vazgeç", "Cancel", "Отмена"), role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
    }

    // MARK: Sol liste

    private var sortedApps: [InstalledApp] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? store.apps : store.apps.filter { $0.name.lowercased().contains(q) || $0.bundleID.lowercased().contains(q) }
        switch sort {
        case .size: return list.sorted { $0.bundleSize > $1.bundleSize }
        case .name: return list
        case .lastUsed: return list.sorted { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField(L("Ara", "Search", "Поиск"), text: $search).textFieldStyle(.roundedBorder)
                Picker("", selection: $sort) {
                    ForEach(Sort.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 120)
            }
            .padding(10)
            List(selection: Binding(get: { store.selection }, set: { if let s = $0 { store.select(s) } })) {
                if store.isLoading && store.apps.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text(L("Uygulamalar okunuyor…", "Reading apps…", "Чтение приложений…")).foregroundStyle(.secondary) }
                }
                Section(L("Uygulamalar (\(store.apps.count))", "Apps (\(store.apps.count))", "Приложения (\(store.apps.count))")) {
                    ForEach(sortedApps) { app in
                        AppListRow(app: app).tag(UninstallStore.Selection.app(app.id))
                    }
                }
                if !store.orphans.isEmpty {
                    Section(L("Silinmiş uygulamaların kalıntıları", "Leftovers of removed apps", "Остатки удалённых приложений")) {
                        ForEach(store.orphans) { o in
                            HStack(spacing: 8) {
                                Image(systemName: "app.dashed").foregroundStyle(.secondary).frame(width: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(o.bundleID).lineLimit(1).truncationMode(.middle)
                                    Text(L("\(o.files.count) öğe · \(o.idleDays) gündür dokunulmadı", "\(o.files.count) items · untouched for \(o.idleDays) days", "Объектов: \(o.files.count) · не менялось дней: \(o.idleDays)"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Fmt.bytes(o.size)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            .tag(UninstallStore.Selection.orphan(o.id))
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    // MARK: Sağ ayrıntı

    @ViewBuilder private var detail: some View {
        if store.selection == nil {
            VStack(spacing: 10) {
                Image(systemName: "xmark.app").font(.system(size: 40)).foregroundStyle(.secondary)
                Text(L("Soldan bir uygulama seç", "Pick an app on the left", "Выберите приложение слева")).font(.title3)
                Text(L("Uygulamanın kendisi, ayarları, önbellekleri, korumalı alanları, çerezleri, günlükleri ve arka planda başlayan parçaları birlikte bulunur. Hiçbir şey sen onaylamadan silinmez.",
                       "The app itself, its preferences, caches, containers, cookies, logs and background launch items are found together. Nothing is deleted until you confirm.",
                       "Будут найдены само приложение, его настройки, кэши, контейнеры, cookie, журналы и фоновые элементы запуска. Ничего не удаляется без подтверждения."))
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                detailHeader
                if let p = store.fullProgress { fullProgressBar(p) }
                Divider()
                if store.loadingFiles {
                    ProgressView(L("Veriler aranıyor…", "Looking for its data…", "Поиск данных…")).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    fileList
                }
            }
        }
    }

    private var detailHeader: some View {
        HStack(spacing: 12) {
            if let app = store.selectedApp {
                AppIconView(bundlePath: app.url.path, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(app.name).font(.title3.weight(.semibold))
                        if !app.version.isEmpty { Text(app.version).font(.callout).foregroundStyle(.secondary) }
                        if NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty == false {
                            Badge(text: L("Açık · önce kapatılır", "Running · will be quit first", "Запущено · сначала закроется"), color: .orange)
                        }
                        if app.isAppStore { Badge(text: "App Store", color: .blue) }
                    }
                    Text(app.bundleID).font(.caption.monospaced()).foregroundStyle(.secondary)
                    if let used = app.lastUsed {
                        Text(L("Son kullanım: \(Fmt.relative(used))", "Last used \(Fmt.relative(used))", "Последнее использование: \(Fmt.relative(used))"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else if let o = store.selectedOrphan {
                Image(systemName: "app.dashed").font(.system(size: 34)).foregroundStyle(.secondary).frame(width: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(o.bundleID).font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(L("Uygulaması artık kurulu değil", "Its app is no longer installed", "Приложение больше не установлено"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let app = store.selectedApp {
                    Button {
                        Task { await store.fullUninstall() }
                    } label: {
                        Label(L("Tam kaldır", "Full uninstall", "Полное удаление"), systemImage: "sparkles")
                    }
                    .disabled(!store.modelReady || store.isFullBusy || store.loadingFiles || store.fullDone.contains(app.id))
                    .help(store.modelReady
                          ? L("Gizli önbellekleri, yedek kopyaları, eski sürümleri ve kurulum dosyalarını da arar; bulunanları model inceler. Hiçbir şey sen onaylamadan silinmez.",
                              "Also looks for hidden caches, backup copies, old versions and installers; the model reviews what it finds. Nothing is deleted until you confirm.",
                              "Также ищет скрытые кэши, резервные копии, старые версии и установщики; найденное проверяет модель. Ничего не удаляется без подтверждения.")
                          : L("Yapay zekâ modeli kullanılamıyor", "The AI model isn't available", "Модель ИИ недоступна"))
                }
                Button {
                    confirm = true
                } label: {
                    Label(L("Kaldır (\(Fmt.bytes(store.checkedSize)))", "Remove (\(Fmt.bytes(store.checkedSize)))", "Удалить (\(Fmt.bytes(store.checkedSize)))"), systemImage: "trash")
                }
                .buttonStyle(.glassProminent)
                .disabled(store.checkedFiles.isEmpty || store.loadingFiles || store.isFullBusy)
                HStack(spacing: 8) {
                    Button(store.allChecked ? L("Seçimi kaldır", "Deselect all", "Снять выбор") : L("Tümünü seç", "Select all", "Выбрать все")) {
                        store.toggleAll()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .disabled(store.files.isEmpty || store.loadingFiles || store.isFullBusy)
                    Text(L("\(store.checkedFiles.count) / \(store.files.count) öğe seçili", "\(store.checkedFiles.count) of \(store.files.count) items selected", "Выбрано \(store.checkedFiles.count) из \(store.files.count)"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
    }

    private func fullProgressBar(_ p: UninstallStore.FullProgress) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if p.total == 0 {
                ProgressView().progressViewStyle(.linear)
                Text(L("Tam kaldırma: gizli yerler aranıyor…", "Full uninstall: searching hidden places…", "Полное удаление: поиск в скрытых местах…"))
            } else {
                ProgressView(value: Double(p.done), total: Double(p.total)).progressViewStyle(.linear)
                Text(L("Model bulunanları inceliyor: \(p.done) / \(p.total)", "The model is reviewing the finds: \(p.done) of \(p.total)", "Модель проверяет найденное: \(p.done) из \(p.total)"))
            }
        }
        .font(.caption).foregroundStyle(.secondary)
        .padding(.horizontal, 16).padding(.bottom, 10)
    }

    private var fileList: some View {
        ScrollViewReader { proxy in
            fileListBody
                // Ek bulgular listenin başına eklenince liste kaymış kalmasın: en üste dön.
                .onChange(of: store.files.filter(\.deep).count) { _, _ in
                    proxy.scrollTo("top", anchor: .top)
                }
        }
    }

    private var fileListBody: some View {
        List {
            Color.clear.frame(height: 0).listRowInsets(EdgeInsets()).listRowSeparator(.hidden).id("top")
            let deep = store.files.filter(\.deep)
            if !deep.isEmpty {
                Section {
                    ForEach(deep) { f in FileRow(file: f) }
                } header: {
                    HStack {
                        Label(L("Tam kaldırmanın ek buldukları", "Extra finds of the full uninstall", "Дополнительно найдено при полном удалении"), systemImage: "sparkles")
                        Spacer()
                        Text(Fmt.bytes(deep.reduce(0) { $0 + $1.size })).monospacedDigit()
                    }
                }
            }
            ForEach(AppFile.Kind.allCases, id: \.self) { kind in
                let group = store.files.filter { $0.kind == kind && !$0.deep }
                if !group.isEmpty {
                    Section {
                        ForEach(group) { f in FileRow(file: f) }
                    } header: {
                        HStack {
                            Label(kind.title, systemImage: kind.symbol)
                            Spacer()
                            Text(Fmt.bytes(group.reduce(0) { $0 + $1.size })).monospacedDigit()
                        }
                    }
                }
            }
            if store.files.contains(where: \.needsAdmin) {
                Label(L("Kilit simgeli öğeler sistem genelinde; kaldırırken bir kez yönetici parolası istenir ve kalıcı silinir.",
                        "Items with a lock are system-wide; removing them asks once for an administrator password and deletes them permanently.",
                        "Элементы с замком — системные; при удалении один раз запрашивается пароль администратора, и они удаляются навсегда."),
                      systemImage: "lock.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !deep.isEmpty {
                Label(L("Ek bulgulardan yalnızca uygulamanın kimliğini taşıyan ve modelin silinebilir dediği önbellekler seçili gelir. Kurulum dosyaları, ad eşleşmeleri ve kişisel olabilecek her şeyi sen seçersin.",
                        "Of the extra finds, only items named with the app's ID that the model calls deletable are preselected. Installers, name matches and anything that may be personal are up to you.",
                        "Из дополнительных находок заранее выбраны только объекты с идентификатором приложения, которые модель считает удаляемыми. Установщики, совпадения по имени и всё, что может быть личным, выбираете вы."),
                      systemImage: "sparkles")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if store.files.contains(where: { $0.match == .name }) {
                Label(L("\"Ad eşleşmesi\" olanlar uygulamanın adını taşıyan klasörlerdir; başka bir şeye ait olabilir, bu yüzden seçili gelmez.",
                        "\"Name match\" items are folders named after the app; they might belong to something else, so they aren't preselected.",
                        "«Совпадение по имени» — папки с именем приложения; они могут принадлежать чему-то другому, поэтому не выбраны заранее."),
                      systemImage: "questionmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
    }

    private var confirmTitle: String {
        if let app = store.selectedApp { return L("\(app.name) kaldırılsın mı?", "Remove \(app.name)?", "Удалить \(app.name)?") }
        return L("Kalıntılar silinsin mi?", "Delete the leftovers?", "Удалить остатки?")
    }

    private var confirmMessage: String {
        var msg = L("\(store.checkedFiles.count) öğe, toplam \(Fmt.bytes(store.checkedSize)).", "\(store.checkedFiles.count) items, \(Fmt.bytes(store.checkedSize)) in total.", "Объектов: \(store.checkedFiles.count), всего \(Fmt.bytes(store.checkedSize)).")
        if store.selectedApp.map({ !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty }) == true {
            msg += L(" Uygulama açık; önce kapatılacak, kaydedilmemiş belge varsa sorar.", " The app is running; it will be quit first and will ask about unsaved documents.", " Приложение запущено; сначала оно будет закрыто и спросит о несохранённых документах.")
        }
        msg += L(" Çöp Kutusu'na taşırsan geri alabilirsin.", " If you move them to the Trash you can put them back.", " Если переместить в Корзину, их можно вернуть.")
        return msg
    }
}

private struct AppListRow: View {
    let app: InstalledApp
    var body: some View {
        HStack(spacing: 8) {
            AppIconView(bundlePath: app.url.path, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).lineLimit(1)
                Text(app.lastUsed.map { L("Son kullanım \(Fmt.relative($0))", "Used \(Fmt.relative($0))", "Использовалось \(Fmt.relative($0))") }
                     ?? L("Kullanım bilgisi yok", "No usage data", "Нет данных об использовании"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(app.bundleSize > 0 ? Fmt.bytes(app.bundleSize) : "…").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

private struct FileRow: View {
    @EnvironmentObject private var store: UninstallStore
    let file: AppFile

    @ViewBuilder private func aiBadge(_ v: BrainVerdict) -> some View {
        let selected = store.checked.contains(file.id)
        if v.safeToDelete && !selected {
            Badge(text: L("YZ: Sil?", "AI: Delete?", "ИИ: Удалить?"), color: .yellow, symbol: "exclamationmark.triangle.fill")
                .help(L("Model silinebilir diyor ama bunun gerçekten bu uygulamaya ait olduğu kesin değil ya da kişisel bir dosya olabilir; seçmeden önce kendin kontrol et",
                        "The model says it can go, but it's not certain this belongs to the app, or it may be your own file; check it yourself before selecting it",
                        "Модель считает, что можно удалить, но не точно, что это принадлежит приложению, или это ваш файл; проверьте сами, прежде чем выбрать"))
        } else if v.kind == "app_data" && v.source == .model {
            Badge(text: L("YZ: Uygulama verisi", "AI: App data", "ИИ: Данные приложения"), color: .teal, symbol: "sparkles")
                .help(L("Modelin kararı (\(v.millis) ms)", "The model's verdict (\(v.millis) ms)", "Решение модели (\(v.millis) мс)"))
        } else {
            Badge(text: v.safeToDelete ? L("YZ: Sil", "AI: Delete", "ИИ: Удалить") : L("YZ: Koru", "AI: Keep", "ИИ: Оставить"),
                  color: v.safeToDelete ? .purple : .teal,
                  symbol: v.source == .gate ? "lock.fill" : "sparkles")
                .help(v.source == .gate
                      ? L("Güvenlik kuralı: kişisel ve sistem dosyaları asla silinebilir sayılmaz", "Safety rule: personal and system files are never treated as deletable", "Правило безопасности: личные и системные файлы никогда не считаются удаляемыми")
                      : L("Modelin kararı (\(v.millis) ms)", "The model's verdict (\(v.millis) ms)", "Решение модели (\(v.millis) мс)"))
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Checkbox(state: store.checked.contains(file.id) ? .on : .off) { store.toggle(file) }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text((file.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if file.needsAdmin { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.orange) }
                    if let v = store.verdicts[file.id] {
                        aiBadge(v)
                        AIFeedbackButton(verdict: v, uncertain: store.isUncertain(file), result: store.feedbackResults[file.id],
                                         busy: store.feedbackBusy.contains(file.id)) { claim, note in
                            Task { await store.sendFeedback(file, claim: claim, note: note) }
                        }
                    }
                    if file.match == .name { Badge(text: L("Ad eşleşmesi", "Name match", "Совпадение по имени"), color: .orange) }
                    if file.match == .team { Badge(text: L("Aynı geliştirici", "Same developer", "Тот же разработчик"), color: .secondary) }
                }
                Text((file.displayPath as NSString).deletingLastPathComponent).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                if let note = file.note {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
                if let v = store.verdicts[file.id] {
                    Label(v.reason, systemImage: "sparkles").font(.caption).foregroundStyle(.purple.readable).lineLimit(2)
                }
            }
            Spacer()
            Text(Fmt.bytes(file.size)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)]) } label: { Image(systemName: "folder") }
                .buttonStyle(.borderless)
                .help(L("Finder'da göster", "Show in Finder", "Показать в Finder"))
        }
        .contentShape(Rectangle())
        .onTapGesture { store.toggle(file) }
    }
}
