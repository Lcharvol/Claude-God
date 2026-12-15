// ROICalculator.swift
// Cost per assisted commit, independent of where the sessions come from:
// Claude Code JSONL, Codex rollouts or Gemini chats are all reduced to
// ROISessions (a repository, a time window, a cost per model) first.

import Foundation

/// One AI session as ROI sees it.
struct ROISession {
    /// Main repository root the session worked in; nil outside a git repo.
    let repositoryRoot: String?
    let start: Date
    let end: Date
    /// Cost per model display name ("Opus", "gpt-5-codex", …).
    let costByModel: [String: Double]

    var cost: Double { costByModel.values.reduce(0, +) }
}

enum ROICalculator {

    /// A commit counts as assisted when it lands within this long after a
    /// session in the same repository ended.
    static let assistedWindowSeconds: TimeInterval = 2 * 60 * 60

    static func stats(sessions: [ROISession],
                      commits allCommits: [GitCommit],
                      days: Int,
                      now: Date = Date(),
                      calendar: Calendar = .current) -> ROIStats {
        guard !allCommits.isEmpty else { return .empty }

        // Assisted windows (start...end+2h) grouped by repository root
        let windowsByRoot: [String: [ClosedRange<Date>]] = sessions.reduce(into: [:]) { acc, session in
            guard let root = session.repositoryRoot else { return }
            let windowEnd = max(session.start, session.end).addingTimeInterval(assistedWindowSeconds)
            acc[root, default: []].append(session.start...windowEnd)
        }

        let assistedCommits = allCommits.filter { commit in
            windowsByRoot[commit.projectPath]?.contains { $0.contains(commit.date) } ?? false
        }

        let totalCost = sessions.map(\.cost).reduce(0, +)
        let totalLines = assistedCommits.map(\.totalLinesChanged).reduce(0, +)

        let commitsByProject = Dictionary(grouping: assistedCommits, by: { $0.projectPath })
        let sessionsByRoot = Dictionary(grouping: sessions.filter { $0.repositoryRoot != nil },
                                        by: { $0.repositoryRoot ?? "" })

        let byProject: [ProjectROI] = commitsByProject.map { path, commits in
            let projectName = path.split(separator: "/").last.map(String.init) ?? path
            let projectSessions = sessionsByRoot[path] ?? []
            let projectCost = projectSessions.map(\.cost).reduce(0, +)
            let projectLines = commits.map(\.totalLinesChanged).reduce(0, +)
            let modelCosts = projectSessions.reduce(into: [String: Double]()) { acc, session in
                acc.merge(session.costByModel, uniquingKeysWith: +)
            }
            let breakdown = modelCosts.map { model, cost in
                let share = projectCost > 0 ? cost / projectCost : 0
                return (model: model, cost: cost, commits: Int(Double(commits.count) * share))
            }
            return ProjectROI(
                projectName: projectName,
                totalCost: projectCost,
                assistedCommits: commits.count,
                totalLinesChanged: projectLines,
                costPerCommit: commits.isEmpty ? 0 : projectCost / Double(commits.count),
                costPerLine: projectLines == 0 ? 0 : projectCost / Double(projectLines),
                modelBreakdown: breakdown
            )
        }.sorted { $0.totalCost > $1.totalCost }

        let dailyTrend: [(date: Date, cost: Double, commits: Int)] = (0..<days).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: now) else { return nil }
            let dayStart = calendar.startOfDay(for: date)
            guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
            let dayCost = sessions.filter { $0.start >= dayStart && $0.start < dayEnd }.map(\.cost).reduce(0, +)
            let dayCommits = assistedCommits.filter { $0.date >= dayStart && $0.date < dayEnd }.count
            return (date: dayStart, cost: dayCost, commits: dayCommits)
        }.reversed()

        let modelTotals = byProject.flatMap(\.modelBreakdown)
            .reduce(into: [String: (cost: Double, commits: Double)]()) { acc, line in
                let existing = acc[line.model] ?? (cost: 0, commits: 0)
                acc[line.model] = (cost: existing.cost + line.cost, commits: existing.commits + Double(line.commits))
            }
        let byModel = modelTotals.map { model, totals in
            (model: model, cost: totals.cost,
             avgCostPerCommit: totals.commits > 0 ? totals.cost / totals.commits : 0)
        }.sorted { $0.cost > $1.cost }

        return ROIStats(
            period: days,
            totalCost: totalCost,
            totalAssistedCommits: assistedCommits.count,
            totalLinesChanged: totalLines,
            costPerCommit: assistedCommits.isEmpty ? 0 : totalCost / Double(assistedCommits.count),
            costPerLine: totalLines == 0 ? 0 : totalCost / Double(totalLines),
            byProject: byProject,
            dailyTrend: Array(dailyTrend),
            byModel: byModel
        )
    }

    // MARK: - Sources

    /// Claude Code sessions, with their projects directory resolved to a repository.
    static func claudeSessions(_ sessions: [TimelineSession], gitRoots: [String: String]) -> [ROISession] {
        sessions.map { session in
            ROISession(
                repositoryRoot: gitRoots[session.directoryName],
                start: session.startTime,
                end: session.endTime,
                costByModel: session.messages.reduce(into: [:]) { acc, message in
                    acc[claudeFamily(message.model), default: 0] += message.cost
                }
            )
        }
    }

    static func claudeFamily(_ model: String) -> String {
        model.contains("opus") ? "Opus" : model.contains("sonnet") ? "Sonnet"
            : model.contains("haiku") ? "Haiku" : model
    }

    /// Another provider's conversations. `rootFor` resolves a working directory
    /// to its repository root (cached by the caller: it shells out to git).
    static func providerSessions(_ events: [PricedUsageEvent],
                                 rootFor: (String) -> String?) -> [ROISession] {
        Dictionary(grouping: events, by: { $0.event.sessionID }).values.compactMap { rows in
            let sorted = rows.sorted { $0.event.timestamp < $1.event.timestamp }
            guard let first = sorted.first, let last = sorted.last else { return nil }
            return ROISession(
                repositoryRoot: first.event.projectPath.flatMap(rootFor),
                start: first.event.timestamp,
                end: last.event.timestamp,
                costByModel: sorted.reduce(into: [:]) { $0[$1.event.model, default: 0] += $1.cost }
            )
        }
    }
}
