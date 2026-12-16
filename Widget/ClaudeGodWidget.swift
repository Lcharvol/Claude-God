// ClaudeGodWidget.swift
// macOS Desktop Widget — quota gauges for every tracked subscription
// (Claude, ChatGPT, Gemini). One provider gets a row of rings; several get
// one row each with compact bars.

import WidgetKit
import SwiftUI
import AppKit

// MARK: - Timeline

struct QuotaEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPayload?

    static let placeholder = QuotaEntry(
        date: Date(),
        payload: WidgetPayload(
            sections: [
                WidgetPayload.Section(provider: "anthropic", name: "Claude", gauges: [
                    .init(label: "Session", utilization: 0),
                    .init(label: "Weekly", utilization: 0),
                ]),
                WidgetPayload.Section(provider: "openai", name: "ChatGPT", gauges: [
                    .init(label: "Session", utilization: 0),
                    .init(label: "Weekly", utilization: 0),
                ]),
            ],
            todayCost: 0,
            todayMessages: 0,
            updatedAt: Date()
        )
    )
}

struct ClaudeGodProvider: TimelineProvider {
    private static let refreshMinutes = 5

    func placeholder(in context: Context) -> QuotaEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (QuotaEntry) -> Void) {
        completion(context.isPreview ? .placeholder : makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaEntry>) -> Void) {
        let next = Calendar.current.date(byAdding: .minute, value: Self.refreshMinutes, to: Date())
            ?? Date().addingTimeInterval(TimeInterval(Self.refreshMinutes * 60))
        completion(Timeline(entries: [makeEntry()], policy: .after(next)))
    }

    private func makeEntry() -> QuotaEntry {
        let defaults = UserDefaults(suiteName: WidgetPayload.appGroup) ?? .standard
        let payload = defaults.data(forKey: WidgetPayload.defaultsKey).flatMap(WidgetPayload.decode)
        return QuotaEntry(date: Date(), payload: payload)
    }
}

// MARK: - Styling

/// The app's visual language (black canvas, warm ink, light numbers, mono
/// labels), restated here because the widget target can't see `Sources/`.
enum WidgetStyle {
    private static func adaptive(dark: UInt32, light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    static let canvas = adaptive(dark: 0x000000, light: 0xF6F3EE)
    static let ink = adaptive(dark: 0xF2EEE7, light: 0x141210)
    static let inkTertiary = ink.opacity(0.56)
    static let track = ink.opacity(0.1)

    static let ringSession = adaptive(dark: 0xFB923C, light: 0xE8730F)
    static let ringWeekly = adaptive(dark: 0x34D399, light: 0x0F9F6E)
    static let ringModel = adaptive(dark: 0xA78BFA, light: 0x7C5CF2)
    static let critical = adaptive(dark: 0xFF5A4F, light: 0xD92D20)

    /// Tracking of the light numbers and of the uppercase mono labels, in points.
    static let numberKerning: CGFloat = -0.3
    static let labelKerning: CGFloat = 0.4

    static func color(for utilization: Double) -> Color {
        utilization < 50 ? ringWeekly : utilization < 80 ? ringSession : critical
    }

    /// Dot per provider, matching the app's provider colours.
    static func tint(for provider: String) -> Color {
        switch provider {
        case "anthropic": return adaptive(dark: 0xFF8A5C, light: 0xE0623A)
        case "openai": return adaptive(dark: 0x3FE0C0, light: 0x0FA88E)
        case "gemini": return adaptive(dark: 0x6F9BFF, light: 0x3F6FE8)
        default: return inkTertiary
        }
    }

    static func cost(_ value: Double) -> String {
        value >= 0.01 ? String(format: "$%.2f", value) : String(format: "$%.3f", value)
    }
}

// MARK: - Components

/// Small uppercase mono caption.
private struct WidgetLabel: View {
    let text: String
    var size: CGFloat = 7.5

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: size, design: .monospaced))
            .kerning(WidgetStyle.labelKerning)
            .foregroundColor(WidgetStyle.inkTertiary)
            .lineLimit(1)
    }
}

/// The app's mark: the logo's three rings over faint tracks.
private struct WidgetMark: View {
    private static let diameters: [CGFloat] = [17, 11.5, 6]
    private static let fractions: [CGFloat] = [0.62, 0.34, 0.83]
    private static let lineWidth: CGFloat = 1.6
    private static let trackOpacity = 0.14
    private static let tints: [Color] = [WidgetStyle.ringSession, WidgetStyle.ringWeekly, WidgetStyle.ringModel]

    var body: some View {
        ZStack {
            ForEach(Array(Self.tints.enumerated()), id: \.offset) { index, tint in
                ZStack {
                    Circle()
                        .stroke(WidgetStyle.ink.opacity(Self.trackOpacity), lineWidth: Self.lineWidth)
                    Circle()
                        .trim(from: 0, to: Self.fractions[index])
                        .stroke(tint, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: Self.diameters[index], height: Self.diameters[index])
            }
        }
        .frame(width: 18, height: 18)
    }
}

/// Canvas behind the widget: the container background where the system has
/// one (macOS 14+), a plain fill before that.
private struct WidgetCanvas: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.containerBackground(WidgetStyle.canvas, for: .widget)
        } else {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(WidgetStyle.canvas)
        }
    }
}

struct QuotaGaugeView: View {
    let gauge: WidgetPayload.Gauge

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(WidgetStyle.track, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(min(gauge.utilization, 100) / 100))
                    .stroke(WidgetStyle.color(for: gauge.utilization),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(gauge.utilization))%")
                    .font(.system(size: 11, weight: .light))
                    .kerning(WidgetStyle.numberKerning)
            }
            .frame(width: 36, height: 36)

            WidgetLabel(text: gauge.label)
        }
    }
}

/// One gauge as label, thin bar and percentage — for stacked provider rows.
struct QuotaBarView: View {
    let gauge: WidgetPayload.Gauge

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                WidgetLabel(text: gauge.label)
                Spacer(minLength: 2)
                Text("\(Int(gauge.utilization))%")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(gauge.utilization >= 50 ? WidgetStyle.color(for: gauge.utilization) : WidgetStyle.ink)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(WidgetStyle.track)
                    Capsule()
                        .fill(WidgetStyle.color(for: gauge.utilization))
                        .frame(width: geo.size.width * CGFloat(min(max(gauge.utilization, 0), 100) / 100))
                }
            }
            .frame(height: 3)
        }
    }
}

struct ProviderRowView: View {
    let section: WidgetPayload.Section
    let maxBars: Int
    let showsName: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(WidgetStyle.tint(for: section.provider))
                .frame(width: 6, height: 6)
            if showsName {
                Text(section.name)
                    .font(.system(size: 10))
                    .lineLimit(1)
                    .frame(width: 52, alignment: .leading)
            }
            ForEach(Array(section.gauges.prefix(maxBars).enumerated()), id: \.offset) { _, gauge in
                QuotaBarView(gauge: gauge)
            }
        }
    }
}

// MARK: - Widget view

struct ClaudeGodWidgetView: View {
    let entry: QuotaEntry
    @Environment(\.widgetFamily) private var family

    private var sections: [WidgetPayload.Section] { entry.payload?.visibleSections ?? [] }

    private var staleness: String? {
        guard let updatedAt = entry.payload?.updatedAt else { return nil }
        let elapsed = entry.date.timeIntervalSince(updatedAt)
        guard elapsed >= 300 else { return nil }
        let hours = Int(elapsed) / 3600
        let minutes = (Int(elapsed) % 3600) / 60
        return hours > 0 ? "\(hours)h ago" : "\(minutes)m ago"
    }

    var body: some View {
        VStack(spacing: 8) {
            header
            if sections.isEmpty {
                Spacer()
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .light))
                    .foregroundColor(WidgetStyle.inkTertiary)
                Text("Open app to load data")
                    .font(.system(size: 10))
                    .foregroundColor(WidgetStyle.inkTertiary)
                Spacer()
            } else if sections.count == 1, let only = sections.first {
                singleProvider(only)
            } else {
                multipleProviders
            }
        }
        .padding(12)
        .foregroundColor(WidgetStyle.ink)
        .modifier(WidgetCanvas())
    }

    private var header: some View {
        HStack(spacing: 4) {
            WidgetMark()
            Text(sections.count == 1 ? (sections.first?.name ?? "Claude God") : "Claude God")
                .font(.system(size: 11))
            Spacer()
            if let stale = staleness {
                Text(stale)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(WidgetStyle.ringSession)
            } else if let cost = entry.payload?.todayCost, cost > 0 {
                Text(WidgetStyle.cost(cost))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(WidgetStyle.inkTertiary)
            }
        }
    }

    /// One provider: the original row of rings (two on small, four on medium).
    private func singleProvider(_ section: WidgetPayload.Section) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                ForEach(Array(section.gauges.prefix(family == .systemSmall ? 2 : 4).enumerated()),
                        id: \.offset) { _, gauge in
                    QuotaGaugeView(gauge: gauge)
                }
            }
            .frame(maxWidth: .infinity)

            if section.provider == "anthropic", let messages = entry.payload?.todayMessages, messages > 0 {
                WidgetLabel(text: "\(messages) messages today", size: 8)
            }
        }
    }

    /// Several providers: one row each. Small shows the fullest window only and
    /// drops the names (the dot color tells them apart); medium shows two.
    private var multipleProviders: some View {
        let isSmall = family == .systemSmall
        return VStack(alignment: .leading, spacing: isSmall ? 8 : 10) {
            ForEach(sections.prefix(3), id: \.provider) { section in
                ProviderRowView(section: isSmall ? section.fullestFirst : section,
                                maxBars: isSmall ? 1 : 2,
                                showsName: !isSmall)
            }
            Spacer(minLength: 0)
        }
    }
}

private extension WidgetPayload.Section {
    /// Same section with its fullest gauge first.
    var fullestFirst: WidgetPayload.Section {
        WidgetPayload.Section(provider: provider, name: name,
                              gauges: gauges.sorted { $0.utilization > $1.utilization })
    }
}

// MARK: - Widget

@main
struct ClaudeGodWidget: Widget {
    let kind = "ClaudeGodWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ClaudeGodProvider()) { entry in
            ClaudeGodWidgetView(entry: entry)
        }
        .configurationDisplayName("AI Quotas")
        .description("Claude, ChatGPT and Gemini subscription limits at a glance")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
