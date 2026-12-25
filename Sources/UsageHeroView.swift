// UsageHeroView.swift
// Usage tab: one hero ring for the quota that matters most right now,
// everything else as calm grouped rows underneath.

import SwiftUI

struct UsageHeroView: View {
    @ObservedObject var manager: UsageManager

    var body: some View {
        let hero = Self.heroQuota(quotas: manager.quotas, extra: manager.extraUsageQuota)
        let others = Self.secondaryQuotas(quotas: manager.quotas, hero: hero)

        VStack(alignment: .leading, spacing: 14) {
            if let hero {
                heroSection(hero)
            }

            if manager.isSessionActive && manager.activeSessionCost > 0 {
                liveSessionRow
            }

            if !others.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader(title: "Limits")
                    InsetGroup {
                        ForEach(Array(others.enumerated()), id: \.element.id) { index, quota in
                            if index > 0 { GroupDivider() }
                            QuotaRow(quota: quota)
                        }
                    }
                }
            }

            if let extra = manager.extraUsage {
                extraUsageSection(extra, isHero: hero?.label == manager.extraUsageQuota?.label)
            }

            overviewSection
        }
    }

    // MARK: - Pure selection logic

    /// The quota shown in the ring: the 5-hour session when present (it's the one that
    /// blocks you first), otherwise the fullest quota, otherwise the extra-usage budget.
    static func heroQuota(quotas: [UsageQuota], extra: UsageQuota?) -> UsageQuota? {
        quotas.first { $0.label.hasPrefix("Session") }
            ?? quotas.max { $0.utilization < $1.utilization }
            ?? extra
    }

    /// Every quota except the hero, fullest first so the risky ones sit on top.
    static func secondaryQuotas(quotas: [UsageQuota], hero: UsageQuota?) -> [UsageQuota] {
        quotas
            .filter { $0.id != hero?.id }
            .sorted { $0.utilization > $1.utilization }
    }

    // MARK: - Hero

    private func heroSection(_ quota: UsageQuota) -> some View {
        VStack(spacing: 12) {
            QuotaRing(quota: quota)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(quota.label), \(Int(quota.utilization)) percent used")

            if let insight {
                HStack(spacing: 6) {
                    Image(systemName: insight.icon)
                        .shFont(11, weight: .medium)
                    Text(insight.text)
                        .shFont(11, weight: .medium)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundColor(insight.tint)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(PillOutline(color: insight.tint.opacity(0.35)))
                .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private struct Insight {
        let icon: String
        let text: String
        let tint: Color
    }

    /// At most one hint under the ring — the most actionable one wins.
    private var insight: Insight? {
        if let prediction = manager.burnRatePrediction {
            return Insight(icon: "gauge.with.needle", text: "Limit in \(prediction) at this pace", tint: Theme.warning)
        }
        if let tip = manager.modelAdvisorTip {
            return Insight(icon: "lightbulb", text: tip, tint: Theme.inkTertiary)
        }
        return nil
    }

    // MARK: - Live session

    private var liveSessionRow: some View {
        InsetGroup {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.positive)
                    .frame(width: 6, height: 6)
                    .shGlow(Theme.positive.opacity(0.8), radius: 3)
                    .frame(width: 16)
                Text("Live session")
                    .shFont(12)
                Spacer()
                Text("\(manager.activeSessionMessages) msgs")
                    .shFont(11, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                Text(Format.cost(manager.activeSessionCost))
                    .shFont(12, weight: .medium, design: .monospaced)
                    .foregroundColor(Theme.positive)
                    .contentTransition(.numericText())
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Extra usage

    @ViewBuilder
    private func extraUsageSection(_ extra: ExtraUsageData, isHero: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(
                title: "Extra usage",
                trailing: extra.utilization == nil ? (extra.isEnabled ? "On" : "Off") : nil
            )
            InsetGroup {
                if let util = extra.utilization, !isHero {
                    HStack(spacing: 8) {
                        UsageBar(fraction: util / 100, tint: UsageLevel(utilization: util).tint, height: 5)
                        Text(Format.utilization(util))
                            .shFont(12, weight: .medium, design: .monospaced)
                            .foregroundColor(UsageLevel(utilization: util).tint)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Extra usage, \(Int(util)) percent used")
                    GroupDivider()
                }
                if let burndown = manager.extraUsageBurndown {
                    ExtraUsageBurndownChart(summary: burndown)
                        .padding(.vertical, 8)
                    GroupDivider()
                }
                InfoRow(
                    icon: "creditcard",
                    title: "Spent this month",
                    value: extra.usedFormatted + (extra.currency.map { " \($0)" } ?? "")
                )
                GroupDivider()
                InfoRow(icon: "dollarsign.circle", title: "Monthly limit", value: extra.limitFormatted)
            }
        }
    }

    // MARK: - Overview

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Overview")
            InsetGroup {
                InfoRow(icon: "clock", title: "Next reset", value: manager.timeUntilReset)
                GroupDivider()
                InfoRow(
                    icon: manager.isPeakHours ? "sun.max.fill" : "moon.stars.fill",
                    title: manager.isPeakHours ? "Peak hours" : "Off-peak",
                    value: manager.peakTransitionDescription,
                    iconTint: manager.isPeakHours ? Theme.warning : Theme.accent
                )
                .help("Peak hours: \(UsageManager.peakHoursDescription) (US Pacific)")
                if let forecast = manager.monthlyForecast {
                    GroupDivider()
                    InfoRow(
                        icon: "chart.line.uptrend.xyaxis",
                        title: "Projected this month",
                        value: Format.cost(forecast.projected)
                    )
                }
            }
        }
    }
}

// MARK: - Quota ring

/// The hero ring of one limit: percentage, name and reset time, each kept on one
/// line. The ring has a fixed size, so text that is too wide shrinks to fit.
struct QuotaRing: View {
    let quota: UsageQuota

    private static let minimumTextScale: CGFloat = 0.6

    var body: some View {
        UsageRing(fraction: quota.utilization / 100, tint: quota.level.tint) {
            VStack(spacing: 2) {
                Text(Format.utilization(quota.utilization))
                    .shDisplay(40)
                    .foregroundColor(quota.level == .good ? Theme.ink : quota.level.tint)
                    .contentTransition(.numericText())
                Text(quota.label)
                    .shMeta()
                if let resetsAt = quota.resetsAt, resetsAt.timeIntervalSinceNow > 0 {
                    Text("resets \(Format.relativeReset(resetsAt))")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                        // The ring is narrower at the height of this line.
                        .padding(.horizontal, 8)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(Self.minimumTextScale)
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Quota row

/// One secondary limit: icon, name, reset time, mini bar, percentage.
private struct QuotaRow: View {
    let quota: UsageQuota

    private static let barWidth: CGFloat = 64

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: quota.icon)
                .shFont(11, weight: .medium)
                .foregroundColor(Theme.inkTertiary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(quota.label)
                    .shFont(12)
                    .lineLimit(1)
                if let resetsAt = quota.resetsAt, resetsAt.timeIntervalSinceNow > 0 {
                    Text("Resets \(Format.relativeReset(resetsAt))")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
            }
            Spacer(minLength: 8)
            UsageBar(fraction: quota.utilization / 100, tint: quota.level.tint)
                .frame(width: Self.barWidth)
            Text(Format.utilization(quota.utilization))
                .shFont(12, weight: .medium, design: .monospaced)
                .foregroundColor(quota.level == .good ? Theme.ink : quota.level.tint)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quota.label), \(Int(quota.utilization)) percent used")
    }
}
