// OpenAISpend.swift
// Spend per OpenAI API key, read from the organization Costs API
// (`GET /v1/organization/costs`, daily buckets grouped by `api_key_id`) with an
// Admin key (`sk-admin-...`). Key names come from each project's key list.
//
// The result reuses APISpend's model and aggregation, so the API tab renders
// OpenAI exactly like Anthropic.

import Foundation

enum OpenAISpend {

    static let baseURL = "https://api.openai.com"
    static let adminKeyPrefix = "sk-admin-"
    /// 30 closed days plus today, in one page (the API allows up to 180 buckets).
    static let bucketLimit = APISpend.historyDays + 1
    static let listLimit = 100

    // MARK: Requests

    static func request(path: String, query: [URLQueryItem], adminKey: String) -> URLRequest? {
        guard var components = URLComponents(string: baseURL + path) else { return nil }
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue("Bearer \(adminKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("ClaudeGod/\(UpdateChecker.currentVersion)", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Daily cost per key from 30 UTC days ago through today (today's bucket is partial).
    static func costQuery(now: Date, page: String?) -> [URLQueryItem] {
        let todayStart = APISpend.startOfUTCDay(now)
        let start = APISpend.utcCalendar.date(byAdding: .day, value: -APISpend.historyDays, to: todayStart) ?? todayStart
        return [
            URLQueryItem(name: "start_time", value: String(Int(start.timeIntervalSince1970))),
            URLQueryItem(name: "bucket_width", value: "1d"),
            URLQueryItem(name: "group_by", value: "api_key_id"),
            URLQueryItem(name: "limit", value: String(bucketLimit)),
        ] + (page.map { [URLQueryItem(name: "page", value: $0)] } ?? [])
    }

    static func listQuery(after: String?, includeArchived: Bool) -> [URLQueryItem] {
        [URLQueryItem(name: "limit", value: String(listLimit))]
            + (includeArchived ? [URLQueryItem(name: "include_archived", value: "true")] : [])
            + (after.map { [URLQueryItem(name: "after", value: $0)] } ?? [])
    }

    // MARK: Decoding

    private struct CostsDTO: Decodable {
        struct Bucket: Decodable {
            struct Result: Decodable {
                struct Amount: Decodable { let value: Double? }
                let amount: Amount?
                let api_key_id: String?
            }
            let start_time: Double
            let results: [Result]?
        }
        let data: [Bucket]
        let has_more: Bool?
        let next_page: String?
    }

    private struct ListDTO<Item: Decodable>: Decodable {
        let data: [Item]
        let has_more: Bool?
        let last_id: String?
    }

    struct Project: Decodable, Equatable {
        let id: String
        let name: String?
        let status: String?
    }

    struct ProjectKey: Decodable, Equatable {
        let id: String
        let name: String?
        let redacted_value: String?
    }

    struct Page<Item> {
        let items: [Item]
        let next: String?
    }

    private struct ErrorDTO: Decodable {
        struct Inner: Decodable { let message: String? }
        let error: Inner?
    }

    /// Cost rows, amounts already in dollars (unlike Anthropic, which reports cents).
    static func decodeCostPage(_ data: Data) -> Result<Page<APISpend.CostRow>, APISpend.FetchError> {
        do {
            let dto = try JSONDecoder().decode(CostsDTO.self, from: data)
            let rows = dto.data.flatMap { bucket in
                (bucket.results ?? []).map { result in
                    APISpend.CostRow(start: Date(timeIntervalSince1970: bucket.start_time),
                                     apiKeyID: result.api_key_id,
                                     amountUSD: result.amount?.value ?? 0)
                }
            }
            return .success(Page(items: rows, next: (dto.has_more ?? false) ? dto.next_page : nil))
        } catch {
            return .failure(.decoding(error.localizedDescription))
        }
    }

    static func decodeList<Item: Decodable>(_ data: Data, as: Item.Type) -> Result<Page<Item>, APISpend.FetchError> {
        do {
            let dto = try JSONDecoder().decode(ListDTO<Item>.self, from: data)
            return .success(Page(items: dto.data, next: (dto.has_more ?? false) ? dto.last_id : nil))
        } catch {
            return .failure(.decoding(error.localizedDescription))
        }
    }

    static func errorMessage(from data: Data) -> String {
        (try? JSONDecoder().decode(ErrorDTO.self, from: data))?.error?.message
            ?? String(data: data.prefix(200), encoding: .utf8)
            ?? "unknown error"
    }

    static func classify(status: Int, data: Data) -> APISpend.FetchError? {
        switch status {
        case 200..<300: return nil
        case 401: return .unauthorized(errorMessage(from: data))
        case 403: return .forbidden(errorMessage(from: data))
        default: return .http(status, errorMessage(from: data))
        }
    }

    /// Key names for the summary: "key name · project", archived projects' keys
    /// marked archived so the row shows it.
    static func keyInfos(projects: [Project], keysByProject: [String: [ProjectKey]]) -> [APISpend.APIKeyInfo] {
        projects.flatMap { project in
            (keysByProject[project.id] ?? []).map { key in
                APISpend.APIKeyInfo(
                    id: key.id,
                    name: [key.name, project.name].compactMap { $0 }.joined(separator: " · "),
                    status: project.status == "archived" ? "archived" : "active",
                    partialKeyHint: key.redacted_value
                )
            }
        }
    }

    /// Splits today's partial bucket from the closed days and aggregates.
    static func summary(rows: [APISpend.CostRow], keys: [APISpend.APIKeyInfo], now: Date) -> APISpend.Summary {
        let todayStart = APISpend.startOfUTCDay(now)
        return APISpend.summary(
            dailyRows: rows.filter { $0.start < todayStart },
            todayRows: rows.filter { $0.start >= todayStart },
            keys: keys,
            dataRefreshedAt: nil,
            now: now
        )
    }

    // MARK: Blocking fetch (background queue)

    private static func get(_ path: String, _ query: [URLQueryItem], adminKey: String) -> Result<Data, APISpend.FetchError> {
        guard let request = request(path: path, query: query, adminKey: adminKey) else {
            return .failure(.transport("Could not build request for \(path)"))
        }
        return APISpendManager.send(request, classify: classify(status:data:))
    }

    /// Follow a cursor until the last page, capped by `APISpend.maxPages`.
    private static func allPages<Item>(_ fetch: (String?) -> Result<Page<Item>, APISpend.FetchError>)
        -> Result<[Item], APISpend.FetchError> {
        func loop(cursor: String?, acc: [Item], count: Int) -> Result<[Item], APISpend.FetchError> {
            guard count < APISpend.maxPages else { return .success(acc) }
            switch fetch(cursor) {
            case .failure(let error): return .failure(error)
            case .success(let page):
                let items = acc + page.items
                guard let next = page.next else { return .success(items) }
                return loop(cursor: next, acc: items, count: count + 1)
            }
        }
        return loop(cursor: nil, acc: [], count: 0)
    }

    static func fetchSummary(adminKey: String, now: Date) -> Result<APISpend.Summary, APISpend.FetchError> {
        let rows = allPages { page in
            get("/v1/organization/costs", costQuery(now: now, page: page), adminKey: adminKey)
                .flatMap(decodeCostPage)
        }

        // Key names are cosmetic: fall back to ID suffixes if listing fails.
        let projects = allPages { after in
            get("/v1/organization/projects", listQuery(after: after, includeArchived: true), adminKey: adminKey)
                .flatMap { decodeList($0, as: Project.self) }
        }
        let keys: [APISpend.APIKeyInfo]
        switch projects {
        case .failure(let error):
            Log.warn("OpenAISpend: could not list projects (\(error.localizedDescription)); showing IDs")
            keys = []
        case .success(let list):
            let keysByProject = Dictionary(uniqueKeysWithValues: list.map { project in
                let projectKeys = allPages { after in
                    get("/v1/organization/projects/\(project.id)/api_keys",
                        listQuery(after: after, includeArchived: false), adminKey: adminKey)
                        .flatMap { decodeList($0, as: ProjectKey.self) }
                }
                if case .failure(let error) = projectKeys {
                    Log.warn("OpenAISpend: could not list keys of \(project.id): \(error.localizedDescription)")
                }
                return (project.id, (try? projectKeys.get()) ?? [])
            })
            keys = keyInfos(projects: list, keysByProject: keysByProject)
        }

        return rows.map { summary(rows: $0, keys: keys, now: now) }
    }
}

extension SpendBackend {
    static let openAI = SpendBackend(
        provider: .openai,
        vendorName: "OpenAI",
        keyPrefix: OpenAISpend.adminKeyPrefix,
        keyPlaceholder: "sk-admin-…",
        invalidKeyHint: "That isn't an OpenAI Admin key — those start with \(OpenAISpend.adminKeyPrefix). Project keys (sk-proj-…) and ChatGPT sign-ins won't work here.",
        keyStore: .openAI,
        latencyNote: "Today's figure is partial and recent usage can take a while to appear.",
        guideSteps: [
            SpendGuideStep(
                id: 1,
                title: "Be an organization owner",
                detail: "Only owners of the OpenAI organization can create Admin keys. Otherwise ask an owner to create one for you.",
                link: nil
            ),
            SpendGuideStep(
                id: 2,
                title: "Create an Admin key",
                detail: "Platform → Settings → Organization → Admin keys → Create. It starts with sk-admin-. Project keys (sk-proj-…) can't read organization costs.",
                link: ("Open Admin keys", "https://platform.openai.com/settings/organization/admin-keys")
            ),
            SpendGuideStep(
                id: 3,
                title: "Paste it into Settings",
                detail: "Settings → API key spend → OpenAI. Spend is grouped by API key; key names come from each project.",
                link: nil
            ),
        ],
        fetchSummary: OpenAISpend.fetchSummary
    )
}
