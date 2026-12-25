// SessionAnalyzer.swift
// Parse les fichiers JSONL de Claude Code pour calculer l'utilisation et les coûts

import Foundation

// MARK: - UserDefaults keys (centralized)

enum UDKey {
    static let refreshInterval = "refreshInterval"
    static let notificationsEnabled = "notificationsEnabled"
    static let notificationThreshold = "notificationThreshold"
    static let launchAtLogin = "launchAtLogin"
    static let compactMode = "compactMode"
    static let textScale = "textScale"
    static let menuBarDisplayMode = "menuBarDisplayMode"
    static let dailyBudget = "dailyBudget"
    static let dailyRange = "dailyRange"
    static let projectBudgets = "projectBudgets"
    static let customAlertRules = "customAlertRules"
    static let sessionAnnotations = "sessionAnnotations"
    static let accounts = "accounts"
    static let activeAccountIndex = "activeAccountIndex"
    static let notifiedThresholds = "notifiedThresholds"
    static let autoReconnect = "autoReconnect"
    static let windowHeight = "windowHeight"
    static let ringStatLabels = "ringStatLabels"
    static let exportUsageJSON = "exportUsageJSON"
    static let statuslineInstalled = "statuslineInstalled"
    static let coloredMenuBar = "coloredMenuBar"
    static let extraUsageHistory = "extraUsageHistory"
}

// MARK: - Logging

enum Log {
    static func info(_ msg: String) { print("[ClaudeGod] \(msg)") }
    static func warn(_ msg: String) { print("[ClaudeGod] ⚠ \(msg)") }
    static func error(_ msg: String) { print("[ClaudeGod] ✗ \(msg)") }
}

// MARK: - Pricing ($/token)

enum ModelPricing {
    struct Price {
        let input: Double
        let output: Double
        let cacheRead: Double

        /// Takes $/MTok, as published.
        init(input: Double, output: Double, cacheRead: Double) {
            self.input = input / 1_000_000
            self.output = output / 1_000_000
            self.cacheRead = cacheRead / 1_000_000
        }

        // Cache writes cost the same multiple of the input price on every model.
        var cacheWrite5m: Double { input * 1.25 }
        var cacheWrite1h: Double { input * 2 }
    }

    /// Pricing as of December 2026, https://platform.claude.com/docs/en/about-claude/pricing
    /// The first name found in the model string wins, so a version comes before its family.
    private static let prices: [(name: String, price: Price)] = [
        ("fable-5-2", Price(input: 8, output: 40, cacheRead: 0.20)),
        ("fable-5-1", Price(input: 10, output: 50, cacheRead: 0.25)),
        ("fable", Price(input: 10, output: 50, cacheRead: 1)),
        ("mythos-5-2", Price(input: 8, output: 40, cacheRead: 0.20)),
        ("mythos-5-1", Price(input: 10, output: 50, cacheRead: 0.25)),
        ("mythos", Price(input: 10, output: 50, cacheRead: 1)),
        ("opus-5-6", Price(input: 4, output: 20, cacheRead: 0.20)),
        ("opus-5-5", Price(input: 4, output: 20, cacheRead: 0.20)),
        ("opus-4-1", Price(input: 15, output: 75, cacheRead: 1.50)),
        ("opus-4-2025", Price(input: 15, output: 75, cacheRead: 1.50)), // claude-opus-4-20250514
        ("opus", Price(input: 5, output: 25, cacheRead: 0.50)), // 5, 4.8, 4.7, 4.6 and 4.5
        ("sonnet-5-6", Price(input: 2, output: 10, cacheRead: 0.10)),
        ("sonnet-5-5", Price(input: 2, output: 10, cacheRead: 0.10)),
        ("sonnet-5", Price(input: 2, output: 10, cacheRead: 0.20)),
        ("sonnet", Price(input: 3, output: 15, cacheRead: 0.30)),
        ("haiku-5-5", Price(input: 0.10, output: 0.50, cacheRead: 0.01)),
        ("haiku", Price(input: 1, output: 5, cacheRead: 0.10)),
    ]

    /// Haiku 5.5 charges more for a request whose prompt, cache included, is over 100K tokens.
    private static let longPromptHaiku = Price(input: 0.50, output: 2.50, cacheRead: 0.05)

    static func price(for model: String, promptTokens: Int = 0) -> Price {
        let m = model.lowercased().replacingOccurrences(of: ".", with: "-")
        guard let match = prices.first(where: { m.contains($0.name) }) else {
            Log.warn("Unknown model '\(model)' — using Sonnet pricing as fallback")
            return Price(input: 3, output: 15, cacheRead: 0.30)
        }
        return match.name == "haiku-5-5" && promptTokens > 100_000 ? longPromptHaiku : match.price
    }
}

// MARK: - JSONL Codable models

private struct JSONLEntry: Decodable {
    let type: String?
    let timestamp: String?
    let requestId: String?
    let message: JSONLMessage?

    /// Identity of the API response this line belongs to. Claude Code writes one
    /// line per content block, each repeating the response's full `usage`, so
    /// lines sharing this key must be counted once. Nil when the log predates IDs.
    var responseKey: String? {
        guard message?.id != nil || requestId != nil else { return nil }
        return "\(message?.id ?? ""):\(requestId ?? "")"
    }
}

private struct JSONLMessage: Decodable {
    let id: String?
    let role: String?
    let model: String?
    let usage: JSONLUsage?
    let content: JSONLContent?
}

/// Handles content as either a plain string or an array of content blocks
private enum JSONLContent: Decodable {
    case text(String)
    case blocks([JSONLContentBlock])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .text(str)
        } else if let blocks = try? container.decode([JSONLContentBlock].self) {
            self = .blocks(blocks)
        } else {
            self = .text("")
        }
    }

    var text: String {
        switch self {
        case .text(let s): return s
        case .blocks(let blocks):
            return blocks.first(where: { $0.type == "text" })?.text ?? ""
        }
    }
}

private struct JSONLContentBlock: Decodable {
    let type: String?
    let text: String?
}

private struct JSONLUsage: Decodable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cacheCreationInputTokens: Int?
    let cacheReadInputTokens: Int?
    let cacheCreation: CacheCreation?

    struct CacheCreation: Decodable {
        let oneHour: Int?

        enum CodingKeys: String, CodingKey {
            case oneHour = "ephemeral_1h_input_tokens"
        }
    }

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheCreationInputTokens = "cache_creation_input_tokens"
        case cacheReadInputTokens = "cache_read_input_tokens"
        case cacheCreation = "cache_creation"
    }

    /// What this response costs at API prices.
    func cost(on model: String) -> Double {
        let input = inputTokens ?? 0
        let cacheWrite = cacheCreationInputTokens ?? 0
        let cacheRead = cacheReadInputTokens ?? 0
        // Logs that don't say how long a cache write lasts count as 5 minutes.
        let oneHour = min(cacheCreation?.oneHour ?? 0, cacheWrite)
        let price = ModelPricing.price(for: model, promptTokens: input + cacheWrite + cacheRead)
        return Double(input) * price.input
            + Double(outputTokens ?? 0) * price.output
            + Double(cacheWrite - oneHour) * price.cacheWrite5m
            + Double(oneHour) * price.cacheWrite1h
            + Double(cacheRead) * price.cacheRead
    }
}

// MARK: - Data models

struct TokenUsage {
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheCreationTokens: Int = 0
    var cacheReadTokens: Int = 0

    var totalTokens: Int { inputTokens + outputTokens + cacheCreationTokens + cacheReadTokens }

    mutating func add(_ other: TokenUsage) {
        inputTokens += other.inputTokens
        outputTokens += other.outputTokens
        cacheCreationTokens += other.cacheCreationTokens
        cacheReadTokens += other.cacheReadTokens
    }
}

struct ModelUsage: Identifiable {
    let id = UUID()
    let model: String
    var tokens: TokenUsage
    var cost: Double

    var shortName: String {
        let m = model.lowercased()
        if m.contains("opus") { return "Opus" }
        if m.contains("sonnet") { return "Sonnet" }
        if m.contains("haiku") { return "Haiku" }
        return model
    }
}

struct DailyUsage: Identifiable {
    let id = UUID()
    let date: Date
    var tokens: TokenUsage
    var cost: Double
    var messageCount: Int

    var dateLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        return SessionAnalyzer.dayLabelFormatter.string(from: date)
    }
}

struct ProjectUsage: Identifiable {
    let id = UUID()
    let projectName: String
    let directoryName: String
    var totalCost: Double
    var totalMessages: Int
    var sessionCount: Int
}

struct SessionInfo: Identifiable {
    let id: String  // stable ID based on file name
    let projectName: String
    let topic: String
    let startTime: Date
    let duration: TimeInterval
    let cost: Double
    let messageCount: Int
    let primaryModel: String

    var durationLabel: String {
        let minutes = Int(duration) / 60
        if minutes < 1 { return "<1m" }
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        let mins = minutes % 60
        return "\(hours)h \(mins)m"
    }

    var timeLabel: String {
        SessionAnalyzer.timeLabelFormatter.string(from: startTime)
    }
}

struct HeatmapDay: Identifiable {
    let id = UUID()
    let date: Date
    let cost: Double
    let messageCount: Int

    /// Intensity 0-4 (GitHub-style)
    func intensity(maxCost: Double) -> Int {
        guard maxCost > 0 else { return 0 }
        let ratio = cost / maxCost
        if ratio == 0 { return 0 }
        if ratio < 0.25 { return 1 }
        if ratio < 0.5 { return 2 }
        if ratio < 0.75 { return 3 }
        return 4
    }
}

struct EfficiencyMetrics {
    var costPerMessage: Double = 0
    var avgTokensPerSession: Int = 0
    var cacheHitRate: Double = 0 // percentage
    var costPerMessageTrend: Double = 0 // positive = increasing

    static let empty = EfficiencyMetrics()
}

struct WeekComparison {
    var thisWeekCost: Double = 0
    var lastWeekCost: Double = 0
    var thisWeekMessages: Int = 0
    var lastWeekMessages: Int = 0

    var costDelta: Double { thisWeekCost - lastWeekCost }
    var costDeltaPercent: Double {
        guard lastWeekCost > 0 else { return thisWeekCost > 0 ? 100 : 0 }
        return (costDelta / lastWeekCost) * 100
    }
    var messageDelta: Int { thisWeekMessages - lastWeekMessages }
}

struct UsageStats {
    var totalCost: Double = 0
    var totalTokens: TokenUsage = TokenUsage()
    var totalMessages: Int = 0
    var sessionCount: Int = 0
    var byModel: [ModelUsage] = []
    var daily: [DailyUsage] = []
    var byProject: [ProjectUsage] = []

    /// Models aggregated by short name (Opus, Sonnet, Haiku)
    var aggregatedModels: [ModelUsage] {
        var groups: [String: (tokens: TokenUsage, cost: Double, model: String)] = [:]
        for m in byModel {
            let key = m.shortName
            var existing = groups[key] ?? (tokens: TokenUsage(), cost: 0, model: m.model)
            existing.tokens.add(m.tokens)
            existing.cost += m.cost
            groups[key] = existing
        }
        return groups.map { ModelUsage(model: $0.value.model, tokens: $0.value.tokens, cost: $0.value.cost) }
            .sorted { $0.cost > $1.cost }
    }

    /// Derive a sub-period from the full analysis (avoids re-scanning files)
    func filtered(since: Date) -> UsageStats {
        let sinceDay = Calendar.current.startOfDay(for: since)
        let filteredDaily = daily.filter { $0.date >= sinceDay }
        return UsageStats(
            totalCost: filteredDaily.reduce(0) { $0 + $1.cost },
            totalTokens: filteredDaily.reduce(into: TokenUsage()) { $0.add($1.tokens) },
            totalMessages: filteredDaily.reduce(0) { $0 + $1.messageCount },
            sessionCount: 0,
            byModel: [],
            daily: filteredDaily,
            byProject: []
        )
    }

    /// Generate heatmap data for last N days
    func heatmap(days: Int = 90) -> [HeatmapDay] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let dailyMap = Dictionary(uniqueKeysWithValues: daily.map { (cal.startOfDay(for: $0.date), $0) })

        return (0..<days).reversed().compactMap { offset in
            guard let date = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            if let day = dailyMap[date] {
                return HeatmapDay(date: date, cost: day.cost, messageCount: day.messageCount)
            }
            return HeatmapDay(date: date, cost: 0, messageCount: 0)
        }
    }

    /// Week-over-week comparison
    var weekComparison: WeekComparison {
        let cal = Calendar.current
        let now = Date()
        guard let thisWeekStart = cal.date(byAdding: .day, value: -7, to: now),
              let lastWeekStart = cal.date(byAdding: .day, value: -14, to: now)
        else { return WeekComparison() }

        let thisStart = cal.startOfDay(for: thisWeekStart)
        let lastStart = cal.startOfDay(for: lastWeekStart)

        let thisWeek = daily.filter { cal.startOfDay(for: $0.date) >= thisStart }
        let lastWeek = daily.filter {
            let d = cal.startOfDay(for: $0.date)
            return d >= lastStart && d < thisStart
        }

        return WeekComparison(
            thisWeekCost: thisWeek.map(\.cost).reduce(0, +),
            lastWeekCost: lastWeek.map(\.cost).reduce(0, +),
            thisWeekMessages: thisWeek.map(\.messageCount).reduce(0, +),
            lastWeekMessages: lastWeek.map(\.messageCount).reduce(0, +)
        )
    }

    /// Efficiency metrics
    func efficiency(sessionCount: Int) -> EfficiencyMetrics {
        guard totalMessages > 0 else { return .empty }
        let costPerMsg = totalCost / Double(totalMessages)
        let avgTokens = sessionCount > 0 ? totalTokens.totalTokens / sessionCount : 0
        let totalRead = totalTokens.cacheReadTokens
        let totalCreated = totalTokens.cacheCreationTokens
        let cacheHit = (totalRead + totalCreated) > 0
            ? Double(totalRead) / Double(totalRead + totalCreated) * 100
            : 0

        // Trend: compare first half vs second half (need ≥10 days for meaningful signal)
        var trend: Double = 0
        if daily.count >= 10 {
            let sorted = daily.sorted { $0.date < $1.date }
            let mid = sorted.count / 2
            let firstHalf = sorted[0..<mid]
            let secondHalf = sorted[mid...]
            let firstMsgs = firstHalf.reduce(0) { $0 + $1.messageCount }
            let secondMsgs = secondHalf.reduce(0) { $0 + $1.messageCount }
            let firstCost = firstHalf.reduce(0.0) { $0 + $1.cost }
            let secondCost = secondHalf.reduce(0.0) { $0 + $1.cost }
            let firstCPM = firstMsgs > 0 ? firstCost / Double(firstMsgs) : 0
            let secondCPM = secondMsgs > 0 ? secondCost / Double(secondMsgs) : 0
            trend = secondCPM - firstCPM
        }

        return EfficiencyMetrics(
            costPerMessage: costPerMsg,
            avgTokensPerSession: avgTokens,
            cacheHitRate: cacheHit,
            costPerMessageTrend: trend
        )
    }
}

// MARK: - Analyzer

class SessionAnalyzer {

    // Static formatters (avoid recreating per call)
    static let dayLabelFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()

    static let timeLabelFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let isoFormatterNoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let jsonDecoder: JSONDecoder = {
        JSONDecoder()
    }()

    // Computed so switching accounts re-points every consumer at the active
    // account's transcripts.
    static var projectsDir: URL { ActiveAccount.dataDir.appendingPathComponent("projects") }

    /// Max JSONL file size to load into memory (300 MB)
    private static let maxFileSize: UInt64 = 300 * 1024 * 1024

    /// True the first time a response key is seen, recording it in `seen`.
    /// Lines without a key are always counted, as there is nothing to match on.
    private static func isFirstOccurrence(_ entry: JSONLEntry, in seen: inout Set<String>) -> Bool {
        guard let key = entry.responseKey else { return true }
        return seen.insert(key).inserted
    }

    /// Iterate JSONL lines from raw Data — avoids Data→String→Data roundtrip
    private static let newline = UInt8(ascii: "\n")
    static func enumerateJSONLines(in data: Data, body: (Data) -> Void) {
        var start = data.startIndex
        let end = data.endIndex
        while start < end {
            if let nlIndex = data[start..<end].firstIndex(of: newline) {
                if nlIndex > start {
                    body(data[start..<nlIndex])
                }
                start = nlIndex + 1
            } else {
                if start < end {
                    body(data[start..<end])
                }
                break
            }
        }
    }

    static func parseISO(_ string: String) -> Date? {
        isoFormatter.date(from: string) ?? isoFormatterNoFrac.date(from: string)
    }

    /// Extract user message text from a JSONL line's message dict
    static func extractUserText(from message: [String: Any]) -> String {
        if let contentStr = message["content"] as? String {
            return contentStr.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let contentArr = message["content"] as? [[String: Any]],
           let first = contentArr.first(where: { $0["type"] as? String == "text" }),
           let text = first["text"] as? String {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    /// Extract a short project name from the encoded directory name
    static func projectName(from dirName: String) -> String {
        // Directory names are like: -Users-lucas-Projects-myapp
        // Try to find the last meaningful segment after "Projects-" or similar
        let name = dirName.hasPrefix("-") ? String(dirName.dropFirst()) : dirName
        if let range = name.range(of: "-Projects-", options: [.backwards, .caseInsensitive]) {
            return String(name[range.upperBound...])
        }
        if let range = name.range(of: "-projects-", options: [.backwards, .caseInsensitive]) {
            return String(name[range.upperBound...])
        }
        // Fallback: last segment (e.g. "-Users-me-Development-app" -> "app")
        return name.split(separator: "-").last.map(String.init) ?? name
    }

    /// Result of analyzeWithSessions — stats + recent sessions in a single pass
    struct AnalysisResult {
        let stats: UsageStats
        let recentSessions: [SessionInfo]
    }

    /// Analyse tous les fichiers JSONL pour une période donnée
    /// Also collects recent session info (top N by modification date) to avoid a second pass.
    static func analyzeWithSessions(since: Date, until: Date = Date(), recentLimit: Int = 15) -> AnalysisResult {
        let fm = FileManager.default
        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projectsDir, includingPropertiesForKeys: nil
        ) else {
            Log.warn("No projects directory found at \(projectsDir.path)")
            return AnalysisResult(stats: UsageStats(), recentSessions: [])
        }

        var modelAgg: [String: (tokens: TokenUsage, cost: Double)] = [:]
        var dailyAgg: [String: (date: Date, tokens: TokenUsage, cost: Double, count: Int)] = [:]
        var projectAgg: [String: (name: String, cost: Double, messages: Int, sessions: Int)] = [:]
        var totalMessages = 0
        var sessionFiles = Set<String>()
        // Shared across files: resumed sessions copy earlier responses into the new file.
        var seenResponses = Set<String>()

        // For recent sessions: collect all files with modDates, sorted later
        var allFileInfos: [(url: URL, modDate: Date, projectName: String)] = []

        let cal = Calendar.current

        for projectDir in projectDirs {
            let dirName = projectDir.lastPathComponent
            let projName = projectName(from: dirName)

            guard let files = try? fm.contentsOfDirectory(at: projectDir, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { continue }

            for file in files where file.pathExtension == "jsonl" {
                // Use resourceValues from directory listing instead of extra stat() call
                guard let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                      let modDate = values.contentModificationDate,
                      modDate >= since
                else { continue }

                // Skip files that are too large
                if let fileSize = values.fileSize, UInt64(fileSize) > maxFileSize {
                    Log.warn("Skipping oversized JSONL (\(fileSize / 1_048_576)MB): \(file.lastPathComponent)")
                    continue
                }

                // Track for recent sessions
                allFileInfos.append((url: file, modDate: modDate, projectName: projName))

                guard let data = try? Data(contentsOf: file) else { continue }

                var fileHadMatch = false
                var fileMessages = 0
                var fileCost: Double = 0

                // Direct Data split — avoids Data→String→Data roundtrip
                enumerateJSONLines(in: data) { lineData in
                    guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData) else { return }

                    guard entry.type == "assistant",
                          let message = entry.message,
                          let usage = message.usage,
                          let model = message.model,
                          model != "<synthetic>"
                    else { return }

                    guard let timestampStr = entry.timestamp,
                          let timestamp = parseISO(timestampStr)
                    else { return }

                    guard timestamp >= since, timestamp <= until,
                          isFirstOccurrence(entry, in: &seenResponses)
                    else { return }

                    let inputTokens = usage.inputTokens ?? 0
                    let outputTokens = usage.outputTokens ?? 0
                    let cacheCreation = usage.cacheCreationInputTokens ?? 0
                    let cacheRead = usage.cacheReadInputTokens ?? 0

                    let tokens = TokenUsage(
                        inputTokens: inputTokens,
                        outputTokens: outputTokens,
                        cacheCreationTokens: cacheCreation,
                        cacheReadTokens: cacheRead
                    )

                    let cost = usage.cost(on: model)

                    var existing = modelAgg[model] ?? (tokens: TokenUsage(), cost: 0)
                    existing.tokens.add(tokens)
                    existing.cost += cost
                    modelAgg[model] = existing

                    let dayKey = dayKeyFormatter.string(from: timestamp)
                    let dayStart = cal.startOfDay(for: timestamp)
                    var dayExisting = dailyAgg[dayKey] ?? (date: dayStart, tokens: TokenUsage(), cost: 0, count: 0)
                    dayExisting.tokens.add(tokens)
                    dayExisting.cost += cost
                    dayExisting.count += 1
                    dailyAgg[dayKey] = dayExisting

                    totalMessages += 1
                    fileHadMatch = true
                    fileMessages += 1
                    fileCost += cost
                }

                if fileHadMatch {
                    sessionFiles.insert(file.lastPathComponent)

                    var projExisting = projectAgg[dirName] ?? (name: projName, cost: 0, messages: 0, sessions: 0)
                    projExisting.cost += fileCost
                    projExisting.messages += fileMessages
                    projExisting.sessions += 1
                    projectAgg[dirName] = projExisting
                }
            }
        }

        let byModel = modelAgg.map { ModelUsage(model: $0.key, tokens: $0.value.tokens, cost: $0.value.cost) }
            .sorted { $0.cost > $1.cost }

        let daily = dailyAgg.values
            .map { DailyUsage(date: $0.date, tokens: $0.tokens, cost: $0.cost, messageCount: $0.count) }
            .sorted { $0.date > $1.date }

        let byProject = projectAgg.map {
            ProjectUsage(projectName: $0.value.name, directoryName: $0.key,
                         totalCost: $0.value.cost, totalMessages: $0.value.messages,
                         sessionCount: $0.value.sessions)
        }.sorted { $0.totalCost > $1.totalCost }

        var totalTokens = TokenUsage()
        for m in modelAgg.values { totalTokens.add(m.tokens) }
        let totalCost = modelAgg.values.reduce(0) { $0 + $1.cost }

        let stats = UsageStats(
            totalCost: totalCost,
            totalTokens: totalTokens,
            totalMessages: totalMessages,
            sessionCount: sessionFiles.count,
            byModel: byModel,
            daily: daily,
            byProject: byProject
        )

        // Build recent sessions from the top N files by modDate (already read during analyze)
        allFileInfos.sort { $0.modDate > $1.modDate }
        let recentFiles = allFileInfos.prefix(recentLimit)
        var sessions: [SessionInfo] = []

        for fileInfo in recentFiles {
            guard let data = try? Data(contentsOf: fileInfo.url) else { continue }

            var topic = ""
            var firstTimestamp: Date?
            var lastTimestamp: Date?
            var cost: Double = 0
            var messageCount = 0
            var modelCounts: [String: Int] = [:]
            var seenResponses = Set<String>()

            enumerateJSONLines(in: data) { lineData in
                guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData)
                else { return }

                if entry.type == "human" || entry.type == "user",
                   let content = entry.message?.content {
                    let trimmed = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && (topic.isEmpty || (trimmed.count > topic.count && topic.count < 20)) {
                        topic = String(trimmed.prefix(100))
                    }
                }

                if entry.type == "assistant",
                   let message = entry.message,
                   let usage = message.usage,
                   let model = message.model, model != "<synthetic>",
                   isFirstOccurrence(entry, in: &seenResponses) {
                    if let ts = entry.timestamp, let date = parseISO(ts) {
                        if firstTimestamp == nil { firstTimestamp = date }
                        lastTimestamp = date
                    }
                    cost += usage.cost(on: model)
                    messageCount += 1
                    modelCounts[model, default: 0] += 1
                }
            }

            guard messageCount > 0, let start = firstTimestamp else { continue }
            let end = lastTimestamp ?? start
            let primaryModel = modelCounts.max(by: { $0.value < $1.value })?.key ?? ""
            let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            let displayTopic = cleanTopic.isEmpty ? "Untitled session" : cleanTopic
            let stableID = fileInfo.url.deletingPathExtension().lastPathComponent
            sessions.append(SessionInfo(
                id: stableID,
                projectName: fileInfo.projectName,
                topic: displayTopic,
                startTime: start,
                duration: end.timeIntervalSince(start),
                cost: cost,
                messageCount: messageCount,
                primaryModel: ModelPricing.shortName(for: primaryModel)
            ))
        }

        return AnalysisResult(
            stats: stats,
            recentSessions: sessions.sorted { $0.startTime > $1.startTime }
        )
    }

    /// Recent sessions with topic, duration, cost
    static func recentSessions(limit: Int = 15) -> [SessionInfo] {
        let fm = FileManager.default
        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projectsDir, includingPropertiesForKeys: nil
        ) else { return [] }

        // Collect all JSONL files with their modification dates
        var allFiles: [(url: URL, modDate: Date, projectName: String)] = []

        for projectDir in projectDirs {
            let projName = projectName(from: projectDir.lastPathComponent)
            guard let files = try? fm.contentsOfDirectory(
                at: projectDir, includingPropertiesForKeys: [.contentModificationDateKey]
            ) else { continue }

            for file in files where file.pathExtension == "jsonl" {
                // Use resourceValues from directory listing instead of extra stat() call
                if let values = try? file.resourceValues(forKeys: [.contentModificationDateKey]),
                   let modDate = values.contentModificationDate {
                    allFiles.append((url: file, modDate: modDate, projectName: projName))
                }
            }
        }

        // Sort by most recent first, take top N
        allFiles.sort { $0.modDate > $1.modDate }
        let filesToParse = allFiles.prefix(limit)

        var sessions: [SessionInfo] = []

        for fileInfo in filesToParse {
            guard let data = try? Data(contentsOf: fileInfo.url) else { continue }

            var topic = ""
            var firstTimestamp: Date?
            var lastTimestamp: Date?
            var cost: Double = 0
            var messageCount = 0
            var modelCounts: [String: Int] = [:]
            var seenResponses = Set<String>()

            enumerateJSONLines(in: data) { lineData in
                // Single decode per line — handles both user and assistant
                guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData) else { return }

                // Extract topic from first substantial human message (>20 chars)
                if entry.type == "human" || entry.type == "user",
                   let content = entry.message?.content {
                    let trimmed = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && (topic.isEmpty || (trimmed.count > topic.count && topic.count < 20)) {
                        topic = String(trimmed.prefix(100))
                    }
                }

                // Parse assistant messages for cost
                if entry.type == "assistant",
                   let message = entry.message,
                   let usage = message.usage,
                   let model = message.model, model != "<synthetic>",
                   isFirstOccurrence(entry, in: &seenResponses) {

                    if let ts = entry.timestamp, let date = parseISO(ts) {
                        if firstTimestamp == nil { firstTimestamp = date }
                        lastTimestamp = date
                    }

                    cost += usage.cost(on: model)

                    messageCount += 1
                    modelCounts[model, default: 0] += 1
                }
            }

            guard messageCount > 0, let start = firstTimestamp else { continue }
            let end = lastTimestamp ?? start
            let primaryModel = modelCounts.max(by: { $0.value < $1.value })?.key ?? ""

            // Clean topic
            let cleanTopic = topic
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
            let displayTopic = cleanTopic.isEmpty ? "Untitled session" : cleanTopic

            let stableID = fileInfo.url.deletingPathExtension().lastPathComponent
            sessions.append(SessionInfo(
                id: stableID,
                projectName: fileInfo.projectName,
                topic: displayTopic,
                startTime: start,
                duration: end.timeIntervalSince(start),
                cost: cost,
                messageCount: messageCount,
                primaryModel: ModelPricing.shortName(for: primaryModel)
            ))
        }

        return sessions.sorted { $0.startTime > $1.startTime }
    }

    /// Compute cost for a specific JSONL file (used by active session detection)
    static func sessionCost(for fileURL: URL) -> (cost: Double, messages: Int)? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }

        var cost: Double = 0
        var messageCount = 0
        var seenResponses = Set<String>()

        enumerateJSONLines(in: data) { lineData in
            guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData),
                  entry.type == "assistant",
                  let message = entry.message,
                  let usage = message.usage,
                  let model = message.model, model != "<synthetic>",
                  isFirstOccurrence(entry, in: &seenResponses)
            else { return }

            cost += usage.cost(on: model)
            messageCount += 1
        }

        return messageCount > 0 ? (cost, messageCount) : nil
    }
}

// MARK: - Timeline data models

struct TimelineMessage: Identifiable {
    let id = UUID()
    let timestamp: Date
    let model: String
    let inputTokens: Int
    let outputTokens: Int
    let cost: Double
    let topic: String // extracted from preceding user message

    var shortModel: String { ModelPricing.shortName(for: model) }

    var timeLabel: String {
        SessionAnalyzer.timeLabelFormatter.string(from: timestamp)
    }
}

struct TimelineSession: Identifiable {
    let id: String
    let projectName: String
    let directoryName: String // encoded Claude projects dir, e.g. "-Users-me-Development-app"
    let topic: String
    let startTime: Date
    let endTime: Date
    let cost: Double
    let messageCount: Int
    let primaryModel: String
    let messages: [TimelineMessage]
    let projectColor: Int // hash-based color index

    var duration: TimeInterval { endTime.timeIntervalSince(startTime) }

    var durationLabel: String {
        let minutes = Int(duration) / 60
        if minutes < 1 { return "<1m" }
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        let mins = minutes % 60
        return "\(hours)h \(mins)m"
    }

    var timeRangeLabel: String {
        let fmt = SessionAnalyzer.timeLabelFormatter
        return "\(fmt.string(from: startTime)) → \(fmt.string(from: endTime))"
    }
}

// MARK: - Timeline parsing

extension SessionAnalyzer {

    /// Parse sessions for a specific day with per-message detail
    static func timelineSessions(for date: Date) -> [TimelineSession] {
        let fm = FileManager.default
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: date)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }

        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projectsDir, includingPropertiesForKeys: nil
        ) else { return [] }

        var sessions: [TimelineSession] = []

        for projectDir in projectDirs {
            let dirName = projectDir.lastPathComponent
            let projName = projectName(from: dirName)

            guard let files = try? fm.contentsOfDirectory(
                at: projectDir, includingPropertiesForKeys: [.contentModificationDateKey]
            ) else { continue }

            for file in files where file.pathExtension == "jsonl" {
                // Use resourceValues from directory listing instead of extra stat() call
                guard let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                      let modDate = values.contentModificationDate,
                      modDate >= dayStart
                else { continue }

                // Skip files that are too large
                if let fileSize = values.fileSize, UInt64(fileSize) > maxFileSize { continue }

                guard let data = try? Data(contentsOf: file) else { continue }

                var messages: [TimelineMessage] = []
                var lastUserText = ""
                var sessionTopic = ""
                var modelCounts: [String: Int] = [:]
                var seenResponses = Set<String>()
                var sessionHasMatchingDay = false

                enumerateJSONLines(in: data) { lineData in
                    guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData) else { return }

                    // Extract user messages for topic context
                    if entry.type == "human" || entry.type == "user",
                       let content = entry.message?.content {
                        let trimmed = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            lastUserText = String(trimmed.prefix(120))
                            if sessionTopic.isEmpty || (trimmed.count > sessionTopic.count && sessionTopic.count < 20) {
                                sessionTopic = String(trimmed.prefix(100))
                            }
                        }
                    }

                    // Parse assistant messages
                    guard entry.type == "assistant",
                          let message = entry.message,
                          let usage = message.usage,
                          let model = message.model, model != "<synthetic>",
                          let tsStr = entry.timestamp,
                          let timestamp = parseISO(tsStr),
                          (usage.outputTokens ?? 0) > 0
                    else { return }

                    // Check if this message falls within the target day
                    guard timestamp >= dayStart, timestamp < dayEnd,
                          isFirstOccurrence(entry, in: &seenResponses)
                    else { return }
                    sessionHasMatchingDay = true

                    let input = usage.inputTokens ?? 0
                    let output = usage.outputTokens ?? 0
                    let cacheCr = usage.cacheCreationInputTokens ?? 0
                    let cacheRd = usage.cacheReadInputTokens ?? 0

                    let cost = usage.cost(on: model)

                    modelCounts[model, default: 0] += 1

                    messages.append(TimelineMessage(
                        timestamp: timestamp,
                        model: model,
                        inputTokens: input + cacheCr + cacheRd,
                        outputTokens: output,
                        cost: cost,
                        topic: lastUserText
                    ))
                }

                guard sessionHasMatchingDay, !messages.isEmpty else { continue }

                let sortedMsgs = messages.sorted { $0.timestamp < $1.timestamp }
                let totalCost = sortedMsgs.reduce(0) { $0 + $1.cost }
                let primaryModel = modelCounts.max(by: { $0.value < $1.value })?.key ?? ""
                let cleanTopic = sessionTopic
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "\n", with: " ")

                // Deterministic color from project name hash
                let colorIndex = abs(projName.hashValue) % 8

                let stableID = file.deletingPathExtension().lastPathComponent

                sessions.append(TimelineSession(
                    id: stableID,
                    projectName: projName,
                    directoryName: dirName,
                    topic: cleanTopic.isEmpty ? "Untitled session" : cleanTopic,
                    startTime: sortedMsgs.first?.timestamp ?? Date(),
                    endTime: sortedMsgs.last?.timestamp ?? Date(),
                    cost: totalCost,
                    messageCount: sortedMsgs.count,
                    primaryModel: ModelPricing.shortName(for: primaryModel),
                    messages: sortedMsgs,
                    projectColor: colorIndex
                ))
            }
        }

        return sessions.sorted { $0.startTime > $1.startTime }
    }

    /// Parse ALL sessions within a date range in a single pass (avoids N×file reads)
    static func allSessions(since startDate: Date, until endDate: Date = Date()) -> [TimelineSession] {
        let fm = FileManager.default
        let cal = Calendar.current

        guard let projectDirs = try? fm.contentsOfDirectory(
            at: projectsDir, includingPropertiesForKeys: nil
        ) else { return [] }

        var sessions: [TimelineSession] = []

        for projectDir in projectDirs {
            let dirName = projectDir.lastPathComponent
            let projName = projectName(from: dirName)

            guard let files = try? fm.contentsOfDirectory(
                at: projectDir, includingPropertiesForKeys: [.contentModificationDateKey]
            ) else { continue }

            for file in files where file.pathExtension == "jsonl" {
                // Use resourceValues from directory listing instead of extra stat() call
                guard let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]) else { continue }

                if let modDate = values.contentModificationDate,
                   modDate < (cal.date(byAdding: .day, value: -1, to: startDate) ?? startDate) {
                    continue
                }

                if let fileSize = values.fileSize, UInt64(fileSize) > maxFileSize { continue }

                guard let data = try? Data(contentsOf: file) else { continue }

                var messages: [TimelineMessage] = []
                var lastUserText = ""
                var sessionTopic = ""
                var modelCounts: [String: Int] = [:]
                var seenResponses = Set<String>()

                enumerateJSONLines(in: data) { lineData in
                    guard let entry = try? jsonDecoder.decode(JSONLEntry.self, from: lineData) else { return }

                    if entry.type == "human" || entry.type == "user",
                       let content = entry.message?.content {
                        let trimmed = content.text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            lastUserText = String(trimmed.prefix(120))
                            if sessionTopic.isEmpty || (trimmed.count > sessionTopic.count && sessionTopic.count < 20) {
                                sessionTopic = String(trimmed.prefix(100))
                            }
                        }
                    }

                    guard entry.type == "assistant",
                          let message = entry.message,
                          let usage = message.usage,
                          let model = message.model, model != "<synthetic>",
                          let tsStr = entry.timestamp,
                          let timestamp = parseISO(tsStr),
                          (usage.outputTokens ?? 0) > 0
                    else { return }

                    guard timestamp >= startDate, timestamp <= endDate,
                          isFirstOccurrence(entry, in: &seenResponses)
                    else { return }

                    let input = usage.inputTokens ?? 0
                    let output = usage.outputTokens ?? 0
                    let cacheCr = usage.cacheCreationInputTokens ?? 0
                    let cacheRd = usage.cacheReadInputTokens ?? 0

                    let cost = usage.cost(on: model)

                    modelCounts[model, default: 0] += 1

                    messages.append(TimelineMessage(
                        timestamp: timestamp,
                        model: model,
                        inputTokens: input + cacheCr + cacheRd,
                        outputTokens: output,
                        cost: cost,
                        topic: lastUserText
                    ))
                }

                guard !messages.isEmpty else { continue }

                let sortedMsgs = messages.sorted { $0.timestamp < $1.timestamp }
                let totalCost = sortedMsgs.reduce(0) { $0 + $1.cost }
                let primaryModel = modelCounts.max(by: { $0.value < $1.value })?.key ?? ""
                let cleanTopic = sessionTopic
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: "\n", with: " ")
                let colorIndex = abs(projName.hashValue) % 8
                let stableID = file.deletingPathExtension().lastPathComponent

                sessions.append(TimelineSession(
                    id: stableID,
                    projectName: projName,
                    directoryName: dirName,
                    topic: cleanTopic.isEmpty ? "Untitled session" : cleanTopic,
                    startTime: sortedMsgs.first?.timestamp ?? Date(),
                    endTime: sortedMsgs.last?.timestamp ?? Date(),
                    cost: totalCost,
                    messageCount: sortedMsgs.count,
                    primaryModel: ModelPricing.shortName(for: primaryModel),
                    messages: sortedMsgs,
                    projectColor: colorIndex
                ))
            }
        }

        return sessions.sorted { $0.startTime > $1.startTime }
    }
}

// MARK: - Model short name helper

extension ModelPricing {
    static func shortName(for model: String) -> String {
        let m = model.lowercased()
        if m.contains("opus") { return "Opus" }
        if m.contains("sonnet") { return "Sonnet" }
        if m.contains("haiku") { return "Haiku" }
        return model
    }
}
