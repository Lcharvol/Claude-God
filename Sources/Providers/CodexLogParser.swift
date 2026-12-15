// CodexLogParser.swift
// Reads Codex CLI rollout logs (~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl)
// into priced UsageEvents.
//
// Token counts come from `event_msg` lines of type `token_count`, whose
// `info.total_token_usage` is cumulative for the thread. Codex re-emits that
// event when only the rate limits change, so the per-call usage is taken as
// the growth of the cumulative total rather than `last_token_usage`, which
// would count those repeats twice. The model and working directory come from
// the latest `turn_context` line before the count.
//
// Newer CLIs also write one `token_usage_record` line per model response,
// with that response's own usage; when a file has those, they are used instead.
// Rollouts older than a week get zstd-compressed (`.jsonl.zst`) and are not read.
//
// The CLI can also be pointed at another vendor (`model_provider` in
// config.toml: Amazon Bedrock, Azure, a local model…). Those calls don't count
// against the ChatGPT plan, so each event records the route from `session_meta`
// / `turn_context` and is kept out of the subscription's figures.

import Foundation

enum CodexLogParser {

    /// Files bigger than this are skipped rather than streamed into memory.
    static let maxFileSize = 200 * 1024 * 1024

    // MARK: - Line models

    private struct Line: Decodable {
        let timestamp: String?
        let type: String?
        let payload: Payload?
    }

    private struct Payload: Decodable {
        let type: String?
        let model: String?
        let modelProvider: String?
        let cwd: String?
        let info: Info?
        let usage: Usage?
        let message: String?
        let role: String?
        let content: [ContentItem]?

        enum CodingKeys: String, CodingKey {
            case type, model, cwd, info, usage, message, role, content
            case modelProvider = "model_provider"
        }
    }

    private struct ContentItem: Decodable {
        let type: String?
        let text: String?
    }

    private struct Info: Decodable {
        let totalTokenUsage: Usage?
        let lastTokenUsage: Usage?

        enum CodingKeys: String, CodingKey {
            case totalTokenUsage = "total_token_usage"
            case lastTokenUsage = "last_token_usage"
        }
    }

    struct Usage: Decodable, Equatable {
        let inputTokens: Int
        let cachedInputTokens: Int
        let outputTokens: Int

        enum CodingKeys: String, CodingKey {
            case inputTokens = "input_tokens"
            case cachedInputTokens = "cached_input_tokens"
            case outputTokens = "output_tokens"
        }

        init(inputTokens: Int, cachedInputTokens: Int, outputTokens: Int) {
            self.inputTokens = inputTokens
            self.cachedInputTokens = cachedInputTokens
            self.outputTokens = outputTokens
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            inputTokens = try c.decodeIfPresent(Int.self, forKey: .inputTokens) ?? 0
            cachedInputTokens = try c.decodeIfPresent(Int.self, forKey: .cachedInputTokens) ?? 0
            outputTokens = try c.decodeIfPresent(Int.self, forKey: .outputTokens) ?? 0
        }

        static let zero = Usage(inputTokens: 0, cachedInputTokens: 0, outputTokens: 0)

        /// Growth from `previous` to `self`; nil when the counter went backwards
        /// (a compacted or resumed thread restarts its cumulative count).
        func delta(since previous: Usage) -> Usage? {
            let d = Usage(inputTokens: inputTokens - previous.inputTokens,
                          cachedInputTokens: cachedInputTokens - previous.cachedInputTokens,
                          outputTokens: outputTokens - previous.outputTokens)
            return d.inputTokens >= 0 && d.cachedInputTokens >= 0 && d.outputTokens >= 0 ? d : nil
        }

        var isEmpty: Bool { inputTokens == 0 && outputTokens == 0 }
    }

    // MARK: - Routes

    /// Codex's built-in provider ids that bill through the ChatGPT sign-in.
    static let subscriptionProviders: Set<String> = ["openai", "chatgpt"]

    /// Display names of the providers Codex ships with or documents.
    static let providerNames: [String: String] = [
        "amazon-bedrock": "Amazon Bedrock",
        "bedrock": "Amazon Bedrock",
        "azure": "Azure OpenAI",
        "openrouter": "OpenRouter",
        "ollama": "Ollama (local)",
        "lmstudio": "LM Studio (local)",
        "oss": "Local model",
        "mistral": "Mistral",
        "gemini": "Google Gemini",
    ]

    /// Who bills a call made through `modelProvider`; nil when it is the
    /// ChatGPT route (or unknown, which is the CLI's default).
    static func billingRoute(ofProvider modelProvider: String?) -> String? {
        guard let id = modelProvider?.trimmingCharacters(in: .whitespaces).lowercased(),
              !id.isEmpty, !subscriptionProviders.contains(id) else { return nil }
        return providerNames[id] ?? modelProvider
    }

    // MARK: - Parsing

    /// Parse one rollout file's text. Pure: no I/O.
    static func events(in text: String, sessionID: String = "codex") -> [UsageEvent] {
        let decoder = JSONDecoder()
        var model = "unknown"
        var route: String?
        var project: String?
        var topic: String?
        var previousTotal = Usage.zero
        var events: [UsageEvent] = []
        var records: [UsageEvent] = []

        func event(_ usage: Usage, at timestamp: Date) -> UsageEvent {
            UsageEvent(timestamp: timestamp,
                       model: model,
                       project: project.map { URL(fileURLWithPath: $0).lastPathComponent },
                       projectPath: project,
                       sessionID: sessionID,
                       topic: topic,
                       inputTokens: usage.inputTokens,
                       cachedInputTokens: usage.cachedInputTokens,
                       outputTokens: usage.outputTokens,
                       billedVia: route)
        }

        text.enumerateLines { rawLine, _ in
            // Cheap prefilter: only two line kinds matter.
            guard rawLine.contains("\"token_count\"") || rawLine.contains("\"turn_context\"")
                    || rawLine.contains("\"session_meta\"") || rawLine.contains("\"token_usage_record\"")
                    || (topic == nil && (rawLine.contains("\"user_message\"") || rawLine.contains("\"role\":\"user\"")))
            else { return }
            guard let data = rawLine.data(using: .utf8),
                  let line = try? decoder.decode(Line.self, from: data) else { return }

            switch line.type {
            case "session_meta", "turn_context":
                if let m = line.payload?.model { model = m }
                if let provider = line.payload?.modelProvider { route = billingRoute(ofProvider: provider) }
                if let cwd = line.payload?.cwd { project = cwd }
            case "event_msg" where line.payload?.type == "user_message":
                if topic == nil { topic = TopicText.clean(line.payload?.message) }
            case "response_item" where line.payload?.type == "message" && line.payload?.role == "user":
                // Newer CLIs log the prompt only here, after injected context blocks.
                if topic == nil {
                    topic = line.payload?.content?.lazy.compactMap { TopicText.clean($0.text) }.first
                }
            case "event_msg" where line.payload?.type == "token_count":
                guard let info = line.payload?.info,
                      let timestamp = line.timestamp.flatMap(ProviderDates.parse) else { return }
                let usage: Usage?
                if let total = info.totalTokenUsage {
                    usage = total.delta(since: previousTotal) ?? info.lastTokenUsage
                    previousTotal = total
                } else {
                    usage = info.lastTokenUsage
                }
                guard let usage, !usage.isEmpty else { return }
                events.append(event(usage, at: timestamp))
            case "token_usage_record":
                guard let usage = line.payload?.usage, !usage.isEmpty,
                      let timestamp = line.timestamp.flatMap(ProviderDates.parse) else { return }
                records.append(event(usage, at: timestamp))
            default:
                break
            }
        }
        return records.isEmpty ? events : records
    }

    /// Every event in the rollout files under `sessionsDir` modified since `date`.
    static func events(inSessionsDir sessionsDir: URL, since date: Date) -> [UsageEvent] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: sessionsDir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return [] }

        let files = enumerator.compactMap { $0 as? URL }.filter { url in
            guard url.pathExtension == "jsonl",
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  let modified = values.contentModificationDate, modified >= date else { return false }
            if (values.fileSize ?? 0) > maxFileSize {
                Log.warn("Codex log \(url.lastPathComponent) is over \(maxFileSize / 1_048_576)MB — skipped")
                return false
            }
            return true
        }

        return files.flatMap { url -> [UsageEvent] in
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                return events(in: text, sessionID: url.deletingPathExtension().lastPathComponent)
                    .filter { $0.timestamp >= date }
            } catch {
                Log.warn("Could not read Codex log \(url.lastPathComponent): \(error.localizedDescription)")
                return []
            }
        }
    }
}
