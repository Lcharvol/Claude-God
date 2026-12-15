// ProviderPricing.swift
// API list prices used to turn ChatGPT and Gemini CLI token counts into an
// "API-equivalent" dollar figure. Subscriptions aren't billed per token; the
// number answers "what would this have cost on the API", like Claude's view.

import Foundation

struct TokenPrice {
    let input: Double        // $ per token, uncached input
    let cachedInput: Double  // $ per token, cache hits
    let output: Double       // $ per token, output incl. reasoning

    init(inputPerMillion: Double, cachedPerMillion: Double, outputPerMillion: Double) {
        input = inputPerMillion / 1_000_000
        cachedInput = cachedPerMillion / 1_000_000
        output = outputPerMillion / 1_000_000
    }

    /// Cost of one event. Both OpenAI and Gemini count cache hits inside the
    /// input total, so the cached part is billed at its own rate, not twice.
    func cost(of event: UsageEvent) -> Double {
        let cached = min(event.cachedInputTokens, event.inputTokens)
        return Double(event.inputTokens - cached) * input
            + Double(cached) * cachedInput
            + Double(event.outputTokens) * output
    }
}

/// Ordered (substring, price) table: the first pattern contained in the model
/// name wins, so specific names must precede the families they belong to.
struct PriceTable {
    let entries: [(pattern: String, price: TokenPrice)]
    let fallback: TokenPrice

    func price(for model: String) -> TokenPrice {
        let name = model.lowercased()
        return entries.first { name.contains($0.pattern) }?.price ?? fallback
    }
}

enum ProviderPricing {

    // OpenAI list prices (Standard tier), $/1M tokens.
    static let openAI: PriceTable = {
        let gpt5 = TokenPrice(inputPerMillion: 1.25, cachedPerMillion: 0.125, outputPerMillion: 10)
        return PriceTable(entries: [
            ("gpt-5.2", TokenPrice(inputPerMillion: 1.75, cachedPerMillion: 0.175, outputPerMillion: 14)),
            ("mini", TokenPrice(inputPerMillion: 0.25, cachedPerMillion: 0.025, outputPerMillion: 2)),
            ("nano", TokenPrice(inputPerMillion: 0.05, cachedPerMillion: 0.005, outputPerMillion: 0.4)),
            ("gpt-5", gpt5),
            ("o3", TokenPrice(inputPerMillion: 2, cachedPerMillion: 0.5, outputPerMillion: 8)),
            ("o4", TokenPrice(inputPerMillion: 1.1, cachedPerMillion: 0.275, outputPerMillion: 4.4)),
            ("gpt-4.1", TokenPrice(inputPerMillion: 2, cachedPerMillion: 0.5, outputPerMillion: 8)),
        ], fallback: gpt5)
    }()

    // Gemini API list prices (≤200K-token prompts), $/1M tokens.
    static let gemini: PriceTable = {
        let pro25 = TokenPrice(inputPerMillion: 1.25, cachedPerMillion: 0.125, outputPerMillion: 10)
        return PriceTable(entries: [
            ("gemini-3-flash", TokenPrice(inputPerMillion: 0.5, cachedPerMillion: 0.05, outputPerMillion: 3)),
            ("gemini-3", TokenPrice(inputPerMillion: 2, cachedPerMillion: 0.2, outputPerMillion: 12)),
            ("flash-lite", TokenPrice(inputPerMillion: 0.1, cachedPerMillion: 0.01, outputPerMillion: 0.4)),
            ("flash", TokenPrice(inputPerMillion: 0.3, cachedPerMillion: 0.03, outputPerMillion: 2.5)),
            ("pro", pro25),
        ], fallback: pro25)
    }()
}
