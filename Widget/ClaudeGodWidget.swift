// ClaudeGodWidget.swift
// macOS Desktop Widget — quota gauges for every tracked subscription
// (Claude, ChatGPT, Gemini). One provider gets a row of rings; several get
// one row each with compact bars.

import WidgetKit
import SwiftUI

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

enum WidgetStyle {
    static let accent = Color(red: 0.56, green: 0.39, blue: 0.98)

    static func color(for utilization: Double) -> Color {
        utilization < 50 ? .green : utilization < 80 ? .orange : .red
    }

    /// Brand-ish dot per provider, matching the app's ProviderID tints.
    static func tint(for provider: String) -> Color {
        switch provider {
        case "anthropic": return Color(red: 0.85, green: 0.47, blue: 0.34)
        case "openai": return Color(red: 0.06, green: 0.64, blue: 0.50)
        case "gemini": return Color(red: 0.26, green: 0.52, blue: 0.96)
        default: return .secondary
        }
    }

    static func cost(_ value: Double) -> String {
        value >= 0.01 ? String(format: "$%.2f", value) : String(format: "$%.3f", value)
    }
}

// MARK: - Components

struct QuotaGaugeView: View {
    let gauge: WidgetPayload.Gauge

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(min(gauge.utilization, 100) / 100))
                    .stroke(WidgetStyle.color(for: gauge.utilization),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(gauge.utilization))%")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .frame(width: 36, height: 36)

            Text(gauge.label)
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}

/// One gauge as label, thin bar and percentage — for stacked provider rows.
struct QuotaBarView: View {
    let gauge: WidgetPayload.Gauge

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                Text(gauge.label)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(Int(gauge.utilization))%")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundColor(gauge.utilization >= 50 ? WidgetStyle.color(for: gauge.utilization) : .primary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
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
                    .font(.system(size: 10, weight: .semibold))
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
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                Text("Open app to load data")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Spacer()
            } else if sections.count == 1, let only = sections.first {
                singleProvider(only)
            } else {
                multipleProviders
            }
        }
        .padding(12)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text("C")
                .font(.system(size: 11, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(WidgetStyle.accent))
            Text(sections.count == 1 ? (sections.first?.name ?? "Claude God") : "Claude God")
                .font(.system(size: 11, weight: .semibold))
            Spacer()
            if let stale = staleness {
                Text(stale)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(.orange)
            } else if let cost = entry.payload?.todayCost, cost > 0 {
                Text(WidgetStyle.cost(cost))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(.secondary)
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
                Text("\(messages) messages today")
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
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
