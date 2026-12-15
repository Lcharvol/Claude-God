// ProvidersManager.swift
// Live state for the non-Anthropic subscriptions (ChatGPT via Codex CLI,
// Gemini via Gemini CLI): which ones are enabled, their latest quota
// snapshot, their local spend, and their last error. Anthropic keeps its own
// richer pipeline in UsageManager; this object only adds the others beside it.

import Foundation
import Combine

/// What the UI shows for one provider.
struct ProviderState {
    var snapshot: ProviderSnapshot?
    var localUsage: LocalUsageSummary = .empty
    /// The last 30 days of priced calls from the CLI logs, newest last; the
    /// Timeline tab slices days out of it without rescanning files.
    var events: [PricedUsageEvent] = []
    /// Analytics derived from `events`, cached so views don't recompute it.
    var analytics: ProviderAnalytics = .empty
    var error: ProviderError?
    var isLoading = false
    var isConfigured = false

    static let initial = ProviderState()
}

final class ProvidersManager: ObservableObject {

    private static let enabledKey = "enabledProviders"
    private static let staleAfter: TimeInterval = 120
    private static let localWindowDays = 30
    private static let defaultRateLimitBackoff: TimeInterval = 300

    let providers: [SubscriptionProvider]

    @Published private(set) var states: [ProviderID: ProviderState]

    /// Providers the user wants tracked. Anthropic is always on; the others
    /// default to on and simply stay hidden while their CLI is absent.
    @Published var enabled: Set<ProviderID> {
        didSet {
            UserDefaults.standard.set(enabled.map(\.rawValue), forKey: Self.enabledKey)
            refreshAll()
        }
    }

    private var rateLimitedUntil: [ProviderID: Date] = [:]
    private var lastRefresh: [ProviderID: Date] = [:]
    private var tasks: [ProviderID: Task<Void, Never>] = [:]

    init(providers: [SubscriptionProvider] = [CodexProvider(), GeminiProvider()]) {
        self.providers = providers
        self.states = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, ProviderState.initial) })
        let saved = UserDefaults.standard.stringArray(forKey: Self.enabledKey)
        self.enabled = saved.map { Set($0.compactMap(ProviderID.init(rawValue:))) }
            ?? Set(ProviderID.allCases)
    }

    // MARK: - Derived

    func state(for id: ProviderID) -> ProviderState { states[id] ?? .initial }

    /// Providers that are enabled and whose CLI is set up — the ones worth a tab.
    var activeProviders: [ProviderID] {
        providers.map(\.id).filter { enabled.contains($0) && state(for: $0).isConfigured }
    }

    /// Every quota of the active providers, labels prefixed with the provider tag
    /// so they can sit next to Claude's in alerts and the menu bar.
    var taggedQuotas: [UsageQuota] {
        activeProviders.flatMap { id in
            (state(for: id).snapshot?.quotas ?? []).map { Self.tagged($0, with: id) }
        }
    }

    static func tagged(_ quota: UsageQuota, with provider: ProviderID) -> UsageQuota {
        UsageQuota(label: "\(provider.shortTag) · \(quota.label)",
                   icon: quota.icon,
                   utilization: quota.utilization,
                   resetsAt: quota.resetsAt)
    }

    // MARK: - Refresh

    /// Refresh every enabled provider. `force` ignores staleness and rate-limit backoff.
    func refreshAll(force: Bool = false) {
        providers.filter { enabled.contains($0.id) }.forEach { refresh($0, force: force) }
    }

    func refreshIfStale() { refreshAll(force: false) }

    private func refresh(_ provider: SubscriptionProvider, force: Bool) {
        let id = provider.id
        let now = Date()
        if !force {
            if let until = rateLimitedUntil[id], now < until { return }
            if let last = lastRefresh[id], now.timeIntervalSince(last) < Self.staleAfter { return }
        }
        guard tasks[id] == nil else { return }

        update(id) { $0.isLoading = true }
        tasks[id] = Task.detached(priority: .utility) { [weak self] in
            let configured = provider.isConfigured()
            let since = Calendar.current.date(byAdding: .day, value: -Self.localWindowDays, to: Date()) ?? Date()
            let events = configured
                ? provider.usageEvents(since: since)
                    .map { PricedUsageEvent(event: $0, cost: provider.cost(of: $0)) }
                    .sorted { $0.event.timestamp < $1.event.timestamp }
                : []
            let local = LocalData(events: events,
                                  summary: LocalUsageSummary.summarize(events),
                                  analytics: ProviderAnalytics.make(from: events))
            let result: Result<ProviderSnapshot, ProviderError> = configured
                ? await provider.fetchSnapshot()
                : .failure(.notInstalled)
            await self?.apply(result, local: local, configured: configured, for: id)
        }
    }

    @MainActor
    private func apply(_ result: Result<ProviderSnapshot, ProviderError>,
                       local: LocalData,
                       configured: Bool,
                       for id: ProviderID) {
        tasks[id] = nil
        lastRefresh[id] = Date()
        update(id) { state in
            state.isLoading = false
            state.isConfigured = configured
            state.localUsage = local.summary
            state.events = local.events
            state.analytics = local.analytics
            switch result {
            case .success(let snapshot):
                state.snapshot = snapshot
                state.error = nil
            case .failure(let error):
                // Keep the last good snapshot on screen; just surface the error.
                state.error = error
            }
        }
        switch result {
        case .success(let snapshot):
            rateLimitedUntil[id] = nil
            Log.info("\(id.displayName): \(snapshot.quotas.count) quotas, plan=\(snapshot.plan ?? "?")")
        case .failure(.rateLimited(let retryAfter)):
            rateLimitedUntil[id] = Date().addingTimeInterval(retryAfter ?? Self.defaultRateLimitBackoff)
            Log.warn("\(id.displayName): rate limited")
        case .failure(let error) where error.isAbsence:
            break
        case .failure(let error):
            Log.warn("\(id.displayName): \(error.message)")
        }
    }

    /// Everything read from the CLI logs in one refresh.
    private struct LocalData {
        let events: [PricedUsageEvent]
        let summary: LocalUsageSummary
        let analytics: ProviderAnalytics
    }

    private func update(_ id: ProviderID, _ change: (inout ProviderState) -> Void) {
        var state = states[id] ?? .initial
        change(&state)
        states[id] = state
    }
}
