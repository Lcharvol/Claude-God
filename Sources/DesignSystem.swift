// DesignSystem.swift
// Shared tokens and building blocks for every popover screen.

import SwiftUI
import AppKit

// MARK: - Design tokens

/// Multiplier applied to every font size in the popover (see `TextScale`).
struct TextScaleKey: EnvironmentKey {
    static let defaultValue: Double = 1.0
}

extension EnvironmentValues {
    var textScale: Double {
        get { self[TextScaleKey.self] }
        set { self[TextScaleKey.self] = newValue }
    }
}

struct ScaledFont: ViewModifier {
    @Environment(\.textScale) private var scale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: design))
    }
}

extension View {
    /// `.font(.system(size:weight:design:))` scaled by the user's text-size preference.
    /// Every popover font goes through this so one setting resizes the whole UI.
    func shFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}

/// A colour with one value per appearance, resolved when it is drawn.
private func adaptiveColor(dark: NSColor, light: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
    })
}

private extension NSColor {
    /// Opaque sRGB colour from a 0xRRGGBB literal.
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

/// The landing page's visual language: black canvas, warm ink, hairlines,
/// and one decorative signal colour. Dark values are the page's own; light
/// values are their counterpart on a warm off-white canvas.
enum Theme {
    // MARK: Canvas

    /// Popover background.
    static let canvas = adaptiveColor(dark: NSColor(hex: 0x000000), light: NSColor(hex: 0xF6F3EE))
    /// One step above the canvas: tooltips, the selected segment.
    static let canvasRaised = adaptiveColor(dark: NSColor(hex: 0x0B0B0D), light: NSColor(hex: 0xFBF9F6))
    /// Two steps above the canvas: inset wells.
    static let canvasInset = adaptiveColor(dark: NSColor(hex: 0x131316), light: NSColor(hex: 0xECE8E1))

    // MARK: Ink

    private static let inkSecondaryOpacity = 0.72
    private static let inkTertiaryOpacity = 0.56
    private static let lineOpacity = 0.12
    private static let lineStrongOpacity = 0.22

    /// Primary text: warm off-white on black, warm near-black on off-white.
    static let ink = adaptiveColor(dark: NSColor(hex: 0xF2EEE7), light: NSColor(hex: 0x141210))
    /// Secondary text: descriptions, quiet controls.
    static let inkSecondary = ink.opacity(inkSecondaryOpacity)
    /// Tertiary text: meta labels, timestamps, inactive icons.
    static let inkTertiary = ink.opacity(inkTertiaryOpacity)
    /// Hairline for borders and row separators.
    static let line = ink.opacity(lineOpacity)
    /// Stronger hairline: hovered borders, outlined pills.
    static let lineStrong = ink.opacity(lineStrongOpacity)

    // MARK: Signal

    /// The one decorative colour. Detail only (section rules, the active rail
    /// marker) — never a status: alerts use `warning` and `critical`.
    static let signal = adaptiveColor(dark: NSColor(hex: 0xFF3A26), light: NSColor(hex: 0xE5321F))
    static let signalGlow = signal.opacity(0.55)

    // MARK: Data

    static let ringSession = adaptiveColor(dark: NSColor(hex: 0xFB923C), light: NSColor(hex: 0xE8730F))
    static let ringWeekly = adaptiveColor(dark: NSColor(hex: 0x34D399), light: NSColor(hex: 0x0F9F6E))
    static let ringModel = adaptiveColor(dark: NSColor(hex: 0xA78BFA), light: NSColor(hex: 0x7C5CF2))

    static let providerClaude = adaptiveColor(dark: NSColor(hex: 0xFF8A5C), light: NSColor(hex: 0xE0623A))
    static let providerChatGPT = adaptiveColor(dark: NSColor(hex: 0x3FE0C0), light: NSColor(hex: 0x0FA88E))
    static let providerGemini = adaptiveColor(dark: NSColor(hex: 0x6F9BFF), light: NSColor(hex: 0x3F6FE8))

    private static let modelSonnet = adaptiveColor(dark: NSColor(hex: 0x60A5FA), light: NSColor(hex: 0x2F7BE6))
    private static let modelHaiku = adaptiveColor(dark: NSColor(hex: 0x2DD4BF), light: NSColor(hex: 0x0E9F8E))

    // MARK: Status

    /// Positive state: live session, connected, cheaper.
    static let positive = ringWeekly
    /// Needs attention soon.
    static let warning = ringSession
    /// Needs attention now.
    static let critical = adaptiveColor(dark: NSColor(hex: 0xFF5A4F), light: NSColor(hex: 0xD92D20))

    // MARK: Legacy names (kept so call sites read the same)

    static let radius: CGFloat = 8
    static let border = line
    static let borderHover = lineStrong
    /// Track of rings and bars, empty cells.
    static let muted = ink.opacity(0.08)
    static let mutedHover = ink.opacity(0.12)
    /// Data accent: the model violet of the landing page's rings.
    static let accent = ringModel
    static let accentMuted = ringModel.opacity(0.14)

    /// Faint fill for wells that hold a chart or a field.
    static let groupFill = ink.opacity(0.05)
    /// The rail shares the canvas; a hairline separates it from the content.
    static let railFill = Color.clear
    static let groupRadius: CGFloat = 10

    static let sidebarWidth: CGFloat = 48

    // MARK: Type

    /// Tracking of display numbers and titles, as a fraction of the font size.
    static let displayTracking: CGFloat = -0.03
    /// Tracking of uppercase mono labels, as a fraction of the font size.
    static let metaTracking: CGFloat = 0.06

    /// One stable color per model family, used by every chart and legend.
    static func modelColor(_ model: String) -> Color {
        let name = model.lowercased()
        if name.contains("opus") { return accent }
        if name.contains("sonnet") { return modelSonnet }
        if name.contains("haiku") { return modelHaiku }
        // ChatGPT and Gemini models: a stable pick from a palette that skips the
        // Claude colors above and the green/orange/red status colors.
        let palette: [Color] = [.pink, .cyan, .indigo, .mint, .brown, .yellow]
        let hash = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff }
        return palette[hash % palette.count]
    }
    static let contentPadding: CGFloat = 14
}

// MARK: - Type styles

/// Big numbers and titles: light weight, tight tracking.
struct DisplayFont: ViewModifier {
    @Environment(\.textScale) private var scale
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content
            .font(.system(size: size * scale, weight: weight))
            .kerning(size * scale * Theme.displayTracking)
    }
}

/// Small meta labels: monospaced, uppercase, slightly spaced, tertiary ink.
struct MetaFont: ViewModifier {
    @Environment(\.textScale) private var scale
    let size: CGFloat

    func body(content: Content) -> some View {
        content
            .font(.system(size: size * scale, weight: .regular, design: .monospaced))
            .kerning(size * scale * Theme.metaTracking)
            .textCase(.uppercase)
            .foregroundColor(Theme.inkTertiary)
    }
}

extension View {
    /// Display type for hero numbers and screen titles; follows the text-size preference.
    func shDisplay(_ size: CGFloat, weight: Font.Weight = .light) -> some View {
        modifier(DisplayFont(size: size, weight: weight))
    }

    /// Mono uppercase label for section names and captions; follows the text-size preference.
    func shMeta(_ size: CGFloat = 10) -> some View {
        modifier(MetaFont(size: size))
    }

    /// Soft halo behind the signal colour and live data marks.
    func shGlow(_ color: Color, radius: CGFloat = 4) -> some View {
        shadow(color: color, radius: radius)
    }
}

/// Short glowing rule in the signal colour, the mark that opens a section label.
struct SignalRule: View {
    var length: CGFloat = 12

    var body: some View {
        Rectangle()
            .fill(Theme.signal)
            .frame(width: length, height: 1)
            .shGlow(Theme.signalGlow, radius: 3)
            .accessibilityHidden(true)
    }
}

// MARK: - Status colors

extension UsageLevel {
    /// Restrained palette for the popover: the data violet while things are fine,
    /// and only switch to warm colors when the user actually needs to pay attention.
    /// (`color` stays green/orange/red for the menu bar ring, where it is the only signal.)
    var tint: Color {
        switch self {
        case .good: return Theme.accent
        case .warning: return Theme.warning
        case .critical: return Theme.critical
        }
    }
}

// MARK: - Formatting

/// Pure formatting helpers shared by every screen.
enum Format {
    static func utilization(_ value: Double) -> String {
        if value >= 99.5 { return "100%" }
        if value >= 95 { return String(format: "%.1f%%", value) }
        return "\(Int(value))%"
    }

    static func cost(_ cost: Double) -> String {
        if cost >= 0.01 { return String(format: "$%.2f", cost) }
        return String(format: "$%.3f", cost)
    }

    /// Compact cost for tight layouts: fewer decimals as the amount grows.
    static func costCompact(_ cost: Double) -> String {
        if cost >= 1000 { return String(format: "$%.0f", cost) }
        if cost >= 100 { return String(format: "$%.1f", cost) }
        if cost >= 0.01 { return String(format: "$%.2f", cost) }
        return String(format: "$%.3f", cost)
    }

    static func tokens(_ count: Int) -> String {
        if count >= 1_000_000 { return String(format: "%.1fM", Double(count) / 1_000_000) }
        if count >= 1_000 { return String(format: "%.1fK", Double(count) / 1_000) }
        return "\(count)"
    }

    /// "in 2h 14m", "in 3d 4h", "now" — time left until `date`, relative to `now`.
    static func relativeReset(_ date: Date, now: Date = Date()) -> String {
        let remaining = date.timeIntervalSince(now)
        guard remaining > 0 else { return "now" }
        let totalMinutes = Int(remaining) / 60
        let minutes = totalMinutes % 60
        let totalHours = totalMinutes / 60
        let hours = totalHours % 24
        let days = totalHours / 24
        if days > 0 {
            return hours > 0 ? "in \(days)d \(hours)h" : "in \(days)d"
        }
        if hours > 0 { return "in \(hours)h \(minutes)m" }
        return "in \(minutes)m"
    }
}

// ============================================================
// MARK: - Shared components
// ============================================================

// MARK: Divider

struct SHDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }
}

// MARK: Hairline surface

extension View {
    /// The surface of every group, tile and well: a hairline outline, no fill.
    func shHairline(radius: CGFloat = Theme.groupRadius, color: Color = Theme.line) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(color, lineWidth: 1)
        )
    }
}

/// Outline of a pill. A rounded rectangle whose radius is clamped to half its
/// height: the same shape as `Capsule`, whose inset stroke draws stray end caps
/// when the view is rendered off screen.
struct PillOutline: View {
    var color: Color = Theme.lineStrong

    private static let radius: CGFloat = 999

    var body: some View {
        RoundedRectangle(cornerRadius: Self.radius, style: .circular)
            .strokeBorder(color, lineWidth: 1)
    }
}

// MARK: Card

struct SHCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(10)
            .shHairline()
    }
}

// MARK: Label

struct SHLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .shMeta()
    }
}

// MARK: Badge

struct SHBadge: View {
    let text: String
    var color: Color = Theme.ink

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
                .shGlow(color.opacity(0.6), radius: 3)
            Text(text)
                .shFont(10, design: .monospaced)
                .foregroundColor(Theme.inkSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(PillOutline())
    }
}

// MARK: Tab

struct SHTab: View {
    let label: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .shFont(11, weight: isActive ? .medium : .regular)
                .foregroundColor(isActive ? Theme.ink : Theme.inkTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(Capsule().fill(isActive ? Theme.mutedHover : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Icon Button

struct SHIconButton: View {
    let icon: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .shFont(11, weight: .regular)
                .foregroundColor(isHovered ? Theme.ink : Theme.inkSecondary)
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .strokeBorder(isHovered ? Theme.inkSecondary : Theme.lineStrong, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: Button

enum SHButtonStyle {
    case primary, outline, ghost, success
}

/// Pill button. Primary is filled ink, outline a hairline capsule, ghost bare text.
struct SHButton: View {
    let label: String
    var icon: String? = nil
    var style: SHButtonStyle = .primary
    var isLoading: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                }
                if let icon {
                    Image(systemName: icon)
                        .shFont(10, weight: .medium)
                }
                Text(label)
                    .shFont(11, weight: style == .primary ? .medium : .regular)
            }
            .foregroundColor(foreground)
            .padding(.horizontal, style == .ghost ? 8 : 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(background))
            .overlay(PillOutline(color: borderColor))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        switch style {
        case .primary: return Theme.canvas
        case .outline: return Theme.ink
        case .ghost: return isHovered ? Theme.ink : Theme.inkSecondary
        case .success: return Theme.positive
        }
    }

    private var background: Color {
        switch style {
        case .primary: return isHovered ? Theme.ink.opacity(0.88) : Theme.ink
        case .outline: return isHovered ? Theme.muted : Color.clear
        case .ghost: return isHovered ? Theme.muted : Color.clear
        case .success: return Theme.positive.opacity(0.08)
        }
    }

    private var borderColor: Color {
        switch style {
        case .primary: return .clear
        case .outline: return isHovered ? Theme.inkSecondary : Theme.lineStrong
        case .ghost: return .clear
        case .success: return Theme.positive.opacity(0.3)
        }
    }
}

// MARK: Stat Card

/// Legacy name kept for screens not yet migrated; renders as a `MetricTile`.
struct SHStatCard: View {
    let label: String
    let value: String
    var sub: String = ""

    var body: some View {
        MetricTile(label: label, value: value, footnote: sub.isEmpty ? nil : sub)
    }
}

// ============================================================
// MARK: - Building blocks (hero layout)
// ============================================================

// MARK: Usage ring

/// Circular progress used as the hero of the Usage screen.
struct UsageRing<Center: View>: View {
    let fraction: Double          // 0...1
    let tint: Color
    var diameter: CGFloat = 136
    var lineWidth: CGFloat = 7
    @ViewBuilder let center: Center

    private static var glowOpacity: Double { 0.45 }
    private static var glowRadius: CGFloat { 6 }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.muted, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shGlow(tint.opacity(Self.glowOpacity), radius: Self.glowRadius)
                .animation(.easeOut(duration: 0.6), value: fraction)
            center
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: Usage bar

/// Thin linear progress bar.
struct UsageBar: View {
    let fraction: Double          // 0...1
    let tint: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.muted)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, geo.size.width * CGFloat(min(max(fraction, 0), 1))))
                    .animation(.easeOut(duration: 0.6), value: fraction)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: Section header

/// "— LIMITS": a short signal rule, then the section name as a mono label.
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            SignalRule()
            Text(title)
                .shMeta()
            Spacer()
            if let trailing {
                Text(trailing)
                    .shFont(10, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Inset group

/// Grouped container: a hairline outline, rows split by hairlines.
/// Put `GroupDivider()` between rows.
struct InsetGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 12)
            .shHairline()
    }
}

struct GroupDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }
}

// MARK: Info row

/// A label/value row for `InsetGroup`: leading icon, title, trailing value.
struct InfoRow: View {
    let icon: String
    let title: String
    let value: String
    var iconTint: Color = Theme.inkTertiary
    var valueTint: Color = Theme.ink

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .shFont(11, weight: .regular)
                .foregroundColor(iconTint)
                .frame(width: 16)
            Text(title)
                .shFont(12)
            Spacer(minLength: 8)
            Text(value)
                .shFont(12, design: .monospaced)
                .foregroundColor(valueTint)
                .contentTransition(.numericText())
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Sidebar button

/// Icon-only navigation item for the left rail. The active item gets the
/// signal marker: a thin glowing line on the rail's leading edge.
struct SidebarButton: View {
    let icon: String
    let label: String
    var isActive: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    private static let side: CGFloat = 32
    private static let markerWidth: CGFloat = 2
    private static let markerHeight: CGFloat = 18

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .shFont(14, weight: isActive ? .regular : .light)
                .foregroundColor(isActive || isHovered ? Theme.ink : Theme.inkTertiary)
                .frame(width: Self.side, height: Self.side)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isHovered && !isActive ? Theme.muted : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .frame(width: Theme.sidebarWidth)
        .overlay(alignment: .leading) {
            if isActive {
                Rectangle()
                    .fill(Theme.signal)
                    .frame(width: Self.markerWidth, height: Self.markerHeight)
                    .shGlow(Theme.signalGlow, radius: 4)
                    .accessibilityHidden(true)
            }
        }
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

// MARK: Metric tile

/// Small number tile: mono caption above, light value below, optional footnote.
struct MetricTile: View {
    let label: String
    let value: String
    var footnote: String? = nil
    var valueTint: Color = Theme.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .shMeta(9)
                .lineLimit(1)
            Text(value)
                .shDisplay(19)
                .foregroundColor(valueTint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            if let footnote {
                Text(footnote)
                    .shFont(10, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        // Fill the row's height so tiles with and without a footnote line up;
        // wrap rows of tiles in `MetricTileRow`.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .shHairline()
        .accessibilityElement(children: .combine)
    }
}

/// Row of `MetricTile`s sized to the tallest one.
struct MetricTileRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 6) { content }
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Notice banner

/// Inline tinted notice for warnings and errors that sit above content.
struct NoticeBanner: View {
    let icon: String
    let text: String
    var tint: Color = Theme.warning

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .shFont(11, weight: .medium)
                .foregroundColor(tint)
                .padding(.top, 1)
            Text(text)
                .shFont(11)
                .foregroundColor(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                .fill(tint.opacity(0.06))
        )
        .shHairline(color: tint.opacity(0.3))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Message state

/// Centered icon + title + explanation, for empty and unavailable states.
struct MessageState: View {
    let icon: String
    let title: String
    let message: String
    /// Breathing room above and below; full-screen states keep the default.
    var verticalPadding: CGFloat = 40

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .shFont(26, weight: .ultraLight)
                .foregroundColor(Theme.inkTertiary)
            Text(title)
                .shDisplay(16, weight: .regular)
            Text(message)
                .shFont(11)
                .foregroundColor(Theme.inkTertiary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, verticalPadding)
    }
}

// MARK: Segmented tabs

/// Full-width segmented switcher for sub-sections inside a screen.
struct SegmentedTabs<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(label(option))
                        .shFont(11, weight: isSelected ? .medium : .regular)
                        .foregroundColor(isSelected ? Theme.ink : Theme.inkTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(isSelected ? Theme.mutedHover : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(PillOutline(color: Theme.line))
    }
}

// MARK: Search field

struct SearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .shFont(11)
                .foregroundColor(Theme.inkTertiary)
            TextField(placeholder, text: $text)
                .shFont(12)
                .textFieldStyle(.plain)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(PillOutline(color: Theme.line))
    }
}

// MARK: Filter chip

struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .shFont(11, weight: isSelected ? .medium : .regular)
                .foregroundColor(isSelected ? Theme.canvas : Theme.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? Theme.ink : Color.clear))
                .overlay(PillOutline(color: isSelected ? Color.clear : Theme.lineStrong))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Plugin icon tile

/// Rounded square holding a plugin's SF Symbol; accent-tinted when highlighted.
struct PluginIconTile: View {
    let icon: String
    var isHighlighted: Bool = false
    var size: CGFloat = 30

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(isHighlighted ? Theme.accent.opacity(0.45) : Theme.line, lineWidth: 1)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: icon)
                    .shFont(size * 0.43, weight: .regular)
                    .foregroundColor(isHighlighted ? Theme.accent : Theme.inkTertiary)
            )
            .accessibilityHidden(true)
    }
}

// MARK: Back button

/// "‹ Title" link for drill-down screens.
struct BackButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .shFont(10, weight: .medium)
                Text(title)
                    .shFont(12)
            }
            .foregroundColor(Theme.inkSecondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
    }
}

// MARK: Setting rows

/// Settings row: title and optional subtitle on the left, a control on the right.
struct SettingRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .shFont(12)
                if let subtitle {
                    Text(subtitle)
                        .shFont(10)
                        .foregroundColor(Theme.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 10)
    }
}

/// Settings row ending in a switch.
struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, subtitle: subtitle) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }
}

/// Settings row whose control is too wide to sit beside the title (segmented pickers).
struct StackedSettingRow<Control: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .shFont(12)
            control
            if let footnote {
                Text(footnote)
                    .shFont(10, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
    }
}
