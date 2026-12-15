// ProviderUsageView.swift
// Usage screen for a non-Anthropic subscription: the fullest window as the
// hero ring, the other windows as rows, then local spend from the CLI logs.

import SwiftUI

/// Picker shown above the Usage tab once more than one provider is active.
struct ProviderPicker: View {
    let providers: [ProviderID]
    @Binding var selection: ProviderID

    var body: some View {
        SegmentedTabs(options: providers, selection: $selection) { $0.displayName }
    }
}

struct ProviderUsageView: View {
    let provider: ProviderID
    let state: ProviderState

    var body: some View {
        let quotas = state.snapshot?.quotas ?? []
        let hero = Self.heroQuota(quotas)
        let others = quotas.filter { $0.id != hero?.id }.sorted { $0.utilization > $1.utilization }

        VStack(alignment: .leading, spacing: 14) {
            if let error = state.error, !error.isAbsence {
                NoticeBanner(icon: "exclamationmark.triangle.fill", text: error.message)
            }

            if let hero {
                heroSection(hero)
            } else if state.isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 40)
            } else if state.error?.isAbsence ?? !state.isConfigured {
                MessageState(
                    icon: provider.icon,
                    title: "\(provider.cliName) not signed in",
                    message: "Run `\(provider.loginCommand)` in Terminal and sign in with your \(provider.displayName) account."
                )
            } else if state.snapshot != nil {
                MessageState(icon: "checkmark.circle", title: "No limits reported",
                             message: "\(provider.displayName) didn't report any usage window for this plan.")
            }

            if !others.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader(title: "Limits")
                    InsetGroup {
                        ForEach(Array(others.enumerated()), id: \.element.id) { index, quota in
                            if index > 0 { GroupDivider() }
                            ProviderQuotaRow(quota: quota)
                        }
                    }
                }
            }

            if let credits = state.snapshot?.credits, credits.hasCredits || credits.isUnlimited {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader(title: "Credits")
                    InsetGroup {
                        InfoRow(icon: "creditcard", title: "Balance",
                                value: credits.isUnlimited ? "Unlimited" : Format.cost(credits.balance ?? 0))
                    }
                }
            }

            if !state.localUsage.isEmpty {
                localUsageSection(state.localUsage)
            }

            if let plan = state.snapshot?.plan {
                InsetGroup {
                    InfoRow(icon: "person.crop.circle", title: "Plan", value: plan.capitalized)
                }
            }
        }
    }

    /// The fullest window: the one that blocks the user first.
    static func heroQuota(_ quotas: [UsageQuota]) -> UsageQuota? {
        quotas.max { $0.utilization < $1.utilization }
    }

    private func heroSection(_ quota: UsageQuota) -> some View {
        UsageRing(fraction: quota.utilization / 100, tint: quota.level.tint) {
            VStack(spacing: 2) {
                Text(Format.utilization(quota.utilization))
                    .shFont(32, weight: .bold, design: .rounded)
                    .foregroundColor(quota.level == .good ? .primary : quota.level.tint)
                    .contentTransition(.numericText())
                Text(quota.label)
                    .shFont(11, weight: .medium)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let resetsAt = quota.resetsAt, resetsAt.timeIntervalSinceNow > 0 {
                    Text("resets \(Format.relativeReset(resetsAt))")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(provider.displayName) \(quota.label), \(Int(quota.utilization)) percent used")
    }

    @ViewBuilder
    private func localUsageSection(_ usage: LocalUsageSummary) -> some View {
        if usage.monthTokens > 0 {
            planUsageSection(usage)
        }
        if !usage.billedElsewhere.isEmpty {
            billedElsewhereSection(usage.billedElsewhere)
        }
    }

    /// Calls that went through the subscription, priced at API rates.
    private func planUsageSection(_ usage: LocalUsageSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "API-equivalent spend", trailing: "on your \(provider.displayName) plan")
            MetricTileRow {
                MetricTile(label: "Today", value: Format.cost(usage.todayCost),
                           footnote: "\(Format.tokens(usage.todayTokens)) tokens")
                MetricTile(label: "30 days", value: Format.cost(usage.monthCost),
                           footnote: "\(Format.tokens(usage.monthTokens)) tokens")
            }
            if !usage.byModel.isEmpty {
                InsetGroup {
                    ForEach(Array(usage.byModel.prefix(5).enumerated()), id: \.element.id) { index, line in
                        if index > 0 { GroupDivider() }
                        InfoRow(icon: "cpu", title: line.model, value: Format.cost(line.cost))
                    }
                }
            }
        }
    }

    /// Calls the CLI sent through another vendor (e.g. Amazon Bedrock): that
    /// vendor bills them and they don't count against this plan's limits.
    private func billedElsewhereSection(_ routes: [LocalUsageSummary.RouteLine]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Billed elsewhere", trailing: "30 days")
            InsetGroup {
                ForEach(Array(routes.enumerated()), id: \.element.id) { index, route in
                    if index > 0 { GroupDivider() }
                    InfoRow(icon: "arrow.triangle.branch", title: "Via \(route.route)",
                            value: Format.cost(route.cost))
                }
            }
            Text(Self.billedElsewhereNote(provider: provider))
                .shFont(10)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func billedElsewhereNote(provider: ProviderID) -> String {
        "\(provider.cliName) calls sent through another provider. They don't use your "
            + "\(provider.displayName) limits, and that provider bills them. Estimated at list prices."
    }
}

private struct ProviderQuotaRow: View {
    let quota: UsageQuota

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: quota.icon)
                .shFont(11, weight: .medium)
                .foregroundColor(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(quota.label)
                    .shFont(12)
                    .lineLimit(1)
                if let resetsAt = quota.resetsAt, resetsAt.timeIntervalSinceNow > 0 {
                    Text("Resets \(Format.relativeReset(resetsAt))")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 8)
            UsageBar(fraction: quota.utilization / 100, tint: quota.level.tint)
                .frame(width: 64)
            Text(Format.utilization(quota.utilization))
                .shFont(12, weight: .semibold, design: .monospaced)
                .foregroundColor(quota.level == .good ? .primary : quota.level.tint)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quota.label), \(Int(quota.utilization)) percent used")
    }
}
