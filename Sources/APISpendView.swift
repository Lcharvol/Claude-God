// APISpendView.swift
// The "API" tab (spend per API key) and the Admin key card in Settings.

import SwiftUI

private enum APISpendFormat {
    static func cost(_ value: Double) -> String {
        if value >= 1000 { return String(format: "$%.0f", value) }
        if value >= 0.01 || value == 0 { return String(format: "$%.2f", value) }
        return String(format: "$%.3f", value)
    }

    static func relative(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }
}

// MARK: - Tab

/// API tab: a vendor switch (Anthropic / OpenAI / Gemini), then that vendor's spend.
struct APISpendProvidersView: View {
    @ObservedObject var manager: UsageManager
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SegmentedTabs(options: ProviderID.allCases, selection: $manager.selectedSpendProvider) {
                Self.vendorName($0)
            }
            if let spend = manager.spendManager(for: manager.selectedSpendProvider) {
                APISpendTabView(spend: spend, openSettings: openSettings)
                    .id(manager.selectedSpendProvider)
            } else {
                MessageState(
                    icon: "key.slash",
                    title: "No spend API for Gemini",
                    message: "Gemini API costs are billed through Google Cloud.\nSee them in Cloud Billing reports, or export billing\ndata to BigQuery.",
                    verticalPadding: 24
                )
            }
        }
    }

    static func vendorName(_ provider: ProviderID) -> String {
        switch provider {
        case .anthropic: return "Anthropic"
        case .openai: return "OpenAI"
        case .gemini: return "Gemini"
        }
    }
}

/// API spend for one vendor: 30-day spend as the hero, its daily trend, then spend per key.
struct APISpendTabView: View {
    @ObservedObject var spend: APISpendManager
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !spend.hasAdminKey {
                setupPrompt
            } else if let summary = spend.summary {
                if let error = spend.error { errorBanner(error) }
                content(summary)
            } else if spend.isLoading {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading API spend…")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else if let error = spend.error {
                errorBanner(error)
                if error.isSetupProblem {
                    guideGroup(isInitiallyExpanded: true)
                    HStack(spacing: 6) {
                        SHButton(label: "Replace key", icon: "key", style: .outline, action: openSettings)
                        SHButton(label: "Retry", icon: "arrow.clockwise", style: .ghost) { spend.refresh() }
                    }
                } else {
                    SHButton(label: "Retry", icon: "arrow.clockwise", style: .outline) { spend.refresh() }
                }
            }
        }
        .onAppear { spend.refreshIfStale() }
    }

    // MARK: Pure helpers

    /// Average spend per day over the days the summary covers.
    static func dailyAverage(_ summary: APISpend.Summary) -> Double {
        summary.dailyTotals.isEmpty ? 0 : summary.month / Double(summary.dailyTotals.count)
    }

    static func share(of key: APISpend.KeySpend, in summary: APISpend.Summary) -> Double {
        summary.month > 0 ? key.month / summary.month : 0
    }

    // MARK: Setup and errors

    private var setupPrompt: some View {
        VStack(spacing: 12) {
            MessageState(
                icon: "key.horizontal",
                title: "See spend per API key",
                message: "Spend per \(spend.backend.vendorName) API key comes from the\norganization's Admin API, so it needs an Admin key.",
                verticalPadding: 0
            )
            guideGroup(isInitiallyExpanded: true)
            SHButton(label: "Add Admin key", icon: "plus", style: .primary, action: openSettings)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
    }

    private func guideGroup(isInitiallyExpanded: Bool) -> some View {
        InsetGroup {
            AdminKeyGuide(steps: spend.backend.guideSteps, isInitiallyExpanded: isInitiallyExpanded)
                .padding(.vertical, 10)
        }
    }

    private func errorBanner(_ error: APISpend.FetchError) -> some View {
        NoticeBanner(icon: "exclamationmark.triangle.fill", text: error.localizedDescription, tint: Theme.warning)
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ summary: APISpend.Summary) -> some View {
        hero(summary)

        MetricTileRow {
            MetricTile(label: "Today", value: APISpendFormat.cost(summary.today), footnote: "so far")
            MetricTile(label: "7 days", value: APISpendFormat.cost(summary.week))
            MetricTile(label: "Daily average", value: APISpendFormat.cost(Self.dailyAverage(summary)))
        }

        keysSection(summary)
        footer(summary)
    }

    private func hero(_ summary: APISpend.Summary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("API spend · last 30 days")
                    .shMeta()
                Text(APISpendFormat.cost(summary.month))
                    .shDisplay(40)
                    .contentTransition(.numericText())
                Text(summary.keys.count == 1 ? "1 key with spend" : "\(summary.keys.count) keys with spend")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
            }
            .accessibilityElement(children: .combine)

            if summary.dailyTotals.contains(where: { $0 > 0 }) {
                VStack(alignment: .trailing, spacing: 4) {
                    SparklineView(data: summary.dailyTotals, labels: summary.dayLabels)
                        .frame(height: 56)
                    Text("Daily, UTC")
                        .shFont(9)
                        .foregroundColor(Theme.inkTertiary)
                }
            }
        }
        .padding(.top, 4)
    }

    private func keysSection(_ summary: APISpend.Summary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "By API key", trailing: "30 days")
            InsetGroup {
                if summary.keys.isEmpty {
                    Text("No API spend in the last 30 days.")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                } else {
                    ForEach(Array(summary.keys.enumerated()), id: \.element.id) { index, key in
                        if index > 0 { GroupDivider() }
                        APIKeySpendRow(key: key, share: Self.share(of: key, in: summary))
                    }
                }
            }
        }
    }

    private func footer(_ summary: APISpend.Summary) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(freshnessText(summary))
                .shFont(10)
                .foregroundColor(Theme.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            SHButton(
                label: spend.isLoading ? "Reloading" : "Reload",
                icon: spend.isLoading ? nil : "arrow.clockwise",
                style: .ghost,
                isLoading: spend.isLoading
            ) {
                spend.refresh()
            }
            .disabled(spend.isLoading)
            .help("Fetch cost data from the \(spend.backend.vendorName) Admin API")
        }
        .padding(.top, 2)
    }

    private func freshnessText(_ summary: APISpend.Summary) -> String {
        let vendor = spend.backend.vendorName
        let note = spend.backend.latencyNote
        if let refreshed = summary.dataRefreshedAt {
            return "\(vendor) data as of \(APISpendFormat.relative(refreshed)). \(note)"
        }
        // Vendors that don't report a refresh time: say when we fetched instead.
        return summary.keys.isEmpty
            ? "No data available yet for this range."
            : "Fetched from \(vendor) \(APISpendFormat.relative(summary.fetchedAt)). \(note)"
    }
}

/// One API key: name, hint, status, 30-day cost, share bar, and today / 7-day split.
private struct APIKeySpendRow: View {
    let key: APISpend.KeySpend
    let share: Double

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "key")
                .shFont(11, weight: .medium)
                .foregroundColor(Theme.inkTertiary)
                .frame(width: 16)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(key.name)
                        .shFont(12)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let hint = key.partialKeyHint {
                        Text(hint)
                            .shFont(10, design: .monospaced)
                            .foregroundColor(Theme.inkTertiary)
                            .lineLimit(1)
                    }
                    if !key.isActive, let status = key.status {
                        Text(status)
                            .shFont(10, weight: .medium)
                            .foregroundColor(Theme.warning)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(PillOutline(color: Theme.warning.opacity(0.35)))
                    }
                    Spacer(minLength: 4)
                    Text(APISpendFormat.cost(key.month))
                        .shFont(12, weight: .medium, design: .monospaced)
                }
                UsageBar(fraction: share, tint: Theme.accent.opacity(0.75))
                Text("Today \(APISpendFormat.cost(key.today)) · 7d \(APISpendFormat.cost(key.week)) · \(Int((share * 100).rounded()))% of total")
                    .shFont(10)
                    .foregroundColor(Theme.inkTertiary)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Settings card

struct AdminKeySettingsCard: View {
    @ObservedObject var spend: APISpendManager
    @State private var draft = ""
    @State private var validationError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "API key spend · \(spend.backend.vendorName)")
            InsetGroup {
                if spend.hasAdminKey {
                    SettingRow(title: "Admin key", subtitle: "Stored in your Keychain. Spend shows in the API tab.") {
                        HStack(spacing: 6) {
                            SHBadge(text: "Set", color: Theme.positive)
                            SHButton(label: "Remove", icon: "trash", style: .ghost) { spend.removeAdminKey() }
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Admin key")
                            .shFont(12)
                        Text("Paste an Admin API key to see spend per API key in the API tab. The app only reads cost data, and the key stays in your Keychain.")
                            .shFont(10)
                            .foregroundColor(Theme.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            SecureField(spend.backend.keyPlaceholder, text: $draft)
                                .textFieldStyle(.roundedBorder)
                                .shFont(11, design: .monospaced)
                                .onSubmit(save)
                            SHButton(label: "Save", style: .primary, action: save)
                                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if let validationError {
                            Text(validationError)
                                .shFont(11)
                                .foregroundColor(Theme.warning)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 10)
                    GroupDivider()
                    AdminKeyGuide(steps: spend.backend.guideSteps, isInitiallyExpanded: false)
                        .padding(.vertical, 10)
                }
            }
        }
    }

    private func save() {
        switch spend.setAdminKey(draft) {
        case .success:
            draft = ""
            validationError = nil
        case .failure(let error):
            validationError = error.localizedDescription
        }
    }
}

// MARK: - Setup guide

/// Step-by-step instructions for getting an Admin API key. Getting one trips
/// people up: individual Console accounts can't use the Admin API at all, and
/// the OAuth token from `ant auth login --admin` or Claude Code isn't an Admin key.
struct AdminKeyGuide: View {
    let steps: [SpendGuideStep]
    @State private var isExpanded: Bool

    init(steps: [SpendGuideStep], isInitiallyExpanded: Bool) {
        self.steps = steps
        _isExpanded = State(initialValue: isInitiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .shFont(9, weight: .medium)
                    Text("How to get an Admin key")
                        .shFont(11, weight: .medium)
                    Spacer()
                }
                .foregroundColor(Theme.ink.opacity(0.7))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                ForEach(steps) { step in
                    stepRow(step)
                }
            }
        }
    }

    private func stepRow(_ step: SpendGuideStep) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(step.id)")
                .shFont(10, weight: .medium, design: .monospaced)
                .foregroundColor(Theme.inkTertiary)
                .frame(width: 16, height: 16)
                .background(Circle().strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .shFont(11, weight: .medium)
                Text(step.detail)
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                if let link = step.link, let url = URL(string: link.url) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        HStack(spacing: 3) {
                            Text(link.label)
                            Image(systemName: "arrow.up.right")
                        }
                        .shFont(11, weight: .medium)
                        .foregroundColor(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
