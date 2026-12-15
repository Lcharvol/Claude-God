// CodexProvider.swift
// ChatGPT subscription limits, read through the Codex CLI's sign-in.
//
// Credentials: ~/.codex/auth.json, written by `codex login`. The file is
// treated as read-only: ChatGPT refresh tokens rotate, and redeeming one here
// would sign the CLI out (`refresh_token_reused`). When the access token has
// expired the user is asked to run `codex`, which refreshes it.
//
// Limits: GET https://chatgpt.com/backend-api/wham/usage — the endpoint the
// CLI's /status uses. Not a public API; its shape may change.

import Foundation

struct CodexProvider: SubscriptionProvider {
    let id = ProviderID.openai

    static let usageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    private static let expiryMargin: TimeInterval = 60

    private var codexHome: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    }
    private var authFile: URL { codexHome.appendingPathComponent("auth.json") }
    private var sessionsDir: URL { codexHome.appendingPathComponent("sessions") }

    // MARK: - SubscriptionProvider

    func isConfigured() -> Bool {
        FileManager.default.fileExists(atPath: authFile.path)
            || FileManager.default.fileExists(atPath: sessionsDir.path)
    }

    func fetchSnapshot() async -> Result<ProviderSnapshot, ProviderError> {
        switch Self.credentials(from: authFile) {
        case .failure(let error):
            return .failure(error)
        case .success(let creds):
            if let exp = creds.expiresAt, exp.timeIntervalSinceNow < Self.expiryMargin {
                return .failure(.tokenExpired)
            }
            var request = URLRequest(url: Self.usageURL)
            request.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("ClaudeGod", forHTTPHeaderField: "User-Agent")
            if let account = creds.accountID {
                request.setValue(account, forHTTPHeaderField: "ChatGPT-Account-Id")
            }
            return await ProviderHTTP.data(for: request)
                .flatMap { Self.snapshot(from: $0, now: Date()) }
        }
    }

    func usageEvents(since date: Date) -> [UsageEvent] {
        CodexLogParser.events(inSessionsDir: sessionsDir, since: date)
    }

    func cost(of event: UsageEvent) -> Double {
        ProviderPricing.openAI.price(for: event.model).cost(of: event)
    }

    // MARK: - Credentials (pure parsing)

    struct Credentials: Equatable {
        let accessToken: String
        let accountID: String?
        let expiresAt: Date?
    }

    private struct AuthFile: Decodable {
        let apiKey: String?
        let tokens: Tokens?

        struct Tokens: Decodable {
            let accessToken: String?
            let accountID: String?
            let idToken: String?

            enum CodingKeys: String, CodingKey {
                case accessToken = "access_token"
                case accountID = "account_id"
                case idToken = "id_token"
            }
        }

        enum CodingKeys: String, CodingKey {
            case apiKey = "OPENAI_API_KEY"
            case tokens
        }
    }

    static func credentials(from file: URL) -> Result<Credentials, ProviderError> {
        guard FileManager.default.fileExists(atPath: file.path) else {
            return .failure(.notSignedIn)
        }
        do {
            return credentials(fromJSON: try Data(contentsOf: file))
        } catch {
            return .failure(.decoding("auth.json: \(error.localizedDescription)"))
        }
    }

    static func credentials(fromJSON data: Data) -> Result<Credentials, ProviderError> {
        guard let auth = try? JSONDecoder().decode(AuthFile.self, from: data) else {
            return .failure(.decoding("auth.json is not valid JSON"))
        }
        guard let token = auth.tokens?.accessToken, !token.isEmpty else {
            let hasAPIKey = !(auth.apiKey ?? "").isEmpty
            return .failure(hasAPIKey ? .unsupportedAuth("an API key") : .notSignedIn)
        }
        let accessClaims = JWT.claims(of: token)
        let idClaims = auth.tokens?.idToken.flatMap(JWT.claims(of:))
        let accountID = auth.tokens?.accountID
            ?? (idClaims.flatMap(Self.accountID(inClaims:)))
            ?? (accessClaims.flatMap(Self.accountID(inClaims:)))
        let expiry = (accessClaims?["exp"] as? Double).map(Date.init(timeIntervalSince1970:))
        return .success(Credentials(accessToken: token, accountID: accountID, expiresAt: expiry))
    }

    private static func accountID(inClaims claims: [String: Any]) -> String? {
        (claims["chatgpt_account_id"] as? String)
            ?? ((claims["https://api.openai.com/auth"] as? [String: Any])?["chatgpt_account_id"] as? String)
    }

    // MARK: - Usage response (pure parsing)

    private struct UsageResponse: Decodable {
        let planType: String?
        let rateLimit: RateLimit?
        let credits: Credits?
        let additionalRateLimits: [AdditionalLimit]?

        enum CodingKeys: String, CodingKey {
            case planType = "plan_type"
            case rateLimit = "rate_limit"
            case credits
            case additionalRateLimits = "additional_rate_limits"
        }
    }

    private struct RateLimit: Decodable {
        let primaryWindow: Window?
        let secondaryWindow: Window?

        enum CodingKeys: String, CodingKey {
            case primaryWindow = "primary_window"
            case secondaryWindow = "secondary_window"
        }
    }

    private struct Window: Decodable {
        let usedPercent: Double
        let limitWindowSeconds: Double?
        let resetAfterSeconds: Double?
        let resetAt: Double?

        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent"
            case limitWindowSeconds = "limit_window_seconds"
            case resetAfterSeconds = "reset_after_seconds"
            case resetAt = "reset_at"
        }
    }

    private struct AdditionalLimit: Decodable {
        let limitName: String?
        let rateLimit: RateLimit?

        enum CodingKeys: String, CodingKey {
            case limitName = "limit_name"
            case rateLimit = "rate_limit"
        }
    }

    private struct Credits: Decodable {
        let hasCredits: Bool?
        let unlimited: Bool?
        let balance: Double?

        enum CodingKeys: String, CodingKey {
            case hasCredits = "has_credits"
            case unlimited
            case balance
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            hasCredits = try c.decodeIfPresent(Bool.self, forKey: .hasCredits)
            unlimited = try c.decodeIfPresent(Bool.self, forKey: .unlimited)
            // The balance arrives as a number or as a decimal string.
            balance = (try? c.decodeIfPresent(Double.self, forKey: .balance))
                ?? (try? c.decodeIfPresent(String.self, forKey: .balance)).flatMap { $0.flatMap(Double.init) }
        }
    }

    static func snapshot(from data: Data, now: Date) -> Result<ProviderSnapshot, ProviderError> {
        do {
            let response = try JSONDecoder().decode(UsageResponse.self, from: data)
            let main = quotas(of: response.rateLimit, prefix: nil, now: now)
            let extra = (response.additionalRateLimits ?? []).flatMap {
                quotas(of: $0.rateLimit, prefix: $0.limitName, now: now)
            }
            let credits = response.credits.map {
                ProviderCredits(balance: $0.balance, isUnlimited: $0.unlimited ?? false,
                                hasCredits: $0.hasCredits ?? false)
            }
            return .success(ProviderSnapshot(provider: .openai, plan: response.planType,
                                             quotas: main + extra, credits: credits, fetchedAt: now))
        } catch {
            return .failure(.decoding(String(describing: error).prefix(160).description))
        }
    }

    private static func quotas(of limit: RateLimit?, prefix: String?, now: Date) -> [UsageQuota] {
        [limit?.primaryWindow, limit?.secondaryWindow].compactMap { $0 }.map { window in
            let name = windowName(seconds: window.limitWindowSeconds)
            let resetsAt = window.resetAt.map(Date.init(timeIntervalSince1970:))
                ?? window.resetAfterSeconds.map { now.addingTimeInterval($0) }
            return UsageQuota(
                label: prefix.map { "\($0) (\(name.short))" } ?? name.label,
                icon: name.icon,
                utilization: min(max(window.usedPercent, 0), 100),
                resetsAt: resetsAt
            )
        }
    }

    /// Human name of a window from its length: 5h → session, 7d → weekly.
    static func windowName(seconds: Double?) -> (label: String, short: String, icon: String) {
        guard let seconds, seconds > 0 else { return ("Limit", "limit", "gauge") }
        let hours = Int((seconds / 3600).rounded())
        switch hours {
        case ..<24: return ("Session (\(hours)h)", "\(hours)h", "bolt.fill")
        case 24..<48: return ("Daily", "1d", "sun.max")
        default:
            let days = Int((seconds / 86400).rounded())
            return days == 7 ? ("Weekly", "7d", "calendar") : ("\(days)-day", "\(days)d", "calendar")
        }
    }
}

// MARK: - JWT

enum JWT {
    /// Claims of a JWT, without verifying it — used only to read expiry and ids
    /// from a token the CLI already trusts.
    static func claims(of token: String) -> [String: Any]? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        let base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let padded = base64 + String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: padded) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}
