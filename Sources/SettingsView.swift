// SettingsView.swift
// Settings: System Settings–style groups (account, general, menu bar,
// notifications, API key spend, integrations, about).

import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var manager: UsageManager
    @State private var copiedIntegration: String?

    private static let ringSlotCount = 3
    private static let defaultAlertThreshold: Double = 80
    private static let copiedFeedbackDelay: TimeInterval = 1.4
    private static let repositoryURL = "https://github.com/Lcharvol/Claude-God"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            accountSection
            ProvidersSettingsSection(providers: manager.providers)
            generalSection
            menuBarSection
            notificationsSection
            AdminKeySettingsCard(spend: manager.apiSpendManager)
            AdminKeySettingsCard(spend: manager.openAISpendManager)
            integrationsSection
            aboutSection
        }
    }

    // MARK: - Account

    private var isConnected: Bool {
        manager.isAuthenticated && !manager.auth.tokenExpired
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Account")
            InsetGroup {
                SettingRow(
                    title: isConnected ? "Connected" : (manager.isAuthenticated ? "Session expired" : "Not connected"),
                    subtitle: isConnected ? "via \(manager.credentialSource.rawValue)" : "Sign in through your browser to load usage."
                ) {
                    if isConnected {
                        SHBadge(text: "Active", color: Theme.positive)
                    } else {
                        SHButton(
                            label: manager.isAutoReconnecting ? "Signing in…" : "Sign in",
                            icon: manager.isAutoReconnecting ? "arrow.triangle.2.circlepath" : "person.crop.circle.badge.plus",
                            style: .primary
                        ) {
                            manager.launchAutoReconnect()
                        }
                        .disabled(manager.isAutoReconnecting)
                    }
                }

                if !isConnected, let error = manager.errorMessage, manager.terminalSession == nil {
                    NoticeBanner(icon: "exclamationmark.triangle.fill", text: error)
                        .padding(.bottom, 10)
                }
                if !isConnected, let session = manager.terminalSession {
                    EmbeddedTerminalView(session: session)
                        .padding(.bottom, 10)
                }

                GroupDivider()
                ToggleRow(
                    title: "Reconnect automatically",
                    subtitle: "Opens browser sign-in when your token expires.",
                    isOn: $manager.autoReconnect
                )
                GroupDivider()
                accountsRows
            }
        }
    }

    @ViewBuilder
    private var accountsRows: some View {
        SettingRow(
            title: "Accounts",
            subtitle: manager.accounts.isEmpty
                ? "Using default credentials. Add a CLAUDE_CONFIG_DIR to switch logins."
                : nil
        ) {
            SHButton(label: "Add", icon: "plus", style: .ghost, action: addAccount)
        }
        ForEach(Array(manager.accounts.enumerated()), id: \.element.id) { index, account in
            let isActive = index == manager.activeAccountIndex
            HStack(spacing: 8) {
                Circle()
                    .fill(isActive ? Theme.positive : Theme.borderHover)
                    .frame(width: 7, height: 7)
                    .frame(width: 16)
                Text(account.label)
                    .shFont(12, weight: isActive ? .medium : .regular)
                Text(account.configDir == nil ? "default" : "profile")
                    .shFont(10)
                    .foregroundColor(Theme.inkTertiary)
                Spacer()
                if !isActive {
                    SHButton(label: "Switch", style: .ghost) {
                        manager.switchAccount(index: index)
                    }
                }
                SHIconButton(icon: "xmark") {
                    manager.removeAccount(at: index)
                }
                .help("Remove \(account.label)")
            }
            .padding(.vertical, 6)
        }
    }

    private func addAccount() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.message = "Choose the account's config directory — the folder its CLAUDE_CONFIG_DIR points to"
        panel.prompt = "Add Account"
        if panel.runModal() == .OK, let url = panel.url {
            manager.addAccount(configDirURL: url)
        }
    }

    // MARK: - General

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "General")
            InsetGroup {
                StackedSettingRow(title: "Refresh usage every") {
                    Picker("Interval", selection: $manager.refreshInterval) {
                        ForEach(RefreshInterval.allCases) { interval in
                            Text(interval.label).tag(interval)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                GroupDivider()
                ToggleRow(title: "Launch at login", isOn: $manager.launchAtLogin)
                GroupDivider()
                ToggleRow(
                    title: "Compact mode",
                    subtitle: "A narrower Usage screen with one line per limit.",
                    isOn: $manager.compactMode
                )
                GroupDivider()
                SettingRow(title: "Text size") {
                    Picker("Text size", selection: $manager.textScale) {
                        ForEach(TextScale.allCases) { scale in
                            Text(scale.label).tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 150 * manager.textScale.rawValue)
                }
            }
        }
    }

    // MARK: - Menu bar

    private var menuBarSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Menu bar")
            InsetGroup {
                // Six modes don't fit a segmented control in the popover width.
                SettingRow(title: "Show", subtitle: "Preview: \(manager.menuBarDisplayMode.description)") {
                    Picker("Display", selection: $manager.menuBarDisplayMode) {
                        ForEach(MenuBarDisplayMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                GroupDivider()
                ToggleRow(
                    title: "Color by usage level",
                    subtitle: "Green under 50%, orange under 80%, red above.",
                    isOn: $manager.coloredMenuBar
                )
                if manager.menuBarDisplayMode == .rings {
                    GroupDivider()
                    ringRows
                }
            }
        }
    }

    @ViewBuilder
    private var ringRows: some View {
        let quotaOptions = manager.ringQuotaOptions.map(\.label)
        Text("Pick up to 3 quotas for the concentric rings.")
            .shFont(10)
            .foregroundColor(Theme.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        ForEach(0..<Self.ringSlotCount, id: \.self) { slot in
            HStack(spacing: 8) {
                Circle()
                    .fill(MenuBarRingView.ringColors[slot])
                    .frame(width: 8, height: 8)
                    .frame(width: 16)
                Text("Ring \(slot + 1)")
                    .shFont(12)
                Spacer()
                Picker("Ring \(slot + 1)", selection: ringBinding(slot)) {
                    Text("None").tag("")
                    if quotaOptions.isEmpty {
                        Text("Loading…").disabled(true)
                    } else {
                        ForEach(quotaOptions, id: \.self) { label in
                            Text(label).tag(label)
                        }
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 160)
            }
            .padding(.vertical, 4)
        }
        RingSettingsPreview(quotas: manager.ringQuotaOptions, labels: manager.ringStatLabels)
            .padding(.vertical, 10)
    }

    /// Binding to one ring slot, padding the stored labels so any slot can be set first.
    private func ringBinding(_ slot: Int) -> Binding<String> {
        Binding(
            get: { slot < manager.ringStatLabels.count ? manager.ringStatLabels[slot] : "" },
            set: { newValue in
                let padded = manager.ringStatLabels
                    + Array(repeating: "", count: max(0, slot + 1 - manager.ringStatLabels.count))
                manager.ringStatLabels = padded.enumerated().map { $0.offset == slot ? newValue : $0.element }
            }
        )
    }

    // MARK: - Notifications

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Notifications")
            InsetGroup {
                ToggleRow(title: "Alert when usage is high", isOn: $manager.notificationsEnabled)
                if manager.notificationsEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Alert at \(Int(100 - manager.notificationThreshold))% used")
                                .shFont(11, weight: .medium)
                            Spacer()
                            Text("\(Int(manager.notificationThreshold))% left")
                                .shFont(11, design: .monospaced)
                                .foregroundColor(Theme.inkTertiary)
                        }
                        Slider(value: $manager.notificationThreshold, in: 5...50, step: 5)
                            .controlSize(.small)
                    }
                    .padding(.bottom, 10)
                }
                GroupDivider()
                dailyBudgetRow
                GroupDivider()
                customAlertRows
            }
        }
    }

    private var dailyBudgetRow: some View {
        SettingRow(
            title: "Daily budget",
            subtitle: manager.dailyBudget > 0 ? "Notifies you as daily spend nears it." : nil
        ) {
            HStack(spacing: 4) {
                Text("$")
                    .shFont(12)
                    .foregroundColor(Theme.inkTertiary)
                TextField("Not set", value: Binding(
                    get: { manager.dailyBudget > 0 ? manager.dailyBudget : nil },
                    set: { manager.dailyBudget = $0 ?? 0 }
                ), format: .number.precision(.fractionLength(0...2)))
                    .shFont(12, design: .monospaced)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 70)
                Text("/ day")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                if manager.dailyBudget > 0 {
                    SHIconButton(icon: "xmark") {
                        manager.dailyBudget = 0
                    }
                    .help("Clear budget")
                }
            }
        }
    }

    @ViewBuilder
    private var customAlertRows: some View {
        SettingRow(
            title: "Custom alerts",
            subtitle: manager.customAlertRules.isEmpty
                ? "Get notified when a specific quota crosses a threshold."
                : nil
        ) {
            if !manager.allNotifiableQuotas.isEmpty {
                SHButton(label: "Add", icon: "plus", style: .ghost, action: addAlertRule)
            }
        }
        ForEach(Array(manager.customAlertRules.enumerated()), id: \.element.id) { index, rule in
            HStack(spacing: 8) {
                Image(systemName: "bell")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                    .frame(width: 16)
                Text(rule.quotaLabel)
                    .shFont(12)
                    .lineLimit(1)
                Spacer()
                Text("at \(Int(rule.threshold))%")
                    .shFont(11, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                SHIconButton(icon: "xmark") {
                    manager.customAlertRules.remove(at: index)
                }
                .help("Remove alert")
            }
            .padding(.vertical, 6)
        }
    }

    /// Add an alert at the default threshold on the first quota that doesn't have one yet.
    private func addAlertRule() {
        let threshold = Int(Self.defaultAlertThreshold)
        let existing = Set(manager.customAlertRules.map { "\($0.quotaLabel)-\(Int($0.threshold))" })
        let quotaLabel = manager.allNotifiableQuotas.first { !existing.contains("\($0.label)-\(threshold)") }?.label
            ?? manager.allNotifiableQuotas.first?.label
            ?? "Session (5h)"
        manager.customAlertRules.append(AlertRule(quotaLabel: quotaLabel, threshold: Self.defaultAlertThreshold))
    }

    // MARK: - Integrations

    private var integrationsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Integrations")
            InsetGroup {
                ToggleRow(
                    title: "Export usage as JSON",
                    subtitle: "Writes ~/.claude-god/usage.json after every refresh, for tmux, scripts or dashboards.",
                    isOn: $manager.exportUsageJSON
                )
                if manager.exportUsageJSON {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .shFont(10)
                            .foregroundColor(Theme.inkTertiary)
                        Text(UsageExporter.usageFileURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                            .shFont(10, design: .monospaced)
                            .foregroundColor(Theme.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        SHIconButton(icon: "arrow.up.forward.app") {
                            NSWorkspace.shared.selectFile(
                                UsageExporter.usageFileURL.path,
                                inFileViewerRootedAtPath: UsageExporter.baseDirectory.path
                            )
                        }
                        .help("Reveal in Finder")
                    }
                    .padding(.bottom, 8)
                }
                GroupDivider()
                statuslineRows
            }
        }
    }

    @ViewBuilder
    private var statuslineRows: some View {
        SettingRow(
            title: "Claude Code statusline",
            subtitle: "Adds a live \"session · weekly · today\" line to every Claude Code prompt."
        ) {
            if manager.statuslineInstalled {
                SHBadge(text: "Installed", color: Theme.positive)
            } else {
                SHButton(label: "Install", icon: "terminal", style: .outline) {
                    guard UsageExporter.installStatuslineScript() != nil else { return }
                    // The statusline reads the JSON export, so opt the user in.
                    if !manager.exportUsageJSON { manager.exportUsageJSON = true }
                    manager.statuslineInstalled = true
                }
            }
        }
        if manager.statuslineInstalled {
            VStack(alignment: .leading, spacing: 6) {
                Text("Add this to ~/.claude/settings.json:")
                    .shFont(10)
                    .foregroundColor(Theme.inkTertiary)
                Text(UsageExporter.statuslineConfigSnippet)
                    .shFont(10, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.muted)
                    )
                HStack(spacing: 6) {
                    SHButton(
                        label: copiedIntegration == "config" ? "Copied" : "Copy config",
                        icon: copiedIntegration == "config" ? "checkmark" : "doc.on.clipboard",
                        style: .ghost
                    ) {
                        copyToPasteboard(UsageExporter.statuslineConfigSnippet, key: "config")
                    }
                    Spacer()
                    SHButton(label: "Uninstall", icon: "trash", style: .ghost) {
                        UsageExporter.uninstallStatuslineScript()
                        manager.statuslineInstalled = false
                    }
                }
            }
            .padding(.bottom, 10)
        }
    }

    private func copyToPasteboard(_ text: String, key: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedIntegration = key
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.copiedFeedbackDelay) {
            if copiedIntegration == key { copiedIntegration = nil }
        }
    }

    // MARK: - About

    /// Shortcut legend, built from the rail's own items so it can't drift.
    static var shortcutLegend: String {
        let tabs = MenuBarView.NavItem.all.map { "⌘\(String($0.shortcut.character)) \($0.label)" }
        return (["⌥⌘C Toggle", "⌘R Refresh"] + tabs).joined(separator: " · ")
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "About")
            InsetGroup {
                SettingRow(title: "Claude God v\(UpdateChecker.currentVersion)", subtitle: "Free and open source") {
                    SHButton(label: "GitHub", icon: "link", style: .ghost) {
                        openURL(Self.repositoryURL)
                    }
                }
                GroupDivider()
                SettingRow(title: "Found a bug?") {
                    SHButton(label: "Report issue", icon: "exclamationmark.bubble", style: .ghost) {
                        openURL(Self.repositoryURL + "/issues")
                    }
                }
                if let raw = manager.lastRawAPIResponse {
                    GroupDivider()
                    SettingRow(title: "Debug", subtitle: "Attach this to bug reports about wrong numbers.") {
                        SHButton(
                            label: copiedIntegration == "raw" ? "Copied" : "Copy API response",
                            icon: copiedIntegration == "raw" ? "checkmark" : "doc.on.clipboard",
                            style: .ghost
                        ) {
                            copyToPasteboard(raw, key: "raw")
                        }
                    }
                }
                GroupDivider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Keyboard shortcuts")
                        .shFont(12)
                    Text(Self.shortcutLegend)
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !HotkeyManager.shared.isRegistered {
                        Label("⌥⌘C hotkey failed to register", systemImage: "exclamationmark.triangle")
                            .shFont(11)
                            .foregroundColor(Theme.warning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 9)
            }
        }
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else {
            print("[ClaudeGod] Invalid URL: \(string)")
            return
        }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Providers

/// One toggle per non-Anthropic subscription, with whether its CLI was found.
private struct ProvidersSettingsSection: View {
    @ObservedObject var providers: ProvidersManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Other subscriptions")
            InsetGroup {
                ForEach(Array(providers.providers.map(\.id).enumerated()), id: \.element) { index, id in
                    if index > 0 { GroupDivider() }
                    ToggleRow(title: id.displayName, subtitle: status(of: id), isOn: binding(for: id))
                }
            }
        }
    }

    private func status(of id: ProviderID) -> String {
        let state = providers.state(for: id)
        guard providers.enabled.contains(id) else { return "Hidden" }
        if let error = state.error, !error.isAbsence { return error.message }
        if state.snapshot != nil { return "Connected via \(id.cliName)" }
        if state.isLoading { return "Checking…" }
        return "Run `\(id.loginCommand)` to sign in with \(id.cliName)"
    }

    private func binding(for id: ProviderID) -> Binding<Bool> {
        Binding(
            get: { providers.enabled.contains(id) },
            set: { isOn in
                providers.enabled = isOn ? providers.enabled.union([id]) : providers.enabled.subtracting([id])
            }
        )
    }
}
