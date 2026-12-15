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

struct APISpendTabView: View {
    @ObservedObject var spend: APISpendManager
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if !spend.hasAdminKey {
                setupPrompt
            } else if let summary = spend.summary {
                if let error = spend.error { errorBanner(error) }
                content(summary)
            } else if spend.isLoading {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Loading API spend…").shFont(11).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            } else if let error = spend.error {
                errorBanner(error)
                if error.isSetupProblem {
                    SHCard { AdminKeyGuide(isInitiallyExpanded: true) }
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

    private var setupPrompt: some View {
        VStack(spacing: 10) {
            VStack(spacing: 6) {
                Image(systemName: "key.horizontal")
                    .shFont(24, weight: .medium)
                    .foregroundColor(.secondary.opacity(0.5))
                Text("See spend per API key")
                    .shFont(13, weight: .semibold)
                Text("Spend per Anthropic API key comes from the Console's\nAdmin API, so it needs an Admin API key.")
                    .shFont(11)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            SHCard { AdminKeyGuide(isInitiallyExpanded: true) }
            SHButton(label: "Add Admin key", icon: "plus", style: .primary, action: openSettings)
        }
    }

    private func errorBanner(_ error: APISpend.FetchError) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text(error.localizedDescription).shFont(11).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.08)))
    }

    @ViewBuilder
    private func content(_ summary: APISpend.Summary) -> some View {
        HStack(spacing: 6) {
            SHStatCard(label: "Today", value: APISpendFormat.cost(summary.today), sub: "so far")
            SHStatCard(label: "7 days", value: APISpendFormat.cost(summary.week))
            SHStatCard(label: "30 days", value: APISpendFormat.cost(summary.month), sub: "\(summary.keys.count) keys")
        }

        if summary.dailyTotals.contains(where: { $0 > 0 }) {
            SHCard {
                VStack(alignment: .leading, spacing: 6) {
                    SHLabel("Daily spend (UTC)")
                    SparklineView(data: summary.dailyTotals, labels: summary.dayLabels)
                        .frame(height: 50)
                }
            }
        }

        SHCard {
            VStack(alignment: .leading, spacing: 8) {
                SHLabel("By API key · 30 days")
                if summary.keys.isEmpty {
                    Text("No API spend in the last 30 days.")
                        .shFont(11).foregroundColor(.secondary)
                } else {
                    ForEach(summary.keys) { key in
                        APIKeySpendRow(key: key, share: summary.month > 0 ? key.month / summary.month : 0)
                    }
                }
            }
        }

        HStack(spacing: 6) {
            Text(freshnessText(summary))
                .shFont(11)
                .foregroundColor(.secondary)
            Spacer()
            SHButton(label: spend.isLoading ? "Refreshing" : "Refresh", icon: "arrow.clockwise", style: .ghost, isLoading: spend.isLoading) {
                spend.refresh()
            }
            .disabled(spend.isLoading)
        }
    }

    private func freshnessText(_ summary: APISpend.Summary) -> String {
        summary.dataRefreshedAt
            .map { "Anthropic data as of \(APISpendFormat.relative($0)) (lags up to 24h)" }
            ?? "No data available yet for this range"
    }
}

private struct APIKeySpendRow: View {
    let key: APISpend.KeySpend
    let share: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(key.name)
                    .shFont(11, weight: .medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let hint = key.partialKeyHint {
                    Text(hint)
                        .shFont(10, design: .monospaced)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !key.isActive, let status = key.status {
                    Text(status)
                        .shFont(10, weight: .medium)
                        .foregroundColor(.orange)
                }
                Spacer(minLength: 4)
                Text(APISpendFormat.cost(key.month))
                    .shFont(11, weight: .semibold, design: .monospaced)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.06))
                    Capsule().fill(Color.accentColor.opacity(0.7))
                        .frame(width: max(2, geo.size.width * share))
                }
            }
            .frame(height: 4)
            Text("Today \(APISpendFormat.cost(key.today)) · 7d \(APISpendFormat.cost(key.week)) · \(Int((share * 100).rounded()))%")
                .shFont(10, design: .monospaced)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Settings card

struct AdminKeySettingsCard: View {
    @ObservedObject var spend: APISpendManager
    @State private var draft = ""
    @State private var validationError: String?

    var body: some View {
        SHCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SHLabel("API key spend")
                    Spacer()
                    if spend.hasAdminKey { SHBadge(text: "Admin key set", color: .green) }
                }
                if spend.hasAdminKey {
                    HStack(spacing: 8) {
                        Text("Stored in Keychain. Spend shows in the API tab.")
                            .shFont(11).foregroundColor(.secondary)
                        Spacer()
                        SHButton(label: "Remove", icon: "trash", style: .ghost) { spend.removeAdminKey() }
                    }
                } else {
                    Text("Paste an Admin API key to see spend per API key in the API tab. The app only reads cost data; the key is stored in your Keychain.")
                        .shFont(11)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        SecureField("sk-ant-admin…", text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .shFont(11, design: .monospaced)
                            .onSubmit(save)
                        SHButton(label: "Save", style: .primary, action: save)
                            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if let validationError {
                        Text(validationError)
                            .shFont(11)
                            .foregroundColor(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    AdminKeyGuide(isInitiallyExpanded: false)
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
    @State private var isExpanded: Bool

    init(isInitiallyExpanded: Bool) {
        _isExpanded = State(initialValue: isInitiallyExpanded)
    }

    struct Step: Identifiable {
        let id: Int
        let title: String
        let detail: String
        let link: (label: String, url: String)?
    }

    static let steps: [Step] = [
        Step(
            id: 1,
            title: "Use a team organization",
            detail: "Individual Console accounts (named like \"Your Individual Org\") can't use the Admin API. In Console → Settings → Organization, click \"Convert to team\".",
            link: ("Open Organization settings", "https://platform.claude.com/settings/organization")
        ),
        Step(
            id: 2,
            title: "Be an admin",
            detail: "Only members with the admin role can create Admin keys. If your company's org is managed by someone else, ask them to make you an admin or to create the key.",
            link: nil
        ),
        Step(
            id: 3,
            title: "Create an Admin key",
            detail: "Console → Settings → Admin keys → Create. It starts with sk-ant-admin. Regular API keys (sk-ant-api…) and OAuth tokens (sk-ant-oat…) won't work. Setting an expiry is a good idea.",
            link: ("Open Admin keys", "https://platform.claude.com/settings/admin-keys")
        ),
        Step(
            id: 4,
            title: "Paste it into Settings",
            detail: "Settings → API key spend. Anthropic's cost data lags 4–24 hours, so the last few hours of spend may not be in it yet.",
            link: nil
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .shFont(9, weight: .semibold)
                    Text("How to get an Admin key")
                        .shFont(11, weight: .semibold)
                    Spacer()
                }
                .foregroundColor(.primary.opacity(0.7))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                ForEach(Self.steps) { step in
                    stepRow(step)
                }
            }
        }
    }

    private func stepRow(_ step: Step) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(step.id)")
                .shFont(10, weight: .bold, design: .monospaced)
                .foregroundColor(.secondary)
                .frame(width: 16, height: 16)
                .background(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .shFont(11, weight: .medium)
                Text(step.detail)
                    .shFont(11)
                    .foregroundColor(.secondary)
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
                        .foregroundColor(.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
