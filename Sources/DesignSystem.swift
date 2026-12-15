// DesignSystem.swift
// Shared tokens and building blocks for every popover screen.

import SwiftUI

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

enum Theme {
    static let radius: CGFloat = 8
    static let border = Color.primary.opacity(0.08)
    static let borderHover = Color.primary.opacity(0.15)
    static let muted = Color.primary.opacity(0.04)
    static let mutedHover = Color.primary.opacity(0.08)
    static let accent = Color(red: 0.56, green: 0.39, blue: 0.98)  // indigo-ish
    static let accentMuted = Color(red: 0.56, green: 0.39, blue: 0.98).opacity(0.1)

    /// Fill for grouped containers (`InsetGroup`) — a step above the window material.
    static let groupFill = Color.primary.opacity(0.035)
    /// Fill for the navigation rail, slightly darker than the content column.
    static let railFill = Color.primary.opacity(0.03)
    static let groupRadius: CGFloat = 10

    static let sidebarWidth: CGFloat = 48

    /// One stable color per model family, used by every chart and legend.
    static func modelColor(_ model: String) -> Color {
        let name = model.lowercased()
        if name.contains("opus") { return accent }
        if name.contains("sonnet") { return .blue }
        if name.contains("haiku") { return .teal }
        // ChatGPT and Gemini models: a stable pick from a palette that skips the
        // Claude colors above and the green/orange/red status colors.
        let palette: [Color] = [.pink, .cyan, .indigo, .mint, .brown, .yellow]
        let hash = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff }
        return palette[hash % palette.count]
    }
    static let contentPadding: CGFloat = 14
}

// MARK: - Status colors

extension UsageLevel {
    /// Restrained palette for the popover: the brand accent while things are fine,
    /// and only switch to warm colors when the user actually needs to pay attention.
    /// (`color` stays green/orange/red for the menu bar ring, where it is the only signal.)
    var tint: Color {
        switch self {
        case .good: return Theme.accent
        case .warning: return .orange
        case .critical: return .red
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
// MARK: - shadcn-style components
// ============================================================

// MARK: Divider

struct SHDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.border)
            .frame(height: 1)
    }
}

// MARK: Card

struct SHCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                    .fill(Theme.groupFill)
            )
    }
}

// MARK: Label

struct SHLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .shFont(11, weight: .semibold)
            .foregroundColor(.secondary)
    }
}

// MARK: Badge

struct SHBadge: View {
    let text: String
    var color: Color = .primary

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(text)
                .shFont(11, weight: .medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .strokeBorder(Theme.border, lineWidth: 1)
        )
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
                .shFont(11, weight: isActive ? .semibold : .medium)
                .foregroundColor(isActive ? .primary : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isActive ? Color(nsColor: .controlBackgroundColor) : Color.clear)
                        .shadow(color: isActive ? Color.black.opacity(0.06) : .clear, radius: 1, y: 1)
                )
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
                .shFont(11, weight: .medium)
                .foregroundColor(.secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered ? Theme.mutedHover : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isHovered ? Theme.borderHover : Theme.border, lineWidth: 1)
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

struct SHButton: View {
    let label: String
    var icon: String? = nil
    var style: SHButtonStyle = .primary
    var isLoading: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                }
                if let icon {
                    Image(systemName: icon)
                        .shFont(11, weight: .semibold)
                }
                Text(label)
                    .shFont(11, weight: .medium)
            }
            .foregroundColor(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: style == .ghost ? 0 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        switch style {
        case .primary: return .white
        case .outline: return .primary
        case .ghost: return .secondary
        case .success: return .green
        }
    }

    private var background: Color {
        switch style {
        case .primary: return isHovered ? Theme.accent.opacity(0.9) : Theme.accent
        case .outline: return isHovered ? Theme.mutedHover : Color.clear
        case .ghost: return isHovered ? Theme.mutedHover : Color.clear
        case .success: return .green.opacity(0.08)
        }
    }

    private var borderColor: Color {
        switch style {
        case .primary: return Theme.accent
        case .outline: return isHovered ? Theme.borderHover : Theme.border
        case .ghost: return .clear
        case .success: return .green.opacity(0.2)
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
    var lineWidth: CGFloat = 12
    @ViewBuilder let center: Center

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.muted, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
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

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack {
            Text(title)
                .shFont(11, weight: .semibold)
                .foregroundColor(.secondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .shFont(11)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: Inset group

/// System Settings–style grouped container: one soft fill, rows split by hairlines.
/// Put `GroupDivider()` between rows.
struct InsetGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                    .fill(Theme.groupFill)
            )
    }
}

struct GroupDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.border)
            .frame(height: 1)
    }
}

// MARK: Info row

/// A label/value row for `InsetGroup`: leading icon, title, trailing value.
struct InfoRow: View {
    let icon: String
    let title: String
    let value: String
    var iconTint: Color = .secondary
    var valueTint: Color = .primary

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .shFont(11, weight: .medium)
                .foregroundColor(iconTint)
                .frame(width: 16)
            Text(title)
                .shFont(12)
            Spacer(minLength: 8)
            Text(value)
                .shFont(12, weight: .medium, design: .monospaced)
                .foregroundColor(valueTint)
                .contentTransition(.numericText())
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Sidebar button

/// Icon-only navigation item for the left rail.
struct SidebarButton: View {
    let icon: String
    let label: String
    var isActive: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .shFont(14, weight: isActive ? .semibold : .regular)
                .foregroundColor(isActive ? Theme.accent : (isHovered ? .primary : .secondary))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isActive ? Theme.accentMuted : (isHovered ? Theme.mutedHover : Color.clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

// MARK: Metric tile

/// Small borderless number tile: caption above, value below, optional footnote.
struct MetricTile: View {
    let label: String
    let value: String
    var footnote: String? = nil
    var valueTint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .shFont(10, weight: .medium)
                .foregroundColor(.secondary)
            Text(value)
                .shFont(15, weight: .semibold, design: .rounded)
                .foregroundColor(valueTint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            if let footnote {
                Text(footnote)
                    .shFont(10)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        // Fill the row's height so tiles with and without a footnote line up;
        // wrap rows of tiles in `MetricTileRow`.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                .fill(Theme.groupFill)
        )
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
    var tint: Color = .orange

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .shFont(11, weight: .medium)
                .foregroundColor(tint)
                .padding(.top, 1)
            Text(text)
                .shFont(11)
                .foregroundColor(.primary.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                .fill(tint.opacity(0.1))
        )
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
                .shFont(26, weight: .light)
                .foregroundColor(.secondary)
            Text(title)
                .shFont(13, weight: .semibold)
            Text(message)
                .shFont(11)
                .foregroundColor(.secondary)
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
                        .shFont(11, weight: isSelected ? .semibold : .medium)
                        .foregroundColor(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color(nsColor: .controlBackgroundColor) : Color.clear)
                                .shadow(color: isSelected ? Color.black.opacity(0.08) : .clear, radius: 1, y: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.groupFill)
        )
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
                .foregroundColor(.secondary)
            TextField(placeholder, text: $text)
                .shFont(12)
                .textFieldStyle(.plain)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .shFont(11)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.groupFill)
        )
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
                .shFont(11, weight: isSelected ? .semibold : .regular)
                .foregroundColor(isSelected ? Theme.accent : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? Theme.accentMuted : Theme.groupFill))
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
            .fill(isHighlighted ? Theme.accentMuted : Theme.muted)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: icon)
                    .shFont(size * 0.45, weight: .medium)
                    .foregroundColor(isHighlighted ? Theme.accent : .secondary)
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
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .shFont(11, weight: .semibold)
                Text(title)
                    .shFont(12, weight: .medium)
            }
            .foregroundColor(Theme.accent)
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
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 9)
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
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 9)
    }
}
