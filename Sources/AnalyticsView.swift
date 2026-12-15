// AnalyticsView.swift
// Analytics tab: the 30-day spend as the hero, its trend right under it,
// then breakdowns (models, projects, efficiency, activity, sessions, days).

import SwiftUI

struct AnalyticsView: View {
    @ObservedObject var manager: UsageManager
    @AppStorage(UDKey.dailyRange) private var dailyRange: Int = 7
    @State private var hasCopied = false

    private static let projectLimit = 5
    private static let sessionLimit = 5
    private static let heatmapDays = 56   // 8 weeks
    private static let copiedFeedbackDelay: TimeInterval = 1.5

    var body: some View {
        if manager.displayedMonthStats.totalMessages == 0 {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if let notice = Self.billedElsewhereNotice(manager.displayedBilledElsewhere,
                                                           provider: manager.selectedProvider) {
                    NoticeBanner(icon: "arrow.triangle.branch", text: notice, tint: .secondary)
                }
                hero
                metricTiles
                budgetSection
                modelsSection
                projectsSection
                efficiencySection
                activitySection
                recentSessionsSection
                dailySection
                if manager.isShowingClaude {
                    actions
                } else {
                    providerActions
                }
            }
        }
    }

    // MARK: - Pure helpers

    /// Says how much of the figures below another vendor billed, so they aren't
    /// read as use of the provider's plan. nil when everything went through the plan.
    static func billedElsewhereNotice(_ routes: [LocalUsageSummary.RouteLine],
                                      provider: ProviderID) -> String? {
        guard !routes.isEmpty else { return nil }
        let total = routes.map(\.cost).reduce(0, +)
        let vendors = ListFormatter.localizedString(byJoining: routes.map(\.route))
        return "\(Format.costCompact(total)) of this \(provider.cliName) usage went through \(vendors). "
            + "That provider bills it, and it doesn't count against your \(provider.displayName) limits."
    }

    /// Each model's share of total cost, 0...1, for the stacked split bar.
    static func costShares(_ models: [ModelUsage]) -> [(model: ModelUsage, share: Double)] {
        let total = models.map(\.cost).reduce(0, +)
        guard total > 0 else { return [] }
        return models.map { (model: $0, share: $0.cost / total) }
    }

    /// Days shown by the trend and daily list, newest last for charts.
    private var rangeDays: [DailyUsage] {
        Array(manager.displayedMonthStats.daily.prefix(dailyRange))
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .shFont(26, weight: .light)
                .foregroundColor(.secondary)
            Text("No sessions yet")
                .shFont(13, weight: .semibold)
            Text(emptyMessage)
                .shFont(11)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var emptyMessage: String {
        switch manager.selectedProvider {
        case .anthropic: return "Analytics show up once you use Claude Code.\nData is read from ~/.claude/projects/."
        case .openai: return "Analytics show up once you use Codex CLI.\nData is read from ~/.codex/sessions/."
        case .gemini: return "Analytics show up once you use Gemini CLI.\nData is read from ~/.gemini/tmp/."
        }
    }

    // MARK: - Hero

    private var hero: some View {
        let stats = manager.displayedMonthStats
        let comparison = stats.weekComparison

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last 30 days")
                        .shFont(11, weight: .medium)
                        .foregroundColor(.secondary)
                    Text(Format.costCompact(stats.totalCost))
                        .shFont(32, weight: .bold, design: .rounded)
                        .contentTransition(.numericText())
                    Text("\(stats.sessionCount) sessions · \(stats.totalMessages) msgs · \(Format.tokens(stats.totalTokens.totalTokens)) tokens")
                        .shFont(11)
                        .foregroundColor(.secondary)
                }
                Spacer()
                if comparison.lastWeekCost > 0 {
                    weekDeltaPill(comparison)
                }
            }

            if stats.daily.count >= 2 {
                VStack(alignment: .trailing, spacing: 6) {
                    rangePicker
                    SparklineView(
                        data: rangeDays.reversed().map(\.cost),
                        labels: rangeDays.reversed().map(\.dateLabel)
                    )
                    .frame(height: 56)
                }
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
    }

    private func weekDeltaPill(_ comparison: WeekComparison) -> some View {
        let isUp = comparison.costDelta >= 0
        let tint: Color = isUp ? .orange : .green
        return HStack(spacing: 3) {
            Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
                .shFont(10, weight: .bold)
            Text("\(String(format: "%.0f", abs(comparison.costDeltaPercent)))% vs last week")
                .shFont(11, weight: .medium)
        }
        .foregroundColor(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.1)))
        .help("This week \(Format.cost(comparison.thisWeekCost)) · last week \(Format.cost(comparison.lastWeekCost))")
    }

    private var rangePicker: some View {
        Picker("Range", selection: $dailyRange) {
            Text("7d").tag(7)
            Text("14d").tag(14)
            Text("30d").tag(30)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .controlSize(.mini)
        .frame(width: 120)
    }

    // MARK: - Metric tiles

    private var metricTiles: some View {
        MetricTileRow {
            MetricTile(
                label: "Today",
                value: Format.costCompact(manager.displayedTodayStats.totalCost),
                footnote: "\(manager.displayedTodayStats.totalMessages) msgs"
            )
            MetricTile(
                label: "7 days",
                value: Format.costCompact(manager.displayedWeekStats.totalCost),
                footnote: "\(manager.displayedWeekStats.totalMessages) msgs"
            )
            if manager.isShowingClaude, let forecast = manager.monthlyForecast {
                MetricTile(
                    label: "Month forecast",
                    value: Format.costCompact(forecast.projected),
                    footnote: "\(forecast.daysRemaining) days left"
                )
            }
        }
    }

    // MARK: - Budget

    @ViewBuilder
    private var budgetSection: some View {
        if manager.isShowingClaude, let utilization = manager.budgetUtilization {
            let level = UsageLevel(utilization: utilization)
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(
                    title: "Daily budget",
                    trailing: "\(Format.cost(manager.displayedTodayStats.totalCost)) / $\(String(format: "%.0f", manager.dailyBudget))"
                )
                InsetGroup {
                    UsageBar(fraction: utilization / 100, tint: level.tint, height: 6)
                        .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - Models

    @ViewBuilder
    private var modelsSection: some View {
        let models = manager.displayedMonthStats.aggregatedModels
        if !models.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Models")
                InsetGroup {
                    ModelSplitBar(shares: Self.costShares(models))
                        .padding(.vertical, 10)
                    ForEach(models) { model in
                        GroupDivider()
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Theme.modelColor(model.model))
                                .frame(width: 7, height: 7)
                                .frame(width: 16)
                            Text(model.shortName)
                                .shFont(12)
                            Spacer()
                            Text(Format.tokens(model.tokens.totalTokens))
                                .shFont(11, design: .monospaced)
                                .foregroundColor(.secondary)
                            Text(Format.costCompact(model.cost))
                                .shFont(12, weight: .semibold, design: .monospaced)
                                .frame(width: 64, alignment: .trailing)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    // MARK: - Projects

    @ViewBuilder
    private var projectsSection: some View {
        let projects = Array(manager.displayedMonthStats.byProject.prefix(Self.projectLimit))
        if !projects.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Projects")
                InsetGroup {
                    ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                        if index > 0 { GroupDivider() }
                        projectRow(project)
                    }
                }
            }
        }
    }

    private func projectRow(_ project: ProjectUsage) -> some View {
        // Budgets are keyed by Claude project directory; other providers have none.
        let budget = manager.isShowingClaude
            ? manager.projectBudgets[project.directoryName].flatMap { $0 > 0 ? $0 : nil }
            : nil
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .shFont(11, weight: .medium)
                    .foregroundColor(.secondary)
                    .frame(width: 16)
                Text(project.projectName)
                    .shFont(12)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(project.totalMessages) msgs")
                    .shFont(11, design: .monospaced)
                    .foregroundColor(.secondary)
                Text(Format.costCompact(project.totalCost))
                    .shFont(12, weight: .semibold, design: .monospaced)
                    .lineLimit(1)
                    .fixedSize()
            }
            if let budget {
                let utilization = project.totalCost / budget * 100
                UsageBar(fraction: utilization / 100, tint: UsageLevel(utilization: utilization).tint, height: 3)
                    .padding(.leading, 24)
                    .help("\(Format.cost(project.totalCost)) / $\(String(format: "%.0f", budget)) monthly budget")
            }
        }
        .padding(.vertical, 8)
        .help("\(project.projectName): \(project.sessionCount) sessions · \(project.totalMessages) messages · \(Format.cost(project.totalCost))")
    }

    // MARK: - Efficiency

    private var efficiencySection: some View {
        let stats = manager.displayedMonthStats
        let efficiency = stats.efficiency(sessionCount: stats.sessionCount)
        // Claude compares cache reads with cache writes; the others only report
        // how much input came from cache.
        let cacheHitRate = manager.isShowingClaude
            ? efficiency.cacheHitRate
            : ProviderStatsBuilder.cacheHitRate(stats.totalTokens)
        let totalMinutes = manager.displayedSessionHistory.map(\.duration).reduce(0, +) / 60
        let costPerMinute = totalMinutes > 1 ? stats.totalCost / totalMinutes : 0
        let trend = efficiency.costPerMessageTrend

        return VStack(alignment: .leading, spacing: 6) {
            SectionHeader(
                title: "Efficiency",
                trailing: abs(trend) > 0.001 ? "Cost per msg \(trend > 0 ? "rising" : "falling")" : nil
            )
            MetricTileRow {
                MetricTile(label: "Per message", value: Format.cost(efficiency.costPerMessage))
                MetricTile(label: "Per minute", value: Format.cost(costPerMinute))
                MetricTile(label: "Cache hits", value: String(format: "%.0f%%", cacheHitRate))
            }
        }
    }

    // MARK: - Activity

    @ViewBuilder
    private var activitySection: some View {
        let days = manager.displayedMonthStats.heatmap(days: Self.heatmapDays)
        if !days.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Activity", trailing: "8 weeks")
                InsetGroup {
                    HeatmapGrid(days: days)
                        .frame(height: 62)
                        .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - Recent sessions

    @ViewBuilder
    private var recentSessionsSection: some View {
        let sessions = Array(manager.displayedSessionHistory.prefix(Self.sessionLimit))
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Recent sessions")
                InsetGroup {
                    ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                        if index > 0 { GroupDivider() }
                        sessionRow(session)
                    }
                }
            }
        }
    }

    private func sessionRow(_ session: SessionInfo) -> some View {
        let annotation = manager.annotation(for: session.id)
        return HStack(alignment: .top, spacing: 8) {
            Button {
                manager.toggleStar(sessionID: session.id)
            } label: {
                Image(systemName: annotation.starred ? "star.fill" : "star")
                    .shFont(11)
                    .foregroundColor(annotation.starred ? .yellow : .secondary)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)
            .help(annotation.starred ? "Unstar" : "Star")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(session.topic)
                        .shFont(12)
                        .lineLimit(1)
                    if !annotation.tag.isEmpty {
                        Text(annotation.tag)
                            .shFont(10, weight: .medium)
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Theme.accentMuted))
                    }
                }
                Text([session.projectName, session.primaryModel, session.durationLabel, session.timeLabel]
                    .joined(separator: " · "))
                    .shFont(10)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.cost(session.cost))
                    .shFont(12, weight: .semibold, design: .monospaced)
                Text("\(session.messageCount) msgs")
                    .shFont(10)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Daily

    @ViewBuilder
    private var dailySection: some View {
        let days = rangeDays
        if !days.isEmpty {
            let maxCost = max(days.map(\.cost).max() ?? 0, 0.0001)
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Daily", trailing: "\(dailyRange) days")
                InsetGroup {
                    VStack(spacing: 6) {
                        ForEach(days) { day in
                            HStack(spacing: 8) {
                                Text(day.dateLabel)
                                    .shFont(11)
                                    .foregroundColor(.secondary)
                                    .frame(width: 64, alignment: .leading)
                                UsageBar(fraction: day.cost / maxCost, tint: Theme.accent.opacity(0.7), height: 6)
                                Text(Format.cost(day.cost))
                                    .shFont(11, weight: .semibold, design: .monospaced)
                                    .frame(width: 56, alignment: .trailing)
                            }
                            .help("\(day.dateLabel): \(Format.cost(day.cost)) · \(day.messageCount) msgs · \(Format.tokens(day.tokens.totalTokens)) tokens")
                        }
                    }
                    .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - Actions

    private var actions: some View {
        HStack(spacing: 4) {
            SHButton(
                label: "Rescan",
                icon: manager.isLoadingStats ? nil : "arrow.clockwise",
                style: .ghost,
                isLoading: manager.isLoadingStats
            ) {
                manager.refreshStats()
            }
            .disabled(manager.isLoadingStats)
            .help("Re-read session files from ~/.claude/projects/")

            Spacer()

            SHButton(
                label: hasCopied ? "Copied" : "Copy",
                icon: hasCopied ? "checkmark" : "doc.on.doc",
                style: hasCopied ? .success : .ghost
            ) {
                guard manager.copyStatsToClipboard() else { return }
                hasCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.copiedFeedbackDelay) {
                    hasCopied = false
                }
            }

            SHButton(
                label: exportLabel("CSV", result: manager.csvExportSuccess),
                icon: manager.csvExportSuccess == true ? "checkmark" : "square.and.arrow.up",
                style: manager.csvExportSuccess == true ? .success : .ghost
            ) {
                manager.exportCSV()
            }

            SHButton(
                label: exportLabel("JSON", result: manager.jsonExportSuccess),
                icon: manager.jsonExportSuccess == true ? "checkmark" : "square.and.arrow.up",
                style: manager.jsonExportSuccess == true ? .success : .ghost
            ) {
                manager.exportJSON()
            }
        }
        .padding(.top, 2)
    }

    /// Other providers' logs are re-read on refresh; copy/export stay Claude-only.
    private var providerActions: some View {
        HStack(spacing: 4) {
            SHButton(label: "Rescan", icon: "arrow.clockwise", style: .ghost) {
                manager.providers.refreshAll(force: true)
            }
            .help("Re-read \(manager.selectedProvider.cliName) logs")
            Spacer()
        }
        .padding(.top, 2)
    }

    private func exportLabel(_ format: String, result: Bool?) -> String {
        switch result {
        case .some(true): return "Saved"
        case .some(false): return "Failed"
        case .none: return format
        }
    }
}

// MARK: - Model split bar

/// Horizontal bar split by each model's share of cost, with a compact legend.
private struct ModelSplitBar: View {
    let shares: [(model: ModelUsage, share: Double)]

    private static let gap: CGFloat = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let available = geo.size.width - Self.gap * CGFloat(max(shares.count - 1, 0))
                HStack(spacing: Self.gap) {
                    ForEach(shares, id: \.model.id) { entry in
                        Capsule()
                            .fill(Theme.modelColor(entry.model.model))
                            .frame(width: max(2, available * CGFloat(entry.share)))
                    }
                }
            }
            .frame(height: 8)

            HStack(spacing: 10) {
                ForEach(shares, id: \.model.id) { entry in
                    Text("\(entry.model.shortName) \(Int((entry.share * 100).rounded()))%")
                        .shFont(10)
                        .foregroundColor(.secondary)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shares.map { "\($0.model.shortName) \(Int(($0.share * 100).rounded())) percent" }
            .joined(separator: ", "))
    }
}
