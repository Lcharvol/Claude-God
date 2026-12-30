// ProviderPricing.swift
// API list prices used to turn ChatGPT and Gemini CLI token counts into an
// "API-equivalent" dollar figure. Subscriptions aren't billed per token; the
// number answers "what would this have cost on the API", like Claude's view.

import Foundation

struct TokenPrice {
    let input: Double        // $ per token, uncached input
    let cachedInput: Double  // $ per token, cache hits
    let output: Double       // $ per token, output incl. reasoning
    /// Input tokens above which the whole request costs more, if the model has
    /// such a tier. OpenAI then charges 2x for input and 1.5x for output.
    let longContextAbove: Int?

    init(inputPerMillion: Double, cachedPerMillion: Double, outputPerMillion: Double, longContextAbove: Int? = nil) {
        input = inputPerMillion / 1_000_000
        cachedInput = cachedPerMillion / 1_000_000
        output = outputPerMillion / 1_000_000
        self.longContextAbove = longContextAbove
    }

    /// Cost of one event. Both OpenAI and Gemini count cache hits inside the
    /// input total, so the cached part is billed at its own rate, not twice.
    func cost(of event: UsageEvent) -> Double {
        let cached = min(event.cachedInputTokens, event.inputTokens)
        let isLong = longContextAbove.map { event.inputTokens > $0 } ?? false
        return (Double(event.inputTokens - cached) * input + Double(cached) * cachedInput) * (isLong ? 2 : 1)
            + Double(event.outputTokens) * output * (isLong ? 1.5 : 1)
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

    // OpenAI list prices (Standard tier), $/1M tokens, read on 2026-12-26 from
    // https://developers.openai.com/api/docs/pricing
    static let openAI: PriceTable = {
        // Models with a long-context tier: requests over 272K input tokens.
        func tiered(_ input: Double, _ cached: Double, _ output: Double) -> TokenPrice {
            TokenPrice(inputPerMillion: input, cachedPerMillion: cached, outputPerMillion: output, longContextAbove: 272_000)
        }
        let gpt5 = TokenPrice(inputPerMillion: 1.25, cachedPerMillion: 0.125, outputPerMillion: 10)
        return PriceTable(entries: [
            ("gpt-6.3-astra", tiered(8, 0.4, 40)),
            ("gpt-6.2-astra", tiered(8, 0.4, 40)),
            ("gpt-6-astra", tiered(10, 1, 50)),
            ("gpt-6.2-sol", tiered(2, 0.1, 10)),
            ("gpt-6.1-sol", tiered(2, 0.1, 10)),
            ("gpt-6-sol", tiered(2, 0.2, 10)),
            ("gpt-6.1-terra", tiered(1, 0.05, 5)),
            ("gpt-6-luna", tiered(0.1, 0.01, 0.5)),
            ("gpt-5.6-sol", tiered(5, 0.5, 30)),
            ("gpt-5.6-terra", tiered(2, 0.2, 12)),
            ("gpt-5.6-luna", tiered(0.2, 0.02, 1.2)),
            ("gpt-5.5-pro", tiered(30, 30, 180)),  // no cache discount
            ("gpt-5.5", tiered(5, 0.5, 30)),
            ("gpt-5.4-mini", TokenPrice(inputPerMillion: 0.75, cachedPerMillion: 0.075, outputPerMillion: 4.5)),
            ("gpt-5.4-nano", TokenPrice(inputPerMillion: 0.2, cachedPerMillion: 0.02, outputPerMillion: 1.25)),
            ("gpt-5.4-pro", tiered(30, 30, 180)),
            ("gpt-5.4", tiered(2.5, 0.25, 15)),
            ("gpt-5.3", TokenPrice(inputPerMillion: 1.75, cachedPerMillion: 0.175, outputPerMillion: 14)),
            ("gpt-5.2-pro", TokenPrice(inputPerMillion: 21, cachedPerMillion: 21, outputPerMillion: 168)),
            ("gpt-5.2", TokenPrice(inputPerMillion: 1.75, cachedPerMillion: 0.175, outputPerMillion: 14)),
            ("o4-mini", TokenPrice(inputPerMillion: 1.1, cachedPerMillion: 0.275, outputPerMillion: 4.4)),
            ("o3-mini", TokenPrice(inputPerMillion: 1.1, cachedPerMillion: 0.55, outputPerMillion: 4.4)),
            ("gpt-4.1-mini", TokenPrice(inputPerMillion: 0.4, cachedPerMillion: 0.1, outputPerMillion: 1.6)),
            ("mini", TokenPrice(inputPerMillion: 0.25, cachedPerMillion: 0.025, outputPerMillion: 2)),
            ("nano", TokenPrice(inputPerMillion: 0.05, cachedPerMillion: 0.005, outputPerMillion: 0.4)),
            ("gpt-5", gpt5),
            ("o3", TokenPrice(inputPerMillion: 2, cachedPerMillion: 0.5, outputPerMillion: 8)),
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
