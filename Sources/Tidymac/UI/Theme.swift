import SwiftUI
import AppKit

// MARK: - Renkler

extension CleanupCategory {
    var color: Color {
        switch self {
        case .appCaches: .blue
        case .devCaches: .purple
        case .buildArtifacts: .orange
        case .xcode: .cyan
        case .logs: .gray
        case .downloads: .green
        case .largeFiles: .pink
        case .trash: .brown
        }
    }
}

extension MainTab {
    var color: Color {
        switch self {
        case .overview: .indigo
        case .cleanup: .green
        case .uninstall: .pink
        case .storage: .orange
        case .memory: .blue
        case .automation: .purple
        case .smart: .smartAccent
        case .settings: .gray
        }
    }
}

// MARK: - Tema

/// Açık / koyu / sistem görünümü. Menü çubuğu paneli dahil tüm pencerelere uygulanır.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: L("Sistem", "System", "Система")
        case .light: L("Açık", "Light", "Светлая")
        case .dark: L("Koyu", "Dark", "Тёмная")
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    static var current: AppAppearance {
        AppAppearance(rawValue: UserDefaults.standard.string(forKey: Prefs.appearance) ?? "") ?? .system
    }

    @MainActor static func apply(_ value: AppAppearance = current) {
        switch value {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Kart

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Canlı bulanıklık (Material) yok: kaydırırken her kart, her karede arkasını yeniden
            // bulanıklaştırıyordu ve kaydırma 30 fps'e düşüyordu. Zemin zaten yumuşak bir degrade olduğundan
            // aynı buzlu görünümü sabit bir "buğu" dolgusu veriyor; GPU'ya maliyeti tek bir düz katman.
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Surface.frost)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Surface.card))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Surface.edge, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardStyle(padding: padding)) }

    /// Tıklanabilir alanlar için: üzerine gelince hafif vurgu ve el imleci.
    func hoverHighlight(cornerRadius: CGFloat = 8) -> some View { modifier(HoverHighlight(cornerRadius: cornerRadius)) }
}

struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat
    @State private var hovering = false
    @Environment(\.isScrolling) private var isScrolling

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.accentColor.opacity(hovering ? 0.09 : 0))
            )
            .contentShape(Rectangle())
            .onHover { inside in
                // Kaydırırken imlecin altından geçen her satır vurgulanıp imleç değiştirilmesin.
                if isScrolling { if hovering { hovering = false }; return }
                hovering = inside
                if inside { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
            }
            .onChange(of: isScrolling) { _, scrolling in if scrolling && hovering { hovering = false } }
    }
}

private struct IsScrollingKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Sayfa kaydırılıyor mu: üzerine gelme efektleri bu sırada durur.
    var isScrolling: Bool {
        get { self[IsScrollingKey.self] }
        set { self[IsScrollingKey.self] = newValue }
    }
}

/// Kaydırma başlayınca/bitince içerideki görünümlere haber verir (yalnızca iki kez, kare başına değil).
struct ScrollAware: ViewModifier {
    @State private var scrolling = false
    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { _, phase in
                let now = phase != .idle
                if now != scrolling { scrolling = now }
            }
            .environment(\.isScrolling, scrolling)
    }
}

extension View {
    func scrollAware() -> some View { modifier(ScrollAware()) }
}

/// Ortak yüzey renkleri: cam görünüm. Pencere zemini renkli "aurora" görseli,
/// kenar çubuğu ve kartlar bunun üstünde yarı saydam cam paneller.
enum Surface {
    private static func dynamic(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
    /// Kart zemini: yarı saydam cam.
    static let card = dynamic(dark: NSColor(white: 1, alpha: 0.06), light: NSColor(white: 1, alpha: 0.3))
    /// Buzlu camın sabit karşılığı: arkadaki renkleri bastıran yarı saydam buğu (bulanıklık hesaplanmaz).
    static let frost = dynamic(dark: NSColor(red: 0.13, green: 0.11, blue: 0.20, alpha: 0.55),
                               light: NSColor(white: 0.98, alpha: 0.50))
    /// Ortada açılan kartlar (temizleniyor): neredeyse opak, altındaki ekran canlı bulanıklaştırılmaz.
    static let overlayCard = dynamic(dark: NSColor(red: 0.12, green: 0.11, blue: 0.17, alpha: 0.97),
                                     light: NSColor(white: 0.98, alpha: 0.97))
    /// Camın ince parlak kenarı. Düz renk (gradyan kenar işlemcide çiziliyordu).
    static let edge = dynamic(dark: NSColor(white: 1, alpha: 0.20), light: NSColor(white: 1, alpha: 0.85))
    /// Kenar çubuğu camı: kartlardan bir ton daha saydam.
    static let rail = dynamic(dark: NSColor(white: 1, alpha: 0.06), light: NSColor(white: 1, alpha: 0.32))
    /// Kenar çubuğunda seçili satır.
    static let selected = dynamic(dark: NSColor(white: 1, alpha: 0.20), light: NSColor(white: 1, alpha: 0.75))
    /// İç gruplar (liste satırları, önizleme kutuları) için hafif dolgu.
    static let inset = Color.primary.opacity(0.045)
    /// Öne çıkan eylemlerin mor → pembe degradesi.
    static let accentGradient = LinearGradient(
        colors: [Color(red: 0.49, green: 0.42, blue: 1.0), Color(red: 1.0, green: 0.44, blue: 0.66)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension Color {
    /// Renkli yazılar için: koyu temada rengi beyaza doğru açar (mor/mavi cam zeminde okunsun), açıkta aynen bırakır.
    /// Aynı renk için her çizimde yeni bir dinamik NSColor üretilmesin (liste satırlarında yüzlerce kez çağrılıyor).
    nonisolated(unsafe) private static var readableCache: [Color: Color] = [:]

    var readable: Color {
        if let hit = Self.readableCache[self] { return hit }
        let made = makeReadable
        Self.readableCache[self] = made
        return made
    }

    private var makeReadable: Color {
        let base = NSColor(self)
        return Color(nsColor: NSColor(name: nil) { a in
            guard a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua else { return base }
            var resolved = base
            a.performAsCurrentDrawingAppearance { resolved = base.usingColorSpace(.sRGB) ?? base }
            return resolved.blended(withFraction: 0.38, of: .white) ?? resolved
        })
    }

    /// Akıllı Temizlik rengi: koyu temada mor zemin üstünde okunsun diye açık lavanta, açıkta indigo.
    static let smartAccent = Color(nsColor: NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.74, green: 0.70, blue: 1.0, alpha: 1) : .systemIndigo
    })
}

/// Pencere zemini: koyu (ya da açık) zemin üstünde yumuşak mor, pembe ve turkuaz ışık lekeleri.
/// Açılışta bir kez bitmap olarak çizilir; sonra yalnızca ölçeklenir (GPU), her karede hesaplanmaz.
enum Aurora {
    static let dark = render(dark: true)
    static let light = render(dark: false)

    private static func render(dark: Bool) -> NSImage {
        let w = 1200, h = 800
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(dark ? CGColor(red: 0.09, green: 0.07, blue: 0.16, alpha: 1) : CGColor(red: 0.95, green: 0.94, blue: 0.98, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // (x, y, yarıçap, r, g, b) — y aşağıdan yukarı
        let blobs: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (180, 700, 520, 0.43, 0.36, 0.99),   // mor, sol üst
            (1080, 560, 460, 1.00, 0.44, 0.66),  // pembe, sağ
            (560, 60, 520, 0.13, 0.76, 0.71),    // turkuaz, alt
            (900, 120, 300, 0.36, 0.55, 1.00),   // mavi, sağ alt
        ]
        let alpha: CGFloat = dark ? 0.75 : 0.42
        for (x, y, r, cr, cg, cb) in blobs {
            let g = CGGradient(colorsSpace: space, colors: [
                CGColor(red: cr, green: cg, blue: cb, alpha: alpha),
                CGColor(red: cr, green: cg, blue: cb, alpha: alpha * 0.35),
                CGColor(red: cr, green: cg, blue: cb, alpha: 0),
            ] as CFArray, locations: [0, 0.5, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0,
                                   endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
        }
        return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: w, height: h))
    }
}

struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Image(nsImage: scheme == .dark ? Aurora.dark : Aurora.light)
            .resizable()
            .interpolation(.medium)
            .scaledToFill()
            .allowsHitTesting(false)
    }
}

/// Yumuşak renkli zemin üzerinde SF Symbol (Apple'ın "tinted" ikon stili).
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(color.readable)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(color.opacity(0.15))
            )
    }
}

// MARK: - Butonlar

/// Apple tonlarında, üzerine gelince yumuşakça belirginleşen buton.
/// Varsayılan: nötr gri zemin. prominent: rengi `.tint(...)`ten gelen dolu buton. role: .destructive kırmızı.
struct GlassButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        GlassButtonBody(configuration: configuration, prominent: prominent)
    }
}

private struct GlassButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @State private var hovering = false

    private var compact: Bool { controlSize == .small || controlSize == .mini }
    private var destructive: Bool { configuration.role == .destructive }

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(compact ? .callout : .body)
            .fontWeight(.medium)
            .lineLimit(1)
            .padding(.horizontal, compact ? 9 : 13)
            .padding(.vertical, compact ? 3 : 6)
            .foregroundStyle(foreground)
            .background(Capsule(style: .continuous).fill(fill(pressed: pressed)))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(prominent ? 0.22 : 0.07), lineWidth: 0.75)
            )
            .contentShape(Capsule())
            .scaleEffect(pressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.18), value: hovering)
            .animation(.easeOut(duration: 0.1), value: pressed)
            .onHover { hovering = $0 && isEnabled }
    }

    private var foreground: AnyShapeStyle {
        if prominent { return AnyShapeStyle(Color.white) }
        if destructive { return AnyShapeStyle(Color.red) }
        return AnyShapeStyle(Color.primary)
    }

    private func fill(pressed: Bool) -> AnyShapeStyle {
        let boost = pressed ? 0.1 : hovering ? 0.05 : 0
        if prominent {
            return AnyShapeStyle(Surface.accentGradient.opacity(pressed ? 0.8 : hovering ? 1 : 0.92))
        }
        if destructive { return AnyShapeStyle(Color.red.opacity(0.12 + boost * 1.5)) }
        return AnyShapeStyle(Color.primary.opacity(0.07 + boost))
    }
}

extension ButtonStyle where Self == GlassButtonStyle {
    static var glass: GlassButtonStyle { GlassButtonStyle() }
    static var glassProminent: GlassButtonStyle { GlassButtonStyle(prominent: true) }
}

struct CardHeader: View {
    let title: String
    let symbol: String
    let color: Color
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: color, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(actionTitle)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                    }
                }
                .buttonStyle(.borderless)
                .font(.callout)
            }
        }
    }
}

// MARK: - Yığılmış çubuk

struct BarSegment: Identifiable {
    let id: String
    let title: String
    let value: Double
    let color: Color
}

/// Toplama göre oranlı, tıklanabilir yatay çubuk.
struct StackedBar: View {
    let segments: [BarSegment]
    let total: Double
    var height: CGFloat = 16
    var onTap: ((String) -> Void)? = nil
    @State private var hovered: String?

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 1.5) {
                ForEach(segments.filter { $0.value > 0 }) { s in
                    let w = max(2, g.size.width * CGFloat(s.value / max(total, 1)))
                    Rectangle()
                        .fill(s.color)
                        .opacity(hovered == nil || hovered == s.id ? 1 : 0.45)
                        .frame(width: w)
                        .onHover { hovered = $0 ? s.id : nil }
                        .onTapGesture { onTap?(s.id) }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
        .background(Color.primary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: height / 2.5, style: .continuous))
    }
}

/// Renk noktası + başlık + yüzde + boyut; tıklanınca ilgili ekrana gider.
struct LegendRow: View {
    let color: Color
    let title: String
    var subtitle: String? = nil
    let fraction: Double
    let value: String
    var symbol: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        let row = HStack(spacing: 10) {
            if let symbol {
                IconTile(symbol: symbol, color: color, size: 22)
            } else {
                Circle().fill(color).frame(width: 9, height: 9)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            Text(Fmt.percent(fraction))
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(color.readable)
                .frame(minWidth: 40, alignment: .trailing)
            Text(value)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 72, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.tertiary)
                .opacity(action == nil ? 0 : 1)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)

        if let action {
            row.hoverHighlight().onTapGesture(perform: action)
        } else {
            row
        }
    }
}

/// Büyük halka gösterge kartı (Genel Bakış'taki RAM/Swap/Disk).
struct GaugeCard: View {
    let title: String
    let symbol: String
    let fraction: Double
    let color: Color
    let headline: String
    let detail: String
    let footnote: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RingGauge(fraction: fraction, color: color, lineWidth: 9)
                VStack(spacing: 0) {
                    Text(Fmt.percent(fraction))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Image(systemName: symbol).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: 86, height: 86)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(headline).font(.callout.monospacedDigit())
                Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Spacer(minLength: 2)
                HStack(spacing: 3) {
                    Text(footnote)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(color.readable)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 96)
        .card()
        .hoverHighlight(cornerRadius: 14)
        .onTapGesture(perform: action)
    }
}

/// Kip seçici hap. Button yerine dokunma hareketi: macOS'ta Button etiketi bazen ilk çizimde takılı kalıyor
/// (değer güncellenmiyordu), düz görünüm her güncellemede yeniden çiziliyor.
struct PillButton: View {
    let title: String
    let value: String
    let color: Color
    var active = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.caption.weight(.medium))
            Text(value).font(.callout.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .foregroundStyle(color.readable)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(active ? 0.2 : hovering ? 0.12 : 0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color.readable.opacity(active ? 0.55 : 0.25), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(perform: action)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityAddTraits(.isButton)
    }
}
