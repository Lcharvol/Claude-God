// ProviderAnalytics.swift
// Turns a provider's priced UsageEvents into the same models Claude's
// Analytics and Timeline tabs already render (UsageStats, SessionInfo,
// TimelineSession), so those screens work for ChatGPT and Gemini unchanged.
// Everything here is pure.

import Foundation

/// One model call with its API-equivalent cost already applied.
struct PricedUsageEvent {
    let event: UsageEvent
    let cost: Double
}

/// What the Analytics tab needs for one provider, computed once per refresh.
struct ProviderAnalytics {
    let today: UsageStats
    let week: UsageStats
    let month: UsageStats
    let recentSessions: [SessionInfo]

    static let empty = ProviderAnalytics(today: UsageStats(), week: UsageStats(),
                                         month: UsageStats(), recentSessions: [])

    static func make(from events: [PricedUsageEvent],
                     now: Date = Date(),
                     calendar: Calendar = .current,
                     recentLimit: Int = 15) -> ProviderAnalytics {
        let todayStart = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let since: (Date) -> [PricedUsageEvent] = { date in events.filter { $0.event.timestamp >= date } }
        return ProviderAnalytics(
            today: ProviderStatsBuilder.stats(since(todayStart), calendar: calendar),
            week: ProviderStatsBuilder.stats(since(weekStart), calendar: calendar),
            month: ProviderStatsBuilder.stats(events, calendar: calendar),
            recentSessions: Array(ProviderStatsBuilder.sessions(events).prefix(recentLimit))
        )
    }
}

enum ProviderStatsBuilder {

    /// Number of colors DayTimelineView cycles through for projects.
    static let projectColorCount = 8

    // MARK: - Tokens

    /// Provider input counts include cache hits; Claude's TokenUsage keeps them
    /// apart, so the cached part moves to `cacheReadTokens`.
    static func tokenUsage(of event: UsageEvent) -> TokenUsage {
        let cached = min(event.cachedInputTokens, event.inputTokens)
        return TokenUsage(inputTokens: event.inputTokens - cached,
                          outputTokens: event.outputTokens,
                          cacheCreationTokens: 0,
                          cacheReadTokens: cached)
    }

    static func totalTokens(_ events: [PricedUsageEvent]) -> TokenUsage {
        events.reduce(into: TokenUsage()) { $0.add(tokenUsage(of: $1.event)) }
    }

    /// Share of input tokens served from cache, in percent. Claude's own
    /// efficiency metric compares reads with cache writes, which these
    /// providers don't report.
    static func cacheHitRate(_ tokens: TokenUsage) -> Double {
        let input = tokens.inputTokens + tokens.cacheReadTokens
        return input > 0 ? Double(tokens.cacheReadTokens) / Double(input) * 100 : 0
    }

    // MARK: - Stats

    static func stats(_ events: [PricedUsageEvent], calendar: Calendar = .current) -> UsageStats {
        let cost: ([PricedUsageEvent]) -> Double = { $0.map(\.cost).reduce(0, +) }

        let byModel = Dictionary(grouping: events, by: { $0.event.model })
            .map { ModelUsage(model: $0.key, tokens: totalTokens($0.value), cost: cost($0.value)) }
            .sorted { $0.cost > $1.cost }

        let daily = Dictionary(grouping: events, by: { calendar.startOfDay(for: $0.event.timestamp) })
            .map { DailyUsage(date: $0.key, tokens: totalTokens($0.value),
                              cost: cost($0.value), messageCount: $0.value.count) }
            .sorted { $0.date > $1.date }

        let byProject = Dictionary(grouping: events, by: { $0.event.project ?? "Unknown" })
            .map { name, rows in
                ProjectUsage(projectName: name,
                             directoryName: name,
                             totalCost: cost(rows),
                             totalMessages: rows.count,
                             sessionCount: Set(rows.map(\.event.sessionID)).count)
            }
            .sorted { $0.totalCost > $1.totalCost }

        return UsageStats(
            totalCost: cost(events),
            totalTokens: totalTokens(events),
            totalMessages: events.count,
            sessionCount: Set(events.map(\.event.sessionID)).count,
            byModel: byModel,
            daily: daily,
            byProject: byProject
        )
    }

    // MARK: - Sessions

    /// Model with the highest cost within a session.
    private static func primaryModel(_ events: [PricedUsageEvent]) -> String {
        Dictionary(grouping: events, by: { $0.event.model })
            .mapValues { $0.map(\.cost).reduce(0, +) }
            .max { $0.value < $1.value }?.key ?? ""
    }

    private static func topic(_ events: [PricedUsageEvent]) -> String {
        events.lazy.compactMap(\.event.topic).first ?? "Untitled session"
    }

    /// One row per conversation, newest first.
    static func sessions(_ events: [PricedUsageEvent]) -> [SessionInfo] {
        Dictionary(grouping: events, by: { $0.event.sessionID })
            .compactMap { id, rows -> SessionInfo? in
                let sorted = rows.sorted { $0.event.timestamp < $1.event.timestamp }
                guard let first = sorted.first, let last = sorted.last else { return nil }
                return SessionInfo(
                    id: id,
                    projectName: first.event.project ?? "Unknown",
                    topic: topic(sorted),
                    startTime: first.event.timestamp,
                    duration: last.event.timestamp.timeIntervalSince(first.event.timestamp),
                    cost: sorted.map(\.cost).reduce(0, +),
                    messageCount: sorted.count,
                    primaryModel: primaryModel(sorted)
                )
            }
            .sorted { $0.startTime > $1.startTime }
    }

    // MARK: - Timeline

    /// Stable across launches, unlike `hashValue`, so a project keeps its color.
    static func colorIndex(for name: String) -> Int {
        name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fff_ffff } % projectColorCount
    }

    /// The day's conversations with per-call detail, newest first.
    static func timeline(_ events: [PricedUsageEvent], day: Date,
                         calendar: Calendar = .current) -> [TimelineSession] {
        let dayEvents = events.filter { calendar.isDate($0.event.timestamp, inSameDayAs: day) }
        return Dictionary(grouping: dayEvents, by: { $0.event.sessionID })
            .compactMap { id, rows -> TimelineSession? in
                let sorted = rows.sorted { $0.event.timestamp < $1.event.timestamp }
                guard let first = sorted.first, let last = sorted.last else { return nil }
                let project = first.event.project ?? "Unknown"
                let sessionTopic = topic(sorted)
                return TimelineSession(
                    id: id,
                    projectName: project,
                    directoryName: project,
                    topic: sessionTopic,
                    startTime: first.event.timestamp,
                    endTime: last.event.timestamp,
                    cost: sorted.map(\.cost).reduce(0, +),
                    messageCount: sorted.count,
                    primaryModel: primaryModel(sorted),
                    messages: sorted.map { priced in
                        TimelineMessage(timestamp: priced.event.timestamp,
                                        model: priced.event.model,
                                        inputTokens: priced.event.inputTokens,
                                        outputTokens: priced.event.outputTokens,
                                        cost: priced.cost,
                                        topic: priced.event.topic ?? sessionTopic)
                    },
                    projectColor: colorIndex(for: project)
                )
            }
            .sorted { $0.startTime > $1.startTime }
    }
}

// MARK: - Topic text

enum TopicText {
    private static let maxLength = 120

    /// Starts of text the CLI injects into the user turn rather than the user typing it.
    private static let injectedPrefixes = ["<", "# AGENTS.md", "# Files mentioned by the user"]

    /// A prompt trimmed to one line, or nil when it is empty or is injected
    /// context (Codex wraps environment and skill blocks in XML tags and
    /// prepends AGENTS.md instructions).
    static func clean(_ text: String?) -> String? {
        guard let text else { return nil }
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
        guard !line.isEmpty, !injectedPrefixes.contains(where: line.hasPrefix) else { return nil }
        return line.count > maxLength ? String(line.prefix(maxLength)) + "…" : line
    }
}
