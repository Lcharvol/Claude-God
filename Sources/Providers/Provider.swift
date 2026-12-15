// Provider.swift
// The vocabulary every AI subscription provider speaks: who it is, what its
// quotas look like right now, and what its local CLI logs say about spend.
// Each provider maps its own API and log format onto these value types so the
// UI, notifications and the menu bar never need to know which vendor a number
// came from.

import SwiftUI

// MARK: - Identity

enum ProviderID: String, Codable, CaseIterable, Identifiable {
    case anthropic, openai, gemini

    var id: String { rawValue }

    /// Product name the user knows the subscription by.
    var displayName: String {
        switch self {
        case .anthropic: return "Claude"
        case .openai: return "ChatGPT"
        case .gemini: return "Gemini"
        }
    }

    /// The CLI whose credentials and logs the app reads.
    var cliName: String {
        switch self {
        case .anthropic: return "Claude Code"
        case .openai: return "Codex CLI"
        case .gemini: return "Gemini CLI"
        }
    }

    /// Command that signs the CLI in, shown when no credentials are found.
    var loginCommand: String {
        switch self {
        case .anthropic: return "claude auth login"
        case .openai: return "codex login"
        case .gemini: return "gemini"
        }
    }

    var icon: String {
        switch self {
        case .anthropic: return "c.circle"
        case .openai: return "circle.hexagongrid"
        case .gemini: return "sparkle"
        }
    }

    var tint: Color {
        switch self {
        case .anthropic: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .openai: return Color(red: 0.06, green: 0.64, blue: 0.50)
        case .gemini: return Color(red: 0.26, green: 0.52, blue: 0.96)
        }
    }

    /// Short tag prefixed to quota labels when quotas of several providers are
    /// mixed (notifications, menu bar), so "Session (5h)" stays unambiguous.
    var shortTag: String {
        switch self {
        case .anthropic: return "Claude"
        case .openai: return "GPT"
        case .gemini: return "Gemini"
        }
    }
}

// MARK: - Errors

enum ProviderError: Error, Equatable {
    case notInstalled                 // no CLI config directory at all
    case notSignedIn                  // CLI present but no usable credentials
    case tokenExpired
    case unsupportedAuth(String)      // e.g. API-key mode, which has no subscription quota
    case rateLimited(retryAfter: TimeInterval?)
    case http(Int)
    case network(String)
    case decoding(String)

    var message: String {
        switch self {
        case .notInstalled: return "CLI not found"
        case .notSignedIn: return "Not signed in"
        case .tokenExpired: return "Session expired — run the CLI once to refresh it"
        case .unsupportedAuth(let mode): return "Signed in with \(mode) — no subscription quota to show"
        case .rateLimited: return "Rate limited — retrying later"
        case .http(let code): return "Server returned HTTP \(code)"
        case .network(let detail): return "Network error: \(detail)"
        case .decoding(let detail): return "Unexpected response: \(detail)"
        }
    }

    /// Whether this error just means "the user doesn't use this provider".
    var isAbsence: Bool { self == .notInstalled || self == .notSignedIn }
}

// MARK: - Snapshot

/// Everything a provider reports about its subscription at one instant.
struct ProviderSnapshot {
    let provider: ProviderID
    let plan: String?
    let quotas: [UsageQuota]
    let credits: ProviderCredits?
    let fetchedAt: Date
}

/// Prepaid or overage balance some plans expose next to their windows.
struct ProviderCredits: Equatable {
    let balance: Double?
    let isUnlimited: Bool
    let hasCredits: Bool
}

// MARK: - Local usage (CLI logs)

/// One model call read from a CLI log, already priced.
struct UsageEvent {
    let timestamp: Date
    let model: String
    let project: String?
    /// Absolute working directory, when the log records one — ROI resolves it
    /// to a git repository.
    let projectPath: String?
    /// Conversation this call belongs to (the log file's name), for session grouping.
    let sessionID: String
    /// First user prompt of the conversation, when the log records one.
    let topic: String?
    let inputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    /// Who billed this call when it didn't go through the provider's own
    /// subscription, e.g. "Amazon Bedrock" for a Codex CLI pointed at Bedrock.
    /// nil = the subscription (or the CLI's default route).
    let billedVia: String?

    var totalTokens: Int { inputTokens + outputTokens }
    var isOnSubscription: Bool { billedVia == nil }
}

/// Spend and volume per model over a period, derived from `UsageEvent`s.
struct LocalUsageSummary {
    struct ModelLine: Identifiable {
        let model: String
        let tokens: Int
        let cost: Double
        var id: String { model }
    }

    /// Usage that went through another vendor (`UsageEvent.billedVia`), kept
    /// out of the subscription's figures because that vendor bills for it.
    struct RouteLine: Identifiable, Equatable {
        let route: String
        let tokens: Int
        let cost: Double
        var id: String { route }
    }

    let todayCost: Double
    let todayTokens: Int
    let monthCost: Double
    let monthTokens: Int
    let byModel: [ModelLine]
    /// Usage billed by other vendors, costliest first. Not in the totals above.
    let billedElsewhere: [RouteLine]
    let lastActivity: Date?

    static let empty = LocalUsageSummary(todayCost: 0, todayTokens: 0, monthCost: 0,
                                         monthTokens: 0, byModel: [], billedElsewhere: [],
                                         lastActivity: nil)

    var isEmpty: Bool { monthTokens == 0 && billedElsewhere.isEmpty }

    /// Totals per billing vendor, costliest first.
    static func routeLines(_ routed: [PricedUsageEvent]) -> [RouteLine] {
        let groups: [String: [PricedUsageEvent]] = Dictionary(grouping: routed) { $0.event.billedVia ?? "" }
        let lines: [RouteLine] = groups.map { route, rows in
            let tokens: Int = rows.map(\.event.totalTokens).reduce(0, +)
            let cost: Double = rows.map(\.cost).reduce(0, +)
            return RouteLine(route: route, tokens: tokens, cost: cost)
        }
        return lines.sorted { ($0.cost, $0.tokens) > ($1.cost, $1.tokens) }
    }

    /// Aggregate priced events: today's and the whole window's totals plus a
    /// per-model breakdown, costliest first — for the subscription only.
    /// Calls billed through another vendor are totalled per vendor instead.
    static func summarize(_ all: [PricedUsageEvent],
                          now: Date = Date(),
                          calendar: Calendar = .current) -> LocalUsageSummary {
        let priced = all.filter(\.event.isOnSubscription)
        let elsewhere = routeLines(all.filter { !$0.event.isOnSubscription })
        let todayStart = calendar.startOfDay(for: now)
        let today = priced.filter { $0.event.timestamp >= todayStart }
        let byModel = Dictionary(grouping: priced, by: { $0.event.model })
            .map { model, rows in
                ModelLine(model: model,
                          tokens: rows.map(\.event.totalTokens).reduce(0, +),
                          cost: rows.map(\.cost).reduce(0, +))
            }
            .sorted { ($0.cost, $0.tokens) > ($1.cost, $1.tokens) }
        return LocalUsageSummary(
            todayCost: today.map(\.cost).reduce(0, +),
            todayTokens: today.map(\.event.totalTokens).reduce(0, +),
            monthCost: priced.map(\.cost).reduce(0, +),
            monthTokens: priced.map(\.event.totalTokens).reduce(0, +),
            byModel: byModel,
            billedElsewhere: elsewhere,
            lastActivity: all.map(\.event.timestamp).max()
        )
    }
}

// MARK: - Provider contract

/// A subscription provider other than Anthropic (whose richer flow lives in
/// UsageManager). Implementations are stateless: credentials are re-read from
/// the CLI's files on every call so the CLI stays the single owner of them.
protocol SubscriptionProvider {
    var id: ProviderID { get }

    /// Whether the CLI looks installed and signed in, without touching the network.
    func isConfigured() -> Bool

    /// Current quotas. Runs off the main thread.
    func fetchSnapshot() async -> Result<ProviderSnapshot, ProviderError>

    /// Priced model calls since `date`, read from local CLI logs. Runs off the main thread.
    func usageEvents(since date: Date) -> [UsageEvent]

    /// Dollar cost of one event at API list prices.
    func cost(of event: UsageEvent) -> Double
}

// MARK: - Shared helpers

enum ProviderDates {
    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ string: String) -> Date? {
        fractional.date(from: string) ?? plain.date(from: string)
    }
}

enum ProviderHTTP {
    /// Send a request through the cache-free session and classify the outcome.
    static func data(for request: URLRequest) async -> Result<Data, ProviderError> {
        do {
            let (data, response) = try await NetworkSession.uncached.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(.network("no HTTP response"))
            }
            switch http.statusCode {
            case 200..<300:
                return .success(data)
            case 401, 403:
                return .failure(.tokenExpired)
            case 429:
                let retryAfter = (http.value(forHTTPHeaderField: "Retry-After")).flatMap(TimeInterval.init)
                return .failure(.rateLimited(retryAfter: retryAfter))
            default:
                return .failure(.http(http.statusCode))
            }
        } catch {
            return .failure(.network(error.localizedDescription))
        }
    }
}
