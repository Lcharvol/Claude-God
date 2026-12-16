// MenuBarView.swift
// Popover shell: icon rail on the left, one screen per tab on the right.

import SwiftUI
import AppKit

// MARK: - Main view

struct MenuBarView: View {
    @ObservedObject var manager: UsageManager

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: Theme.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background(Theme.railFill)

            Rectangle()
                .fill(Theme.border)
                .frame(width: 1)

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, Theme.contentPadding)
                    .padding(.top, 14)
                    .padding(.bottom, 8)

                if manager.updateAvailable {
                    updateBanner
                        .padding(.horizontal, Theme.contentPadding)
                        .padding(.top, 4)
                        .padding(.bottom, 4)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    content
                        .padding(.horizontal, Theme.contentPadding)
                        .padding(.top, 6)
                        .padding(.bottom, 12)
                }
                .frame(minHeight: 0, maxHeight: .infinity)

                ResizeHandle(height: $manager.windowHeight, minHeight: 400, maxHeight: 1400)
            }
        }
        // Width grows with the text scale so larger type doesn't wrap or truncate.
        // It never shrinks below the base width: Settings holds fixed-width controls
        // (pickers, ring preview) whose minimum exceeds a narrowed window, and the
        // overflow gets clipped on both edges.
        .frame(width: popoverWidth, height: manager.windowHeight)
        .foregroundColor(Theme.ink)
        .tint(Theme.accent)
        .background(Theme.canvas)
        .environment(\.textScale, manager.textScale.rawValue)
        .background(WindowTopAnchor(width: popoverWidth, height: manager.windowHeight))
        .animation(.easeOut(duration: 0.15), value: manager.selectedTab)
        .animation(.easeOut(duration: 0.15), value: manager.showSettings)
        .onAppear {
            manager.refreshIfStale()
            manager.refreshStatsIfStale()
            manager.checkForUpdatesIfDue()
        }
    }

    @ViewBuilder
    private var content: some View {
        if !manager.hasAnyProvider || manager.showSettings {
            SettingsView(manager: manager)
        } else {
            switch manager.selectedTab {
            case .analytics: providerScoped { AnalyticsView(manager: manager) }
            case .timeline: providerScoped { DayTimelineView(manager: manager) }
            case .roi: providerScoped { ROIView(manager: manager) }
            case .api:
                APISpendProvidersView(manager: manager) {
                    manager.showSettings = true
                }
            case .extensions: ExtensionsView(manager: manager)
            case .usage: usageContent
            }
        }
    }

    /// A tab that follows the selected provider, with the picker on top once
    /// several subscriptions are active. The selection is shared across tabs.
    private func providerScoped<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let providers = manager.usageProviders
        return VStack(spacing: 12) {
            if providers.count > 1 {
                ProviderPicker(providers: providers, selection: $manager.selectedProvider)
            }
            content()
        }
    }

    /// Usage tab: the selected provider's screen. Claude keeps its own richer view.
    @ViewBuilder
    private var usageContent: some View {
        let providers = manager.usageProviders
        providerScoped {
            if manager.selectedProvider == .anthropic || !providers.contains(manager.selectedProvider) {
                claudeUsageContent
            } else {
                ProviderUsageView(
                    provider: manager.selectedProvider,
                    state: manager.providers.state(for: manager.selectedProvider)
                )
            }
        }
    }

    @ViewBuilder
    private var claudeUsageContent: some View {
        if !manager.isAuthenticated {
            MessageState(
                icon: ProviderID.anthropic.icon,
                title: "Claude Code not signed in",
                message: "Run `claude auth login` in Terminal, or sign in from Settings."
            )
        } else if manager.isLoading && manager.lastRefresh == nil {
            loadingView
        // hasUsageData intentionally checks `extraUsage != nil` and not
        // `extraUsageQuota != nil`: the latter also requires isEnabled + a
        // non-nil utilization, but the Extra Usage card still has something
        // useful to show (an On/Off badge, spend to date) when those are
        // absent. Narrowing this would send extra-usage-only accounts back
        // to the empty state.
        } else if manager.hasUsageData {
            // Errors sit above existing data rather than replacing it.
            VStack(spacing: 12) {
                if let error = manager.errorMessage {
                    errorView(error)
                }
                if manager.compactMode {
                    compactUsageView
                } else {
                    UsageHeroView(manager: manager)
                }
            }
        } else if let error = manager.errorMessage {
            errorView(error)
        } else {
            emptyView
        }
    }

    /// Popover width in points — grows with the text scale so bigger type doesn't wrap,
    /// and drives both the SwiftUI frame and the underlying `NSPanel` resize
    /// (`WindowTopAnchor`) so the two never disagree.
    private var popoverWidth: CGFloat {
        let isCompactUsage = manager.compactMode && !manager.showSettings && manager.selectedTab == .usage
        let content: CGFloat = isCompactUsage ? 300 : 400
        return Theme.sidebarWidth + 1 + content * max(manager.textScale.rawValue, 1.0)
    }

    // MARK: - Header

    private var sectionTitle: String {
        if !manager.hasAnyProvider { return "Welcome" }
        if manager.showSettings { return "Settings" }
        return NavItem.forTab(manager.selectedTab).label
    }

    /// Plan of the provider on screen: the other providers' plans show on the
    /// tabs that follow the provider picker, everywhere else it's Claude's.
    private var headerPlan: String? {
        let isOtherProvider = !manager.showSettings && Self.isMultiProvider(manager.selectedTab)
            && manager.selectedProvider != .anthropic
        return isOtherProvider
            ? manager.providers.state(for: manager.selectedProvider).snapshot?.plan
            : manager.subscriptionType
    }

    private static let titleSize: CGFloat = 22

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(sectionTitle)
                    .shDisplay(Self.titleSize)
                HStack(spacing: 6) {
                    if let plan = headerPlan, !plan.isEmpty {
                        Text(plan)
                            .shMeta()
                            .lineLimit(1)
                    }
                    if manager.isSessionActive {
                        Circle()
                            .fill(Theme.positive)
                            .frame(width: 5, height: 5)
                            .shGlow(Theme.positive.opacity(0.8), radius: 3)
                        Text("Claude Code active")
                            .shMeta()
                            .lineLimit(1)
                    }
                }
            }
            // The title column keeps its width; the timestamp gives way first.
            .layoutPriority(1)

            Spacer()

            if let lastRefresh = manager.lastRefresh, !manager.showSettings {
                Text("Updated \(lastRefresh.formatted(date: .omitted, time: .shortened))")
                    .shFont(10, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }

    // MARK: - Sidebar

    /// One entry of the navigation rail. Pure data: label, icon, shortcut.
    struct NavItem: Identifiable {
        let tab: UsageManager.Tab
        let label: String
        let icon: String
        let shortcut: KeyEquivalent
        var id: Int { tab.rawValue }

        static let all: [NavItem] = [
            NavItem(tab: .usage, label: "Usage", icon: "gauge.with.dots.needle.67percent", shortcut: "1"),
            NavItem(tab: .analytics, label: "Analytics", icon: "chart.bar.xaxis", shortcut: "2"),
            NavItem(tab: .timeline, label: "Timeline", icon: "calendar.day.timeline.left", shortcut: "3"),
            NavItem(tab: .roi, label: "ROI", icon: "chart.line.uptrend.xyaxis", shortcut: "4"),
            NavItem(tab: .api, label: "API spend", icon: "key.horizontal", shortcut: "5"),
            NavItem(tab: .extensions, label: "Extensions", icon: "puzzlepiece.extension", shortcut: "6"),
        ]

        static func forTab(_ tab: UsageManager.Tab) -> NavItem {
            all.first { $0.tab == tab } ?? all[0]
        }
    }

    static func isMultiProvider(_ tab: UsageManager.Tab) -> Bool {
        [.usage, .analytics, .timeline, .roi].contains(tab)
    }

    private var sidebar: some View {
        VStack(spacing: 6) {
            RingsMark()
                .help("Claude God v\(UpdateChecker.currentVersion)")
                .padding(.top, 14)
                .padding(.bottom, 10)

            if manager.hasAnyProvider {
                // Every tab but Extensions covers the other providers; Extensions is Claude Code's.
                ForEach(NavItem.all.filter { $0.tab != .extensions || manager.isAuthenticated }) { item in
                    SidebarButton(
                        icon: item.icon,
                        label: "\(item.label) (⌘\(String(item.shortcut.character)))",
                        isActive: !manager.showSettings && manager.selectedTab == item.tab
                    ) {
                        select(item.tab)
                    }
                    .keyboardShortcut(item.shortcut, modifiers: .command)
                }
            }

            Spacer(minLength: 8)

            if manager.hasAnyProvider {
                SidebarButton(
                    icon: "arrow.clockwise",
                    label: manager.isLoading ? "Refreshing…" : "Refresh (⌘R)"
                ) {
                    manager.refresh()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(manager.isLoading)
                .opacity(manager.isLoading ? 0.4 : 1)
            }

            SidebarButton(
                icon: "gearshape",
                label: "Settings",
                isActive: manager.showSettings
            ) {
                manager.showSettings.toggle()
            }

            SidebarButton(icon: "power", label: "Quit Claude God") {
                NSApplication.shared.terminate(nil)
            }
            .padding(.bottom, 10)
        }
    }

    /// Switch tab, closing Settings, and kick off whatever that tab lazily loads.
    private func select(_ tab: UsageManager.Tab) {
        manager.showSettings = false
        manager.selectedTab = tab
        switch tab {
        case .timeline:
            if manager.displayedTimelineSessions.isEmpty { manager.refreshTimeline() }
        case .roi:
            if !manager.hasLoadedDisplayedROI && !manager.isLoadingROI { manager.refreshROI() }
        case .api:
            manager.spendManager(for: manager.selectedSpendProvider)?.refreshIfStale()
        case .extensions:
            manager.memoryManager.refresh()
            manager.pluginManager.refresh()
        case .usage, .analytics:
            break
        }
    }

    // MARK: - Update banner

    @State private var copiedBrewCommand = false

    private var updateBanner: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle")
                    .shFont(14, weight: .light)
                    .foregroundColor(Theme.ink)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Update available")
                        .shFont(11, weight: .medium)
                    Text("v\(UpdateChecker.currentVersion) → v\(manager.latestVersion)")
                        .shFont(11, weight: .medium, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }

                Spacer()

                SHButton(label: "Update", style: .primary) {
                    manager.installUpdate()
                }
            }

            // Brew command copy
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew upgrade claude-god", forType: .string)
                copiedBrewCommand = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    copiedBrewCommand = false
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: copiedBrewCommand ? "checkmark" : "doc.on.clipboard")
                        .shFont(10)
                    Text(copiedBrewCommand ? "Copied!" : "brew upgrade claude-god")
                        .shFont(11, design: .monospaced)
                }
                .foregroundColor(copiedBrewCommand ? Theme.positive : Theme.inkTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.groupFill))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .shHairline(color: Theme.lineStrong)
    }

    // MARK: - Compact usage

    private var compactUsageView: some View {
        VStack(spacing: 4) {
            ForEach(manager.quotas) { quota in
                HStack(spacing: 6) {
                    Text(quota.label)
                        .shFont(11, weight: .medium)
                        .foregroundColor(Theme.inkTertiary)
                    Spacer()

                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.muted)
                            .frame(width: 44, height: 4)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(quota.level.color)
                            .frame(width: 44 * CGFloat(min(quota.utilization, 100) / 100), height: 4)
                    }
                    .accessibilityHidden(true)

                    Text(formatUtilization(quota.utilization))
                        .shFont(11, weight: .medium, design: .monospaced)
                        .foregroundColor(quota.level.color)
                        .frame(width: 38, alignment: .trailing)
                }
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(quota.label), \(Int(quota.utilization)) percent used")
            }

            // Extra usage — mirrors the full view's card, since accounts with a dollar
            // budget may have no token quotas at all and would otherwise see nothing here.
            if let extra = manager.extraUsage {
                HStack(spacing: 6) {
                    Text("Extra usage")
                        .shFont(11, weight: .medium)
                        .foregroundColor(Theme.inkTertiary)
                    Spacer()

                    if let util = extra.utilization {
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Theme.muted)
                                .frame(width: 44, height: 4)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(UsageLevel(utilization: util).color)
                                .frame(width: 44 * CGFloat(min(util, 100) / 100), height: 4)
                        }
                        .accessibilityHidden(true)

                        Text(formatUtilization(util))
                            .shFont(11, weight: .medium, design: .monospaced)
                            .foregroundColor(UsageLevel(utilization: util).color)
                            .frame(width: 38, alignment: .trailing)
                    } else {
                        SHBadge(text: extra.isEnabled ? "On" : "Off",
                                color: extra.isEnabled ? Theme.positive : Theme.inkTertiary)
                    }
                }
                .padding(.vertical, 3)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Extra usage\(extra.utilization.map { ", \(Int($0)) percent used" } ?? ", \(extra.isEnabled ? "on" : "off")")")
            }

            if let prediction = manager.burnRatePrediction {
                SHDivider().padding(.vertical, 2)
                HStack {
                    Text("Limit in")
                        .shFont(11)
                        .foregroundColor(Theme.warning)
                    Spacer()
                    Text(prediction)
                        .shFont(11, weight: .medium, design: .monospaced)
                        .foregroundColor(Theme.warning)
                }
            }

            SHDivider().padding(.vertical, 2)

            HStack {
                Text("Next reset")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                Spacer()
                Text(manager.timeUntilReset)
                    .shFont(11, weight: .medium, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
            }

            HStack {
                Image(systemName: manager.isPeakHours ? "sun.max.fill" : "moon.stars.fill")
                    .shFont(10)
                    .foregroundColor(manager.isPeakHours ? Theme.warning : Theme.accent)
                Text(manager.isPeakHours ? "Peak" : "Off-peak")
                    .shFont(11)
                    .foregroundColor(manager.isPeakHours ? Theme.warning : Theme.accent)
                Spacer()
                Text(manager.peakTransitionDescription)
                    .shFont(11, design: .monospaced)
                    .foregroundColor(Theme.inkTertiary)
            }
            .help("Peak hours: \(UsageManager.peakHoursDescription)")

            if let lastRefresh = manager.lastRefresh {
                HStack {
                    Text("Updated")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                    Spacer()
                    Text(lastRefresh.formatted(date: .omitted, time: .shortened))
                        .shFont(11, weight: .medium, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
            }
        }
    }

    // MARK: - States

    private var loadingView: some View {
        VStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("Loading...")
                .shFont(12)
                .foregroundColor(Theme.inkTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func errorView(_ error: String) -> some View {
        let isRateLimit = error.contains("Rate limited")
        let isAuth = !isRateLimit && (error.contains("login") || error.contains("expired") || error.contains("authenticated"))
        let isNetwork = error.contains("Network") || error.contains("connection")

        return VStack(spacing: 6) {
            SHCard {
                HStack(spacing: 10) {
                    Image(systemName: isAuth ? "key.fill" : isRateLimit ? "clock.fill" : "exclamationmark.triangle")
                        .shFont(14, weight: .medium)
                        .foregroundColor(isRateLimit ? Theme.accent : Theme.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(error)
                            .shFont(12, weight: .medium)
                        Text(isAuth ? (manager.isAutoReconnecting ? "Waiting for browser sign-in..." : "Session expired") :
                             isNetwork ? "Check your internet connection" :
                             isRateLimit ? "Will auto-retry shortly" :
                             "Try refreshing or check settings")
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                    }
                    Spacer()
                    if isAuth {
                        SHButton(
                            label: manager.isAutoReconnecting ? "Signing in..." : "Sign In",
                            icon: manager.isAutoReconnecting ? "arrow.triangle.2.circlepath" : "person.crop.circle.badge.plus",
                            style: .outline
                        ) {
                            manager.launchAutoReconnect()
                        }
                        .disabled(manager.isAutoReconnecting)
                    } else {
                        SHButton(label: "Retry", icon: "arrow.clockwise", style: .outline) {
                            manager.refresh()
                        }
                    }
                }
            }
            if isAuth, let session = manager.terminalSession {
                EmbeddedTerminalView(session: session)
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.clockwise")
                .shFont(18, weight: .medium)
                .foregroundColor(Theme.inkTertiary)
            Text("Click Refresh to load data")
                .shFont(12)
                .foregroundColor(Theme.inkTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    // MARK: - Helpers

    private func formatCost(_ cost: Double) -> String {
        Format.cost(cost)
    }

    private func formatUtilization(_ value: Double) -> String {
        Format.utilization(value)
    }

    private func relativeResetTime(_ date: Date) -> String {
        Format.relativeReset(date)
    }
}

// ============================================================
// MARK: - Embedded Terminal
// ============================================================

struct EmbeddedTerminalView: View {
    @ObservedObject var session: TerminalSession
    @State private var input: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Title bar
            HStack(spacing: 6) {
                Circle().fill(Color.red.opacity(0.8)).frame(width: 8, height: 8)
                Circle().fill(Color.yellow.opacity(0.8)).frame(width: 8, height: 8)
                Circle().fill(Color.green.opacity(0.8)).frame(width: 8, height: 8)
                Text("claude auth login")
                    .shFont(10, weight: .medium, design: .monospaced)
                    .foregroundColor(.white.opacity(0.5))
                Spacer()
                if session.isRunning {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 5, height: 5)
                        Text("running")
                            .shFont(9, weight: .medium)
                            .foregroundColor(.green.opacity(0.8))
                    }
                } else {
                    Text("done")
                        .shFont(9, weight: .medium)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.4))

            Divider().background(Color.white.opacity(0.08))

            // Output
            ScrollViewReader { proxy in
                ScrollView {
                    Text(session.output.isEmpty ? " " : session.output)
                        .shFont(11, design: .monospaced)
                        .foregroundColor(.green.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .id("bottom")
                }
                .onChange(of: session.output) { _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
            .frame(height: 130)

            // Input — `claude auth login` prompts for a pasted authorization code
            if session.isRunning {
                Divider().background(Color.white.opacity(0.08))
                HStack(spacing: 6) {
                    Text("›")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.green.opacity(0.7))
                    TextField("Paste code and press ⏎", text: $input)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.9))
                        .onSubmit {
                            session.send(input)
                            input = ""
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.4))
            }
        }
        .background(Color(red: 0.05, green: 0.05, blue: 0.05))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Rings mark

/// The app's mark in the rail: the logo's three rings in the data colours
/// (session, weekly, model) over faint tracks.
struct RingsMark: View {
    private static let diameters: [CGFloat] = [26, 18.5, 11]
    private static let fractions: [CGFloat] = [0.62, 0.34, 0.83]
    private static let lineWidth: CGFloat = 2.2
    private static let trackOpacity = 0.14

    private var tints: [Color] { [Theme.ringSession, Theme.ringWeekly, Theme.ringModel] }

    var body: some View {
        ZStack {
            ForEach(Array(tints.enumerated()), id: \.offset) { index, tint in
                ZStack {
                    Circle()
                        .stroke(Theme.ink.opacity(Self.trackOpacity), lineWidth: Self.lineWidth)
                    Circle()
                        .trim(from: 0, to: Self.fractions[index])
                        .stroke(tint, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: Self.diameters[index], height: Self.diameters[index])
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

// MARK: - Sparkline

struct SparklineView: View {
    let data: [Double]
    var labels: [String] = []
    @State private var hoveredIndex: Int?
    @Environment(\.colorScheme) private var colorScheme

    private func formatCost(_ cost: Double) -> String {
        if cost >= 0.01 { return String(format: "$%.2f", cost) }
        return String(format: "$%.3f", cost)
    }

    private var fillOpacity: Double {
        colorScheme == .dark ? 0.2 : 0.1
    }

    @ViewBuilder
    var body: some View {
        if data.count >= 2 {
            sparklineContent
        }
    }

    private var sparklineContent: some View {
        GeometryReader { geo in
            let maxVal = data.max() ?? 1
            let minVal = data.min() ?? 0
            let range = max(maxVal - minVal, 0.001)
            let stepX = geo.size.width / CGFloat(max(data.count - 1, 1))
            let points: [CGPoint] = data.enumerated().map { i, val in
                let x = CGFloat(i) * stepX
                let y = geo.size.height - (CGFloat((val - minVal) / range) * (geo.size.height - 12)) - 6
                return CGPoint(x: x, y: y)
            }

            ZStack {
                if points.count >= 2 {
                    // Fill
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                        path.addLine(to: points[0])
                        for i in 1..<points.count {
                            let prev = points[i - 1]
                            let curr = points[i]
                            let midX = (prev.x + curr.x) / 2
                            path.addCurve(to: curr,
                                          control1: CGPoint(x: midX, y: prev.y),
                                          control2: CGPoint(x: midX, y: curr.y))
                        }
                        path.addLine(to: CGPoint(x: points.last!.x, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(Theme.accent.opacity(fillOpacity))

                    // Line
                    Path { path in
                        path.move(to: points[0])
                        for i in 1..<points.count {
                            let prev = points[i - 1]
                            let curr = points[i]
                            let midX = (prev.x + curr.x) / 2
                            path.addCurve(to: curr,
                                          control1: CGPoint(x: midX, y: prev.y),
                                          control2: CGPoint(x: midX, y: curr.y))
                        }
                    }
                    .stroke(Theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }

                // Hovered point indicator
                if let idx = hoveredIndex, idx < points.count {
                    let pt = points[idx]

                    Path { path in
                        path.move(to: CGPoint(x: pt.x, y: 0))
                        path.addLine(to: CGPoint(x: pt.x, y: geo.size.height))
                    }
                    .stroke(Theme.accent.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 6, height: 6)
                        .position(pt)

                    VStack(spacing: 1) {
                        if idx < labels.count {
                            Text(labels[idx])
                                .shFont(11, weight: .medium)
                                .foregroundColor(Theme.inkTertiary)
                        }
                        Text(formatCost(data[idx]))
                            .shFont(11, weight: .medium, design: .monospaced)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Theme.canvasInset)
                            .shHairline(radius: 4, color: Theme.lineStrong)
                    )
                    .position(x: min(max(pt.x, 25), geo.size.width - 25), y: max(pt.y - 16, 10))
                } else if let last = points.last {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 4, height: 4)
                        .position(last)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    let idx = Int((location.x / stepX).rounded())
                    hoveredIndex = min(max(idx, 0), data.count - 1)
                case .ended:
                    hoveredIndex = nil
                }
            }
        }
    }
}

// MARK: - Heatmap Grid (GitHub-style)

struct HeatmapGrid: View {
    let days: [HeatmapDay]
    @Environment(\.colorScheme) private var colorScheme

    private let cellSize: CGFloat = 7
    private let spacing: CGFloat = 2

    private var maxCost: Double {
        days.map(\.cost).max() ?? 1
    }

    private func color(for day: HeatmapDay) -> Color {
        let level = day.intensity(maxCost: maxCost)
        let base = Theme.accent
        switch level {
        case 0: return colorScheme == .dark ? Theme.ink.opacity(0.06) : Theme.ink.opacity(0.04)
        case 1: return base.opacity(0.25)
        case 2: return base.opacity(0.45)
        case 3: return base.opacity(0.7)
        default: return base.opacity(0.95)
        }
    }

    var body: some View {
        let weeks = stride(from: 0, to: days.count, by: 7).map {
            Array(days[$0..<min($0 + 7, days.count)])
        }

        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    VStack(spacing: spacing) {
                        ForEach(week) { day in
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(color(for: day))
                                .frame(width: cellSize, height: cellSize)
                                .help(day.cost > 0
                                    ? "\(SessionAnalyzer.dayLabelFormatter.string(from: day.date)): \(day.cost >= 0.01 ? String(format: "$%.2f", day.cost) : String(format: "$%.3f", day.cost)) · \(day.messageCount) msgs"
                                    : "\(SessionAnalyzer.dayLabelFormatter.string(from: day.date)): no activity")
                        }
                    }
                }
            }
            // Legend
            HStack(spacing: 3) {
                Spacer()
                Text("Less")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                ForEach(0..<5) { level in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(level == 0
                            ? (colorScheme == .dark ? Theme.ink.opacity(0.06) : Theme.ink.opacity(0.04))
                            : Theme.accent.opacity(Double(level) * 0.25))
                        .frame(width: 7, height: 7)
                }
                Text("More")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Resize handle

/// A small drag handle inserted into the popover layout. SwiftUI's `.frame(height:)`
/// already drives the MenuBarExtra(.window) panel height, so dragging this handle
/// makes the popover grow / shrink directly — no NSWindow style-mask hackery.
struct ResizeHandle: View {
    @Binding var height: Double
    let minHeight: Double
    let maxHeight: Double

    @State private var dragStartHeight: Double?
    @State private var isHovering = false

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(isHovering ? Theme.inkTertiary : Theme.lineStrong)
                .frame(width: 28, height: 3)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 10)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            if hovering { NSCursor.resizeUpDown.push() }
            else { NSCursor.pop() }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let start = dragStartHeight ?? height
                    if dragStartHeight == nil { dragStartHeight = start }
                    let proposed = start + Double(value.translation.height)
                    height = max(minHeight, min(maxHeight, proposed))
                }
                .onEnded { _ in
                    dragStartHeight = nil
                }
        )
    }
}

// MARK: - Window top-edge anchor

/// Pins the top edge of the MenuBarExtra window to the status-bar item when height
/// changes. Without this, SwiftUI resizes from the window's center point in Release
/// builds, causing the popover to grow/shrink from both the top and bottom.
struct WindowTopAnchor: NSViewRepresentable {
    let width: CGFloat
    let height: Double

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        // Defer so the SwiftUI layout pass has already applied the new frame size.
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            let current = window.frame
            let widthChanged = abs(current.width - width) > 0.5
            let heightChanged = abs(current.height - height) > 0.5
            guard widthChanged || heightChanged else { return }
            // Keep the top-right corner (maxX, maxY) fixed: height grows downward from
            // the status bar, width grows leftward so the popover stays under its status
            // item instead of pushing off the right edge of the display.
            let newOriginX = current.maxX - width
            let newOriginY = current.maxY - height
            window.setFrame(
                NSRect(x: newOriginX, y: newOriginY,
                       width: width, height: height),
                display: false,
                animate: false
            )
        }
    }
}
