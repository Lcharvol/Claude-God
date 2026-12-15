// APISpend.swift
// Spend per API key, read with an organization Admin key. The model, the
// Keychain store and the manager are shared by every vendor; each vendor is a
// SpendBackend (Anthropic here, OpenAI in OpenAISpend.swift).
//
// Anthropic: the Usage and Cost Analytics API (`/v1/organizations/analytics/cost`)
// with an Admin API key (`sk-ant-admin...`). The OAuth token the rest of the app
// uses only sees the claude.ai plan; API key spend lives in the Console
// organization and needs an admin credential.

import Foundation
import Security

// MARK: - Pure model + parsing

enum APISpend {

    static let baseURL = "https://api.anthropic.com"
    static let apiVersion = "2026-10-21"
    static let analyticsBeta = "analytics-usage-cost-2026-08-24"
    /// The analytics API caps one request at 31 days; 30 matches the Analytics tab.
    static let historyDays = 30
    static let weekDays = 7
    static let pageLimit = 1000
    /// Guards against a cursor loop if the API ever keeps returning `has_more`.
    static let maxPages = 20
    static let adminKeyPrefix = "sk-ant-admin"

    struct APIKeyInfo: Equatable {
        let id: String
        let name: String
        let status: String
        let partialKeyHint: String?
    }

    /// One cost row: a key's spend in one bucket (or the whole range when unbucketed).
    struct CostRow: Equatable {
        let start: Date
        let apiKeyID: String?
        let amountUSD: Double
    }

    struct KeySpend: Identifiable, Equatable {
        /// `nil` = usage with no API key (Console workbench, OAuth / WIF sign-in).
        let apiKeyID: String?
        let name: String
        let status: String?
        let partialKeyHint: String?
        let today: Double
        let week: Double
        let month: Double
        /// One value per day, oldest first, `historyDays` long.
        let daily: [Double]

        var id: String { apiKeyID ?? "—no-key—" }
        var isActive: Bool { status == nil || status == "active" }
    }

    struct Summary: Equatable {
        let keys: [KeySpend]
        let dailyTotals: [Double]
        let dayLabels: [String]
        let dataRefreshedAt: Date?
        let fetchedAt: Date

        var today: Double { keys.map(\.today).reduce(0, +) }
        var week: Double { keys.map(\.week).reduce(0, +) }
        var month: Double { keys.map(\.month).reduce(0, +) }
    }

    enum FetchError: Error, LocalizedError, Equatable {
        case missingKey
        /// The pasted text isn't this vendor's Admin key; carries the explanation.
        case invalidKeyFormat(String)
        /// 401: the key is wrong, revoked or expired.
        case unauthorized(String)
        /// 403: the credential is valid but has no admin rights.
        case forbidden(String)
        /// 404 from the analytics endpoint: the organization can't use the Admin
        /// API at all — in practice an individual account that hasn't been
        /// converted to a team organization.
        /// The server message is kept so a 404 from another cause (an endpoint
        /// moved while in beta) isn't mistaken for the account-type problem.
        case adminAPIUnavailable(String)
        case http(Int, String)
        case decoding(String)
        case transport(String)

        var errorDescription: String? {
            switch self {
            case .missingKey: return "No Admin API key configured."
            case .invalidKeyFormat(let explanation): return explanation
            case .unauthorized(let msg): return "Admin key rejected (\(msg)). It may have been revoked or expired — create a new one."
            case .forbidden(let msg): return "This key has no admin rights (\(msg)). Only Admin keys created by an organization admin can read spend."
            case .adminAPIUnavailable(let msg): return "Your organization can't use the Admin API yet (HTTP 404: \(msg)). Individual Console accounts have to be converted to a team organization first."
            case .http(let code, let msg): return "HTTP \(code): \(msg)"
            case .decoding(let msg): return "Unexpected response: \(msg)"
            case .transport(let msg): return msg
            }
        }

        /// Errors the setup guide can fix (wrong key, wrong account type).
        var isSetupProblem: Bool {
            switch self {
            case .missingKey, .invalidKeyFormat, .unauthorized, .forbidden, .adminAPIUnavailable: return true
            case .http, .decoding, .transport: return false
            }
        }
    }

    // MARK: Dates

    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    static func startOfUTCDay(_ date: Date) -> Date {
        utcCalendar.startOfDay(for: date)
    }

    static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func parseDate(_ string: String?) -> Date? {
        guard let string else { return nil }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return plain.date(from: string) ?? fractional.date(from: string)
    }

    // MARK: Requests

    static func request(path: String, query: [URLQueryItem], adminKey: String) -> URLRequest? {
        guard var components = URLComponents(string: baseURL + path) else { return nil }
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(adminKey, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        request.setValue(analyticsBeta, forHTTPHeaderField: "anthropic-beta")
        request.setValue("ClaudeGod/\(UpdateChecker.currentVersion)", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Daily cost per key for the closed days of the window (`ending_at` = today's UTC midnight).
    static func dailyCostQuery(now: Date, page: String?) -> [URLQueryItem] {
        let todayStart = startOfUTCDay(now)
        let start = utcCalendar.date(byAdding: .day, value: -historyDays, to: todayStart) ?? todayStart
        return [
            URLQueryItem(name: "starting_at", value: iso8601(start)),
            URLQueryItem(name: "ending_at", value: iso8601(todayStart)),
            URLQueryItem(name: "time_bucket_width", value: "1d"),
            URLQueryItem(name: "group_by[]", value: "api_key_id"),
            URLQueryItem(name: "order_by", value: "time"),
            URLQueryItem(name: "order", value: "asc"),
            URLQueryItem(name: "limit", value: String(pageLimit)),
        ] + (page.map { [URLQueryItem(name: "page", value: $0)] } ?? [])
    }

    /// Unbucketed queries round both bounds down to the hour, so during the first
    /// hour of the UTC day the "today" range collapses to zero length. There is
    /// nothing to report yet, so the request is skipped instead of risking an error.
    static func hasClosedHourToday(now: Date) -> Bool {
        now.timeIntervalSince(startOfUTCDay(now)) >= 3600
    }

    /// Today so far, unbucketed (rounds down to the hour).
    static func todayCostQuery(now: Date, page: String?) -> [URLQueryItem] {
        [
            URLQueryItem(name: "starting_at", value: iso8601(startOfUTCDay(now))),
            URLQueryItem(name: "ending_at", value: iso8601(now)),
            URLQueryItem(name: "group_by[]", value: "api_key_id"),
            URLQueryItem(name: "limit", value: String(pageLimit)),
        ] + (page.map { [URLQueryItem(name: "page", value: $0)] } ?? [])
    }

    static func apiKeysQuery(afterID: String?) -> [URLQueryItem] {
        [URLQueryItem(name: "limit", value: String(pageLimit))]
            + (afterID.map { [URLQueryItem(name: "after_id", value: $0)] } ?? [])
    }

    // MARK: Decoding

    struct CostPage {
        let rows: [CostRow]
        let nextPage: String?
        let dataRefreshedAt: Date?
    }

    struct KeysPage {
        let keys: [APIKeyInfo]
        let nextAfterID: String?
    }

    private struct CostResponseDTO: Decodable {
        struct Row: Decodable {
            struct Group: Decodable { let api_key_id: String? }
            struct Cost: Decodable { let amount: String? }
            let starting_at: String
            let group: Group?
            let cost: Cost?
        }
        let data: [Row]
        let has_more: Bool?
        let next_page: String?
        let data_refreshed_at: String?
    }

    private struct KeysResponseDTO: Decodable {
        struct Key: Decodable {
            let id: String
            let name: String?
            let status: String?
            let partial_key_hint: String?
        }
        let data: [Key]
        let has_more: Bool?
        let last_id: String?
    }

    private struct ErrorDTO: Decodable {
        struct Inner: Decodable { let message: String? }
        let error: Inner?
    }

    /// Amounts are decimal strings in cents (`"41280.000000"` = $412.80).
    static func dollars(fromCents string: String?) -> Double {
        (string.flatMap(Double.init) ?? 0) / 100
    }

    static func decodeCostPage(_ data: Data) -> Result<CostPage, FetchError> {
        do {
            let dto = try JSONDecoder().decode(CostResponseDTO.self, from: data)
            let rows = dto.data.compactMap { row -> CostRow? in
                guard let start = parseDate(row.starting_at) else { return nil }
                return CostRow(start: start, apiKeyID: row.group?.api_key_id, amountUSD: dollars(fromCents: row.cost?.amount))
            }
            let next = (dto.has_more ?? false) ? dto.next_page : nil
            return .success(CostPage(rows: rows, nextPage: next, dataRefreshedAt: parseDate(dto.data_refreshed_at)))
        } catch {
            return .failure(.decoding(error.localizedDescription))
        }
    }

    static func decodeKeysPage(_ data: Data) -> Result<KeysPage, FetchError> {
        do {
            let dto = try JSONDecoder().decode(KeysResponseDTO.self, from: data)
            let keys = dto.data.map {
                APIKeyInfo(id: $0.id, name: $0.name ?? $0.id, status: $0.status ?? "unknown", partialKeyHint: $0.partial_key_hint)
            }
            let next = (dto.has_more ?? false) ? dto.last_id : nil
            return .success(KeysPage(keys: keys, nextAfterID: next))
        } catch {
            return .failure(.decoding(error.localizedDescription))
        }
    }

    static func errorMessage(from data: Data) -> String {
        (try? JSONDecoder().decode(ErrorDTO.self, from: data))?.error?.message
            ?? String(data: data.prefix(200), encoding: .utf8)
            ?? "unknown error"
    }

    static func classify(status: Int, data: Data) -> FetchError? {
        switch status {
        case 200..<300: return nil
        case 401: return .unauthorized(errorMessage(from: data))
        case 403: return .forbidden(errorMessage(from: data))
        case 404: return .adminAPIUnavailable(errorMessage(from: data))
        default: return .http(status, errorMessage(from: data))
        }
    }

    // MARK: Aggregation

    static func displayName(for id: String?, keys: [String: APIKeyInfo]) -> String {
        guard let id else { return "No API key (console, playground or sign-in)" }
        return keys[id]?.name ?? "…" + String(id.suffix(6))
    }

    static func summary(
        dailyRows: [CostRow],
        todayRows: [CostRow],
        keys: [APIKeyInfo],
        dataRefreshedAt: Date?,
        now: Date
    ) -> Summary {
        let todayStart = startOfUTCDay(now)
        let days: [Date] = (1...historyDays).reversed().compactMap {
            utcCalendar.date(byAdding: .day, value: -$0, to: todayStart)
        }
        let dayIndex = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($1, $0) })
        let weekStart = utcCalendar.date(byAdding: .day, value: -(weekDays - 1), to: todayStart) ?? todayStart
        let keysByID = Dictionary(keys.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let dailyByKey = Dictionary(grouping: dailyRows, by: { $0.apiKeyID })
        let todayByKey = Dictionary(grouping: todayRows, by: { $0.apiKeyID })
            .mapValues { $0.map(\.amountUSD).reduce(0, +) }
        let allIDs = Set(dailyByKey.keys).union(todayByKey.keys)

        let spends = allIDs.map { id -> KeySpend in
            let rows = dailyByKey[id] ?? []
            let daily = rows.reduce(into: Array(repeating: 0.0, count: days.count)) { acc, row in
                if let index = dayIndex[startOfUTCDay(row.start)] { acc[index] += row.amountUSD }
            }
            let today = todayByKey[id] ?? 0
            let closedWeek = rows.filter { $0.start >= weekStart }.map(\.amountUSD).reduce(0, +)
            let info = id.flatMap { keysByID[$0] }
            return KeySpend(
                apiKeyID: id,
                name: displayName(for: id, keys: keysByID),
                status: info?.status,
                partialKeyHint: info?.partialKeyHint,
                today: today,
                week: closedWeek + today,
                month: daily.reduce(0, +) + today,
                daily: daily
            )
        }
        .filter { $0.month > 0 }
        .sorted { $0.month > $1.month }

        let dailyTotals = days.indices.map { index in spends.map { $0.daily[index] }.reduce(0, +) }
        let labelFormatter = DateFormatter()
        labelFormatter.dateFormat = "MMM d"
        labelFormatter.timeZone = TimeZone(identifier: "UTC")

        return Summary(
            keys: spends,
            dailyTotals: dailyTotals,
            dayLabels: days.map(labelFormatter.string(from:)),
            dataRefreshedAt: dataRefreshedAt,
            fetchedAt: now
        )
    }
}

// MARK: - Keychain storage for the Admin key

struct AdminKeyStore {
    let service: String
    static let account = "default"

    /// Kept at its original service name so existing users keep their key.
    static let anthropic = AdminKeyStore(service: "com.lcharvol.claude-god.admin-api-key")
    static let openAI = AdminKeyStore(service: "com.lcharvol.claude-god.openai-admin-key")

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account,
        ]
    }

    func load() -> String? {
        let query = baseQuery.merging([
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]) { $1 }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else {
            if status != errSecItemNotFound { Log.warn("AdminKeyStore.load: Keychain status \(status)") }
            return nil
        }
        return (item as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    @discardableResult
    func save(_ key: String) -> Bool {
        let data = Data(key.utf8)
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        guard updateStatus == errSecItemNotFound else {
            Log.error("AdminKeyStore.save: update failed with status \(updateStatus)")
            return false
        }
        let addQuery = baseQuery.merging([
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus != errSecSuccess { Log.error("AdminKeyStore.save: add failed with status \(addStatus)") }
        return addStatus == errSecSuccess
    }

    func delete() {
        let status = SecItemDelete(baseQuery as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            Log.error("AdminKeyStore.delete: status \(status)")
        }
    }
}

// MARK: - Manager (side effects: network, keychain, published state)

/// One step of the "How to get an Admin key" guide.
struct SpendGuideStep: Identifiable {
    let id: Int
    let title: String
    let detail: String
    let link: (label: String, url: String)?
}

/// Everything vendor-specific about reading API spend.
struct SpendBackend {
    let provider: ProviderID
    /// "Anthropic", "OpenAI" — used in titles and help texts.
    let vendorName: String
    let keyPrefix: String
    let keyPlaceholder: String
    /// Shown when a pasted key doesn't start with `keyPrefix`.
    let invalidKeyHint: String
    let keyStore: AdminKeyStore
    /// How stale the vendor's cost data can be, shown under the numbers.
    let latencyNote: String
    let guideSteps: [SpendGuideStep]
    /// Blocking fetch, run on a background queue.
    let fetchSummary: (_ adminKey: String, _ now: Date) -> Result<APISpend.Summary, APISpend.FetchError>
}

extension SpendBackend {
    static let anthropic = SpendBackend(
        provider: .anthropic,
        vendorName: "Anthropic",
        keyPrefix: APISpend.adminKeyPrefix,
        keyPlaceholder: "sk-ant-admin…",
        invalidKeyHint: "That isn't an Admin API key — those start with \(APISpend.adminKeyPrefix). Regular API keys (sk-ant-api…) and OAuth tokens (sk-ant-oat…) won't work here.",
        keyStore: .anthropic,
        latencyNote: "It can lag up to 24 hours.",
        guideSteps: [
            SpendGuideStep(
                id: 1,
                title: "Use a team organization",
                detail: "Individual Console accounts (named like \"Your Individual Org\") can't use the Admin API. In Console → Settings → Organization, click \"Convert to team\".",
                link: ("Open Organization settings", "https://platform.claude.com/settings/organization")
            ),
            SpendGuideStep(
                id: 2,
                title: "Be an admin",
                detail: "Only members with the admin role can create Admin keys. If your company's org is managed by someone else, ask them to make you an admin or to create the key.",
                link: nil
            ),
            SpendGuideStep(
                id: 3,
                title: "Create an Admin key",
                detail: "Console → Settings → Admin keys → Create. It starts with sk-ant-admin. Regular API keys (sk-ant-api…) and OAuth tokens (sk-ant-oat…) won't work. Setting an expiry is a good idea.",
                link: ("Open Admin keys", "https://platform.claude.com/settings/admin-keys")
            ),
            SpendGuideStep(
                id: 4,
                title: "Paste it into Settings",
                detail: "Settings → API key spend. Anthropic's cost data lags 4–24 hours, so the last few hours of spend may not be in it yet.",
                link: nil
            ),
        ],
        fetchSummary: APISpendManager.fetchAnthropicSummary
    )
}

final class APISpendManager: ObservableObject {
    let backend: SpendBackend
    @Published private(set) var summary: APISpend.Summary?
    @Published private(set) var isLoading = false
    @Published private(set) var error: APISpend.FetchError?
    @Published private(set) var hasAdminKey: Bool

    /// Analytics data refreshes every few hours; refetching more often is wasted calls.
    static let staleInterval: TimeInterval = 15 * 60

    /// Bumped on every refresh / key change so a slow response can't overwrite newer state.
    private var generation = 0

    init(backend: SpendBackend = .anthropic) {
        self.backend = backend
        hasAdminKey = backend.keyStore.load() != nil
    }

    func setAdminKey(_ raw: String) -> Result<Void, APISpend.FetchError> {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.hasPrefix(backend.keyPrefix) else { return .failure(.invalidKeyFormat(backend.invalidKeyHint)) }
        guard backend.keyStore.save(key) else { return .failure(.transport("Could not save the key to the Keychain.")) }
        hasAdminKey = true
        summary = nil
        refresh()
        return .success(())
    }

    func removeAdminKey() {
        backend.keyStore.delete()
        generation += 1
        hasAdminKey = false
        summary = nil
        error = nil
        isLoading = false
    }

    func refreshIfStale() {
        guard hasAdminKey, !isLoading else { return }
        if let fetched = summary?.fetchedAt, Date().timeIntervalSince(fetched) < Self.staleInterval { return }
        refresh()
    }

    func refresh() {
        guard let adminKey = backend.keyStore.load() else {
            hasAdminKey = false
            return
        }
        generation += 1
        let token = generation
        isLoading = true
        error = nil

        let fetch = backend.fetchSummary
        let vendor = backend.vendorName
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = fetch(adminKey, Date())
            DispatchQueue.main.async {
                guard let self, token == self.generation else { return }
                switch result {
                case .success(let summary):
                    self.summary = summary
                    self.error = nil
                case .failure(let error):
                    Log.error("APISpend (\(vendor)) refresh failed: \(error.localizedDescription)")
                    self.error = error
                }
                self.isLoading = false
            }
        }
    }

    // MARK: Blocking fetch (runs on a background queue)

    static func fetchAnthropicSummary(adminKey: String, now: Date) -> Result<APISpend.Summary, APISpend.FetchError> {
        let costPath = "/v1/organizations/analytics/cost"
        let daily = fetchAllCostPages(path: costPath, adminKey: adminKey) { APISpend.dailyCostQuery(now: now, page: $0) }
        let today: Result<(rows: [APISpend.CostRow], refreshedAt: Date?), APISpend.FetchError> =
            APISpend.hasClosedHourToday(now: now)
                ? fetchAllCostPages(path: costPath, adminKey: adminKey) { APISpend.todayCostQuery(now: now, page: $0) }
                : .success((rows: [], refreshedAt: nil))

        // Key names are cosmetic: fall back to ID suffixes if listing keys fails.
        let keys: [APISpend.APIKeyInfo]
        switch fetchAllKeys(adminKey: adminKey) {
        case .success(let list): keys = list
        case .failure(let error):
            Log.warn("APISpend: could not list API keys (\(error.localizedDescription)); showing IDs")
            keys = []
        }

        return daily.flatMap { dailyResult in
            today.map { todayResult in
                APISpend.summary(
                    dailyRows: dailyResult.rows,
                    todayRows: todayResult.rows,
                    keys: keys,
                    dataRefreshedAt: todayResult.refreshedAt ?? dailyResult.refreshedAt,
                    now: now
                )
            }
        }
    }

    private static func fetchAllCostPages(
        path: String,
        adminKey: String,
        query: (String?) -> [URLQueryItem]
    ) -> Result<(rows: [APISpend.CostRow], refreshedAt: Date?), APISpend.FetchError> {
        func loop(page: String?, acc: [APISpend.CostRow], refreshedAt: Date?, count: Int)
            -> Result<(rows: [APISpend.CostRow], refreshedAt: Date?), APISpend.FetchError> {
            guard count < APISpend.maxPages else { return .success((acc, refreshedAt)) }
            let result = get(path: path, query: query(page), adminKey: adminKey).flatMap(APISpend.decodeCostPage)
            switch result {
            case .failure(let error): return .failure(error)
            case .success(let costPage):
                let rows = acc + costPage.rows
                let refreshed = refreshedAt ?? costPage.dataRefreshedAt
                guard let next = costPage.nextPage else { return .success((rows, refreshed)) }
                return loop(page: next, acc: rows, refreshedAt: refreshed, count: count + 1)
            }
        }
        return loop(page: nil, acc: [], refreshedAt: nil, count: 0)
    }

    private static func fetchAllKeys(adminKey: String) -> Result<[APISpend.APIKeyInfo], APISpend.FetchError> {
        func loop(after: String?, acc: [APISpend.APIKeyInfo], count: Int) -> Result<[APISpend.APIKeyInfo], APISpend.FetchError> {
            guard count < APISpend.maxPages else { return .success(acc) }
            let result = get(path: "/v1/organizations/api_keys", query: APISpend.apiKeysQuery(afterID: after), adminKey: adminKey)
                .flatMap(APISpend.decodeKeysPage)
            switch result {
            case .failure(let error): return .failure(error)
            case .success(let page):
                let keys = acc + page.keys
                guard let next = page.nextAfterID else { return .success(keys) }
                return loop(after: next, acc: keys, count: count + 1)
            }
        }
        return loop(after: nil, acc: [], count: 0)
    }

    /// Synchronous GET — only ever called from a background queue.
    private static func get(path: String, query: [URLQueryItem], adminKey: String) -> Result<Data, APISpend.FetchError> {
        guard let request = APISpend.request(path: path, query: query, adminKey: adminKey) else {
            return .failure(.transport("Could not build request for \(path)"))
        }
        return send(request, classify: APISpend.classify(status:data:))
    }

    /// Synchronous send through the cache-free session; `classify` maps a status
    /// and body to the vendor's errors. Only ever called from a background queue.
    static func send(_ request: URLRequest,
                     classify: @escaping (Int, Data) -> APISpend.FetchError?) -> Result<Data, APISpend.FetchError> {
        let semaphore = DispatchSemaphore(value: 0)
        var outcome: Result<Data, APISpend.FetchError> = .failure(.transport("No response"))
        NetworkSession.uncached.dataTask(with: request) { data, response, error in
            defer { semaphore.signal() }
            if let error {
                outcome = .failure(.transport(error.localizedDescription))
                return
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = data ?? Data()
            outcome = classify(status, body).map { .failure($0) } ?? .success(body)
        }.resume()
        semaphore.wait()
        return outcome
    }
}
