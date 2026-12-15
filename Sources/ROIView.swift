// ROIView.swift
// ROI tab: cost per assisted commit is the hero, with its trend; commit
// activity, then breakdowns by project and model.

import SwiftUI

struct ROIView: View {
    @ObservedObject var manager: UsageManager

    private static let projectLimit = 5
    /// Minimum days of history before comparing the two halves of the period.
    private static let minTrendDays = 10
    private static let barAreaHeight: CGFloat = 44

    var body: some View {
        if !manager.isGitAvailable {
            MessageState(
                icon: "exclamationmark.triangle",
                title: "Git not found",
                message: "Install Git to see your ROI metrics."
            )
        } else if manager.isLoadingROI {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Analyzing git history…")
                    .shFont(11)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        } else if manager.roiStats.totalAssistedCommits == 0 {
            VStack(spacing: 12) {
                MessageState(
                    icon: "point.topleft.down.curvedto.point.bottomright.up",
                    title: "No assisted commits yet",
                    message: "Commit within 2 hours of a Claude Code session\nand it shows up here."
                )
                SHButton(label: "Rescan", icon: "arrow.clockwise", style: .outline) {
                    manager.refreshROI()
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            content(manager.roiStats)
        }
    }

    // MARK: - Pure helpers

    /// Percent change in cost per commit between the first and second half of the trend.
    /// Negative means each commit got cheaper. Nil when there isn't enough history.
    static func costPerCommitChange(_ trend: [(date: Date, cost: Double, commits: Int)]) -> Double? {
        guard trend.count >= minTrendDays else { return nil }
        let middle = trend.count / 2
        let costPerCommit = { (slice: ArraySlice<(date: Date, cost: Double, commits: Int)>) -> Double? in
            let commits = slice.map(\.commits).reduce(0, +)
            guard commits > 0 else { return nil }
            return slice.map(\.cost).reduce(0, +) / Double(commits)
        }
        guard let before = costPerCommit(trend[..<middle]), before > 0,
              let after = costPerCommit(trend[middle...]) else { return nil }
        return (after - before) / before * 100
    }

    // MARK: - Content

    private func content(_ stats: ROIStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            hero(stats)
            tiles(stats)
            if !stats.dailyTrend.isEmpty {
                activitySection(stats.dailyTrend)
            }
            if !stats.byProject.isEmpty {
                projectsSection(Array(stats.byProject.prefix(Self.projectLimit)))
            }
            if !stats.byModel.isEmpty {
                modelsSection(stats.byModel)
            }
            footer
        }
    }

    // MARK: - Hero

    private func hero(_ stats: ROIStats) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Cost per commit")
                    .shFont(11, weight: .medium)
                    .foregroundColor(.secondary)
                Text(Format.costCompact(stats.costPerCommit))
                    .shFont(32, weight: .bold, design: .rounded)
                    .contentTransition(.numericText())
                Text("\(stats.totalAssistedCommits) assisted commits · last \(stats.period) days")
                    .shFont(11)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if let change = Self.costPerCommitChange(stats.dailyTrend) {
                trendPill(change)
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private func trendPill(_ change: Double) -> some View {
        let isCheaper = change < 0
        let tint: Color = isCheaper ? .green : .orange
        return HStack(spacing: 3) {
            Image(systemName: isCheaper ? "arrow.down.right" : "arrow.up.right")
                .shFont(10, weight: .bold)
            Text("\(String(format: "%.0f", abs(change)))%")
                .shFont(11, weight: .medium)
        }
        .foregroundColor(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.1)))
        .help("Cost per commit, second half of the period vs the first half")
    }

    // MARK: - Tiles

    private func tiles(_ stats: ROIStats) -> some View {
        HStack(spacing: 6) {
            MetricTile(label: "Spend", value: Format.costCompact(stats.totalCost), footnote: "\(stats.period) days")
            MetricTile(label: "Lines changed", value: "\(stats.totalLinesChanged)")
            MetricTile(label: "Per line", value: Format.cost(stats.costPerLine))
        }
    }

    // MARK: - Activity

    private func activitySection(_ trend: [(date: Date, cost: Double, commits: Int)]) -> some View {
        let maxCommits = max(trend.map(\.commits).max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Commits per day", trailing: "\(trend.count) days")
            InsetGroup {
                VStack(spacing: 4) {
                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(Array(trend.enumerated()), id: \.offset) { _, day in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(day.commits > 0 ? Theme.accent.opacity(0.75) : Theme.muted)
                                .frame(height: max(2, Self.barAreaHeight * CGFloat(day.commits) / CGFloat(maxCommits)))
                                .help("\(day.date.formatted(date: .abbreviated, time: .omitted)): \(day.commits) commits · \(Format.cost(day.cost))")
                        }
                    }
                    .frame(height: Self.barAreaHeight, alignment: .bottom)

                    if let first = trend.first?.date, let last = trend.last?.date {
                        HStack {
                            Text(first.formatted(.dateTime.day().month(.abbreviated)))
                            Spacer()
                            Text(last.formatted(.dateTime.day().month(.abbreviated)))
                        }
                        .shFont(9, design: .monospaced)
                        .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 10)
            }
        }
    }

    // MARK: - Projects

    private func projectsSection(_ projects: [ProjectROI]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Projects", trailing: "per commit")
            InsetGroup {
                ForEach(Array(projects.enumerated()), id: \.element.id) { index, project in
                    if index > 0 { GroupDivider() }
                    HStack(spacing: 8) {
                        Image(systemName: "folder")
                            .shFont(11, weight: .medium)
                            .foregroundColor(.secondary)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(project.projectName)
                                .shFont(12)
                                .lineLimit(1)
                            Text("\(project.assistedCommits) commits · \(project.totalLinesChanged) lines · \(Format.costCompact(project.totalCost))")
                                .shFont(10)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(Format.costCompact(project.costPerCommit))
                            .shFont(12, weight: .semibold, design: .monospaced)
                            .fixedSize()
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - Models

    private func modelsSection(_ models: [(model: String, cost: Double, avgCostPerCommit: Double)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Model efficiency", trailing: "per commit")
            InsetGroup {
                ForEach(Array(models.enumerated()), id: \.offset) { index, entry in
                    if index > 0 { GroupDivider() }
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.modelColor(entry.model))
                            .frame(width: 7, height: 7)
                            .frame(width: 16)
                        Text(entry.model)
                            .shFont(12)
                        Spacer()
                        Text(Format.costCompact(entry.cost))
                            .shFont(11, design: .monospaced)
                            .foregroundColor(.secondary)
                        Text(Format.costCompact(entry.avgCostPerCommit))
                            .shFont(12, weight: .semibold, design: .monospaced)
                            .frame(width: 64, alignment: .trailing)
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("Commits made within 2 hours of a Claude Code session count as assisted.")
                .shFont(10)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            SHButton(label: "Rescan", icon: "arrow.clockwise", style: .ghost) {
                manager.refreshROI()
            }
            .help("Re-read git history")
        }
        .padding(.top, 2)
    }
}

// MARK: - Message state

/// Centered icon + title + explanation, for empty and unavailable states.
struct MessageState: View {
    let icon: String
    let title: String
    let message: String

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
        .padding(.vertical, 40)
    }
}
