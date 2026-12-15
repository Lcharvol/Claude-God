// GeminiProvider.swift
// Gemini quotas and spend, read through the Gemini CLI's sign-in and logs.
//
// Credentials: ~/.gemini/oauth_creds.json (Google sign-in, `oauth-personal`).
// The app does not refresh the token itself: that would need the CLI's OAuth
// client secret. Access tokens last an hour, so the quota shows while the CLI
// has been used recently; local spend from the logs shows regardless.
//
// Quota: Code Assist's `loadCodeAssist` (for the project id and tier) then
// `retrieveUserQuota`. Not a public API. Since June 2026 Google only serves it
// to Workspace and Code Assist Standard/Enterprise accounts; personal, AI Pro
// and Ultra accounts get 403 and see local spend only.

import Foundation

struct GeminiProvider: SubscriptionProvider {
    let id = ProviderID.gemini

    static let baseURL = "https://cloudcode-pa.googleapis.com/v1internal"

    private var geminiHome: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini")
    }
    private var credentialsFile: URL { geminiHome.appendingPathComponent("oauth_creds.json") }
    private var settingsFile: URL { geminiHome.appendingPathComponent("settings.json") }
    private var tmpDir: URL { geminiHome.appendingPathComponent("tmp") }

    // MARK: - SubscriptionProvider

    func isConfigured() -> Bool {
        FileManager.default.fileExists(atPath: geminiHome.path)
    }

    func fetchSnapshot() async -> Result<ProviderSnapshot, ProviderError> {
        if let mode = Self.unsupportedAuthMode(settingsFile: settingsFile) {
            return .failure(.unsupportedAuth(mode))
        }
        switch Self.accessToken(from: credentialsFile, now: Date()) {
        case .failure(let error):
            return .failure(error)
        case .success(let token):
            let assist = await post("loadCodeAssist",
                                    body: ["metadata": ["ideType": "GEMINI_CLI", "pluginType": "GEMINI"]],
                                    token: token)
                .flatMap(Self.codeAssist(from:))
            guard case .success(let info) = assist else {
                return assist.map { _ in Self.emptySnapshot() }
            }
            let body: [String: Any] = info.projectID.map { ["project": $0] } ?? [:]
            return await post("retrieveUserQuota", body: body, token: token)
                .flatMap { Self.snapshot(from: $0, plan: info.plan, now: Date()) }
        }
    }

    func usageEvents(since date: Date) -> [UsageEvent] {
        GeminiLogParser.events(inTmpDir: tmpDir, since: date)
    }

    func cost(of event: UsageEvent) -> Double {
        ProviderPricing.gemini.price(for: event.model).cost(of: event)
    }

    private func post(_ method: String, body: [String: Any], token: String) async -> Result<Data, ProviderError> {
        guard let url = URL(string: "\(Self.baseURL):\(method)"),
              let payload = try? JSONSerialization.data(withJSONObject: body) else {
            return .failure(.network("bad request for \(method)"))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = payload
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return await ProviderHTTP.data(for: request)
    }

    private static func emptySnapshot() -> ProviderSnapshot {
        ProviderSnapshot(provider: .gemini, plan: nil, quotas: [], credits: nil, fetchedAt: Date())
    }

    // MARK: - Credentials (pure parsing)

    private struct CredentialsFile: Decodable {
        let accessToken: String?
        let expiryDate: Double?   // epoch milliseconds

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case expiryDate = "expiry_date"
        }
    }

    static func accessToken(from file: URL, now: Date) -> Result<String, ProviderError> {
        guard let data = try? Data(contentsOf: file) else { return .failure(.notSignedIn) }
        return accessToken(fromJSON: data, now: now)
    }

    static func accessToken(fromJSON data: Data, now: Date) -> Result<String, ProviderError> {
        guard let creds = try? JSONDecoder().decode(CredentialsFile.self, from: data) else {
            return .failure(.decoding("oauth_creds.json is not valid JSON"))
        }
        guard let token = creds.accessToken, !token.isEmpty else { return .failure(.notSignedIn) }
        if let expiry = creds.expiryDate, Date(timeIntervalSince1970: expiry / 1000) <= now {
            return .failure(.tokenExpired)
        }
        return .success(token)
    }

    /// The auth mode name when the CLI is set to API key or Vertex AI, which have
    /// no subscription quota; nil for Google sign-in or an unreadable settings file.
    static func unsupportedAuthMode(settingsFile: URL) -> String? {
        guard let data = try? Data(contentsOf: settingsFile),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let selected = ((json["security"] as? [String: Any])?["auth"] as? [String: Any])?["selectedType"] as? String
            ?? json["selectedAuthType"] as? String
        switch selected {
        case "gemini-api-key": return "a Gemini API key"
        case "vertex-ai": return "Vertex AI"
        default: return nil
        }
    }

    // MARK: - Code Assist responses (pure parsing)

    struct CodeAssistInfo: Equatable {
        let projectID: String?
        let plan: String?
    }

    static func codeAssist(from data: Data) -> Result<CodeAssistInfo, ProviderError> {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(.decoding("loadCodeAssist"))
        }
        let project = json["cloudaicompanionProject"]
        let projectID = (project as? String) ?? ((project as? [String: Any])?["id"] as? String)
        let paid = (json["paidTier"] as? [String: Any])?["name"] as? String
        let current = json["currentTier"] as? [String: Any]
        let plan = paid ?? (current?["name"] as? String) ?? (current?["id"] as? String)
        let ineligible = (json["ineligibleTiers"] as? [[String: Any]] ?? [])
            .contains { ($0["reasonCode"] as? String) == "UNSUPPORTED_CLIENT" }
        if current == nil && ineligible {
            return .failure(.unsupportedAuth("a personal Google account (quota no longer exposed to the CLI)"))
        }
        return .success(CodeAssistInfo(projectID: projectID, plan: plan))
    }

    private struct QuotaResponse: Decodable {
        let buckets: [Bucket]?
    }

    private struct Bucket: Decodable {
        let remainingFraction: Double?
        let resetTime: String?
        let modelId: String?
        let tokenType: String?
    }

    /// One quota per model: the bucket with the least left, as percent used.
    static func snapshot(from data: Data, plan: String?, now: Date) -> Result<ProviderSnapshot, ProviderError> {
        guard let response = try? JSONDecoder().decode(QuotaResponse.self, from: data) else {
            return .failure(.decoding("retrieveUserQuota"))
        }
        let buckets = (response.buckets ?? []).filter { $0.remainingFraction != nil }
        let tightest = Dictionary(grouping: buckets, by: { $0.modelId ?? "all models" })
            .compactMapValues { $0.min { ($0.remainingFraction ?? 1) < ($1.remainingFraction ?? 1) } }
        let quotas = tightest
            .sorted { $0.key < $1.key }
            .map { model, bucket in
                UsageQuota(
                    label: displayName(ofModel: model),
                    icon: model.contains("flash") ? "bolt.fill" : "star.fill",
                    utilization: min(max((1 - (bucket.remainingFraction ?? 1)) * 100, 0), 100),
                    resetsAt: bucket.resetTime.flatMap(ProviderDates.parse)
                )
            }
        return .success(ProviderSnapshot(provider: .gemini, plan: plan, quotas: quotas,
                                         credits: nil, fetchedAt: now))
    }

    /// "gemini-2.5-pro" → "2.5 Pro".
    static func displayName(ofModel model: String) -> String {
        model.replacingOccurrences(of: "gemini-", with: "")
            .split(separator: "-")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

// MARK: - Logs

/// Reads Gemini CLI chat recordings under ~/.gemini/tmp/<project>/chats/.
/// Current CLIs append JSONL records (a message is re-appended under the same
/// `id` when it changes, so the last copy wins); older ones wrote one JSON
/// document with a `messages` array. Model replies carry `model` and
/// `tokens { input, output, cached, thoughts }`, where `input` includes `cached`.
enum GeminiLogParser {

    static let maxFileSize = 100 * 1024 * 1024

    struct Message: Decodable {
        let id: String?
        let type: String?
        let timestamp: String?
        let model: String?
        let tokens: Tokens?
        let content: String?

        enum CodingKeys: String, CodingKey { case id, type, timestamp, model, tokens, content }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeIfPresent(String.self, forKey: .id)
            type = try c.decodeIfPresent(String.self, forKey: .type)
            timestamp = try c.decodeIfPresent(String.self, forKey: .timestamp)
            model = try c.decodeIfPresent(String.self, forKey: .model)
            tokens = try? c.decodeIfPresent(Tokens.self, forKey: .tokens)
            // User content is a string in most versions, a parts array in some.
            content = try? c.decodeIfPresent(String.self, forKey: .content)
        }
    }

    struct Tokens: Decodable {
        let input: Int?
        let output: Int?
        let cached: Int?
        let thoughts: Int?
    }

    private struct Conversation: Decodable {
        let messages: [Message]?
    }

    /// Events of one chat file's text. Pure: no I/O.
    static func events(inText text: String, isJSONL: Bool, project: String?,
                       projectPath: String? = nil,
                       sessionID: String = "gemini") -> [UsageEvent] {
        let decoder = JSONDecoder()
        let messages: [Message]
        if isJSONL {
            var lines: [Message] = []
            text.enumerateLines { line, _ in
                guard line.contains("\"tokens\"") || line.contains("\"user\""),
                      let data = line.data(using: .utf8),
                      let message = try? decoder.decode(Message.self, from: data) else { return }
                lines.append(message)
            }
            messages = lines
        } else {
            messages = text.data(using: .utf8)
                .flatMap { try? decoder.decode(Conversation.self, from: $0) }?.messages ?? []
        }
        let latestByID = messages.enumerated().reduce(into: [String: (Int, Message)]()) { acc, item in
            acc[item.element.id ?? "#\(item.offset)"] = (item.offset, item.element)
        }
        let ordered = latestByID.values.sorted { $0.0 < $1.0 }.map(\.1)
        let topic = ordered.first { $0.type == "user" }.flatMap { TopicText.clean($0.content) }
        return ordered
            .compactMap { message in
                guard message.type == "gemini",
                      let tokens = message.tokens,
                      let timestamp = message.timestamp.flatMap(ProviderDates.parse) else { return nil }
                let output = (tokens.output ?? 0) + (tokens.thoughts ?? 0)
                guard (tokens.input ?? 0) + output > 0 else { return nil }
                return UsageEvent(timestamp: timestamp,
                                  model: message.model ?? "gemini",
                                  project: project,
                                  projectPath: projectPath,
                                  sessionID: sessionID,
                                  topic: topic,
                                  inputTokens: tokens.input ?? 0,
                                  cachedInputTokens: tokens.cached ?? 0,
                                  outputTokens: output,
                                  // The chats don't record the auth mode, and the current setting
                                  // may not be the one they ran under: count them as the plan's.
                                  billedVia: nil)
            }
    }

    /// Field names that hold a slug when projects are stored as objects.
    private static let slugFields = ["id", "slug", "projectId", "shortId", "name", "hash"]

    /// Slug → absolute project path from ~/.gemini/tmp/projects.json. The file's
    /// layout isn't documented, so both shapes are accepted at any depth: a map
    /// between paths and slugs (either direction), or objects holding one
    /// absolute path next to a slug field.
    static func projectPaths(fromJSON data: Data) -> [String: String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        func pairs(in value: Any) -> [(slug: String, path: String)] {
            if let dict = value as? [String: Any] {
                let strings = dict.compactMapValues { $0 as? String }
                let pathValues = strings.filter { $0.value.hasPrefix("/") }
                let objectPair: [(slug: String, path: String)] = pathValues.count == 1
                    ? slugFields.compactMap { strings[$0] }.prefix(1).compactMap { slug in
                        pathValues.first.map { (slug: slug, path: $0.value) }
                    }
                    : []
                let mapPairs: [(slug: String, path: String)] = objectPair.isEmpty
                    ? strings.compactMap { key, other in
                        if key.hasPrefix("/") && !other.hasPrefix("/") { return (slug: other, path: key) }
                        if other.hasPrefix("/") && !key.hasPrefix("/") { return (slug: key, path: other) }
                        return nil
                    }
                    : []
                return objectPair + mapPairs + dict.values.flatMap(pairs(in:))
            }
            if let array = value as? [Any] { return array.flatMap(pairs(in:)) }
            return []
        }
        return Dictionary(pairs(in: json).map { ($0.slug, $0.path) }, uniquingKeysWith: { first, _ in first })
    }

    static func events(inTmpDir tmpDir: URL, since date: Date) -> [UsageEvent] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let projects = (try? fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: nil)) ?? []
        let pathsBySlug = (try? Data(contentsOf: tmpDir.appendingPathComponent("projects.json")))
            .map(projectPaths(fromJSON:)) ?? [:]
        return projects.flatMap { projectDir -> [UsageEvent] in
            let slug = projectDir.lastPathComponent
            let path = pathsBySlug[slug]
            let chats = projectDir.appendingPathComponent("chats")
            let files = (try? fm.contentsOfDirectory(at: chats, includingPropertiesForKeys: keys)) ?? []
            return files.filter { url in
                guard ["json", "jsonl"].contains(url.pathExtension),
                      let values = try? url.resourceValues(forKeys: Set(keys)),
                      let modified = values.contentModificationDate, modified >= date else { return false }
                return (values.fileSize ?? 0) <= maxFileSize
            }.flatMap { url -> [UsageEvent] in
                do {
                    let text = try String(contentsOf: url, encoding: .utf8)
                    return events(inText: text, isJSONL: url.pathExtension == "jsonl",
                                  project: path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? slug,
                                  projectPath: path,
                                  sessionID: url.deletingPathExtension().lastPathComponent)
                        .filter { $0.timestamp >= date }
                } catch {
                    Log.warn("Could not read Gemini chat \(url.lastPathComponent): \(error.localizedDescription)")
                    return []
                }
            }
        }
    }
}
