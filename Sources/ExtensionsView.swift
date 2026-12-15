// ExtensionsView.swift
// Extensions tab: browse the plugin marketplace, manage installed plugins,
// and open the in-app views of plugins that have one.

import SwiftUI
import AppKit

struct ExtensionsView: View {
    @ObservedObject var manager: UsageManager
    @AppStorage(Self.sectionKey) private var extensionsSection: ExtensionsSection = .discover
    @State private var openPluginDetail: String?  // plugin id for detail view (e.g. "claude-mem@thedotmack")
    @State private var memorySection: MemorySection = .list
    @State private var pluginPendingUninstall: MarketplacePlugin?

    /// Remembers Discover vs Installed across popover openings.
    private static let sectionKey = "extensionsSection"

    var body: some View {
        extensionsView
            .confirmationDialog(
                "Uninstall \(pluginPendingUninstall?.name ?? "plugin")?",
                isPresented: Binding(
                    get: { pluginPendingUninstall != nil },
                    set: { if !$0 { pluginPendingUninstall = nil } }
                ),
                presenting: pluginPendingUninstall
            ) { plugin in
                Button("Uninstall", role: .destructive) {
                    manager.pluginManager.uninstallPlugin(plugin)
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Claude Code will no longer load it. You can install it again from Discover.")
            }
    }

    // MARK: - Extensions tab

    enum ExtensionsSection: String, CaseIterable {
        case discover = "Discover"
        case installed = "Installed"
    }

    // Plugin IDs that have a custom detail UI in the app
    private static let pluginsWithUI: Set<String> = [
        "claude-mem@thedotmack",
        "superpowers@claude-plugins-official",
        "frontend-design@claude-plugins-official",
        "github@claude-plugins-official",
        "swift-lsp@claude-plugins-official",
        "code-review@claude-plugins-official",
        "code-simplifier@claude-plugins-official",
        "context7@claude-plugins-official",
        "playwright@claude-plugins-official",
    ]

    @ViewBuilder
    private var extensionsView: some View {
        if let pluginId = openPluginDetail {
            pluginDetailView(pluginId: pluginId)
        } else {
            extensionsBrowser
        }
    }

    private var extensionsBrowser: some View {
        let installedCount = manager.pluginManager.installedPlugins.count
        return VStack(alignment: .leading, spacing: 12) {
            SegmentedTabs(
                options: ExtensionsSection.allCases,
                selection: $extensionsSection,
                label: { section in
                    section == .installed && installedCount > 0
                        ? "\(section.rawValue) · \(installedCount)"
                        : section.rawValue
                }
            )

            switch extensionsSection {
            case .discover:
                discoverView
            case .installed:
                installedPluginsView
            }
        }
    }

    // MARK: - Plugin detail view

    @ViewBuilder
    private func pluginDetailView(pluginId: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            BackButton(title: "Installed") {
                openPluginDetail = nil
            }

            // Plugin-specific content
            if pluginId == "claude-mem@thedotmack" {
                memoryDetailView
            } else if pluginId == "superpowers@claude-plugins-official" {
                superpowersDetailView
            } else if pluginId == "frontend-design@claude-plugins-official" {
                frontendDesignDetailView
            } else if pluginId == "github@claude-plugins-official" {
                githubDetailView
            } else if let detail = manager.genericPluginManager.detail(for: pluginId) {
                genericPluginDetailView(detail)
            }
        }
    }

    // MARK: - Memory detail view (claude-mem plugin UI)

    @ViewBuilder
    private var memoryDetailView: some View {
        if !manager.memoryManager.isInstalled {
            memoryInstallView
        } else if manager.memoryManager.isLoading && manager.memoryManager.memories.isEmpty {
            VStack(spacing: 8) {
                ProgressView()
                Text("Loading memories...")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            memoryContentInner
        }
    }

    private var memoryInstallView: some View {
        VStack(spacing: 16) {
            Image(systemName: "brain")
                .shFont(32)
                .foregroundColor(Theme.accent)

            Text("claude-mem not installed")
                .shFont(13, weight: .medium)

            Text("Install the claude-mem plugin to give Claude persistent memory across sessions.")
                .shFont(11)
                .foregroundColor(Theme.inkTertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            SHCard {
                VStack(alignment: .leading, spacing: 8) {
                    SHLabel("In Claude Code, run:")
                    Text("/plugin marketplace add thedotmack/claude-mem")
                        .shFont(11.5, design: .monospaced)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.ink.opacity(0.03))
                        )
                    Text("/plugin install claude-mem")
                        .shFont(11.5, design: .monospaced)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.ink.opacity(0.03))
                        )
                    Text("Then restart Claude Code.")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
            }

            Button {
                manager.memoryManager.refresh()
            } label: {
                HStack(spacing: 4) {
                    if manager.memoryManager.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(manager.memoryManager.isLoading ? "Checking..." : "Check again")
                }
            }
            .shFont(11)
            .disabled(manager.memoryManager.isLoading)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding(.vertical, 8)
    }

    private enum MemorySection: String, CaseIterable {
        case list = "Memories"
        case activity = "Activity"
        case projects = "Projects"
    }

    private var memoryContentInner: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Stats cards
            HStack(spacing: 8) {
                SHStatCard(label: "Memories", value: "\(manager.memoryManager.stats.totalMemories)", sub: "\(manager.memoryManager.stats.recentCount) this week")
                SHStatCard(label: "Sessions", value: "\(manager.memoryManager.stats.totalSessions)", sub: "\(manager.memoryManager.stats.totalProjects) projects")
            }

            // Section picker + actions
            HStack(spacing: 6) {
                SegmentedTabs(
                    options: MemorySection.allCases,
                    selection: $memorySection,
                    label: \.rawValue
                )

                Spacer()

                // Export menu
                Menu {
                    Button {
                        let md = manager.memoryManager.exportAllAsMarkdown()
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(md, forType: .string)
                    } label: {
                        Label("Copy all as Markdown", systemImage: "doc.on.doc")
                    }
                    if let project = manager.memoryManager.selectedProject {
                        Button {
                            let md = manager.memoryManager.exportProjectAsMarkdown(project: project)
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(md, forType: .string)
                        } label: {
                            Label("Copy \(projectDisplayName(project)) as Markdown", systemImage: "folder")
                        }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Refresh
                Button {
                    manager.memoryManager.refresh()
                } label: {
                    if manager.memoryManager.isLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                    }
                }
                .buttonStyle(.plain)
                .disabled(manager.memoryManager.isLoading)
            }

            // Search + filter (only on list view)
            if memorySection == .list {
                memorySearchBar
            }

            // Content
            switch memorySection {
            case .list:
                memoryListView
            case .activity:
                memoryActivityView
            case .projects:
                memoryProjectsView
            }
        }
    }

    private var memorySearchBar: some View {
        HStack(spacing: 6) {
            SearchField(
                placeholder: "Search memories",
                text: Binding(
                    get: { manager.memoryManager.searchText },
                    set: { manager.memoryManager.searchText = $0 }
                )
            )
            .onSubmit { manager.memoryManager.refresh() }

            if !manager.memoryManager.projects.isEmpty {
                Menu {
                    Button("All projects") {
                        manager.memoryManager.selectedProject = nil
                        manager.memoryManager.refresh()
                    }
                    Divider()
                    ForEach(manager.memoryManager.projects, id: \.self) { project in
                        Button(projectDisplayName(project)) {
                            manager.memoryManager.selectedProject = project
                            manager.memoryManager.refresh()
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "folder")
                            .shFont(11)
                        Text(manager.memoryManager.selectedProject.map(projectDisplayName) ?? "All")
                            .shFont(11)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.groupFill)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
    }

    // MARK: - Memory list

    @ViewBuilder
    private var memoryListView: some View {
        if manager.memoryManager.memories.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray")
                    .shFont(20)
                    .foregroundColor(Theme.inkTertiary)
                Text("No memories found")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 100)
        } else {
            VStack(spacing: 6) {
                ForEach(manager.memoryManager.memories.prefix(30)) { memory in
                    memoryRow(memory)
                }
                if manager.memoryManager.memories.count > 30 {
                    Text("\(manager.memoryManager.memories.count - 30) more...")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func memoryRow(_ memory: ClaudeMemory) -> some View {
        SHCard {
            VStack(alignment: .leading, spacing: 4) {
                // Title + actions
                HStack(spacing: 4) {
                    // Type badge
                    Text(memory.type.uppercased())
                        .shFont(11, weight: .medium, design: .monospaced)
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Theme.accent.opacity(0.12))
                        )

                    if let title = memory.title {
                        Text(title)
                            .shFont(11, weight: .medium)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(memory.createdAt.formatted(date: .abbreviated, time: .omitted))
                        .shFont(11, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)

                    // Context menu actions
                    Menu {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(memory.toMarkdown(), forType: .string)
                        } label: {
                            Label("Copy as Markdown", systemImage: "doc.on.doc")
                        }
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(memory.text, forType: .string)
                        } label: {
                            Label("Copy text", systemImage: "doc.on.clipboard")
                        }
                        Divider()
                        Button(role: .destructive) {
                            manager.memoryManager.deleteMemory(id: memory.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                            .frame(width: 16, height: 16)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                // Subtitle
                if let subtitle = memory.subtitle {
                    Text(subtitle)
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                        .lineLimit(1)
                }

                // Narrative or text
                if let narrative = memory.narrative {
                    Text(narrative)
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                        .lineLimit(2)
                } else if memory.title == nil {
                    Text(memory.text)
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                        .lineLimit(2)
                }

                // Facts
                if !memory.facts.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(memory.facts.prefix(3), id: \.self) { fact in
                            HStack(alignment: .top, spacing: 4) {
                                Text("•")
                                    .shFont(11)
                                    .foregroundColor(Theme.accent)
                                Text(fact)
                                    .shFont(11)
                                    .lineLimit(1)
                            }
                        }
                        if memory.facts.count > 3 {
                            Text("+\(memory.facts.count - 3) more")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                // Files
                if !memory.allFiles.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                        ForEach(memory.allFiles.prefix(3), id: \.self) { file in
                            Button {
                                openFileInFinder(file)
                            } label: {
                                Text((file as NSString).lastPathComponent)
                                    .shFont(11, design: .monospaced)
                                    .foregroundColor(Theme.accent)
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                        }
                        if memory.allFiles.count > 3 {
                            Text("+\(memory.allFiles.count - 3)")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                // Tags row
                HStack(spacing: 4) {
                    if let project = memory.project {
                        memoryTag(projectDisplayName(project), icon: "folder")
                    }
                    if !memory.concepts.isEmpty {
                        ForEach(memory.concepts.prefix(2), id: \.self) { concept in
                            memoryTag(concept, icon: "tag")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Activity timeline

    private var memoryActivityView: some View {
        memoryActivityContent(
            activity: manager.memoryManager.dailyActivity
        )
    }

    private func memoryActivityContent(activity: [DailyActivity]) -> some View {
        let maxCount = activity.map(\.count).max() ?? 1
        let filled = filledActivity(activity)
        let total = activity.map(\.count).reduce(0, +)
        let activeDays = activity.filter { $0.count > 0 }.count

        return VStack(alignment: .leading, spacing: 8) {
            SHLabel("Last 30 days")

            if activity.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .shFont(20)
                        .foregroundColor(Theme.inkTertiary)
                    Text("No activity yet")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                // Activity bar chart
                SHCard {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .bottom, spacing: 2) {
                            ForEach(filled) { day in
                                VStack(spacing: 2) {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(day.count > 0 ? Theme.accent : Theme.muted)
                                        .frame(height: max(2, CGFloat(day.count) / CGFloat(maxCount) * 60))
                                }
                                .frame(maxWidth: .infinity)
                                .help("\(day.date.formatted(date: .abbreviated, time: .omitted)): \(day.count) observations")
                            }
                        }
                        .frame(height: 64)

                        HStack {
                            Text("30d ago")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                            Spacer()
                            Text("Today")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                HStack(spacing: 12) {
                    memoryStatItem(value: "\(total)", label: "observations")
                    memoryStatItem(value: "\(activeDays)", label: "active days")
                    memoryStatItem(value: String(format: "%.1f", Double(total) / max(1, Double(activeDays))), label: "avg/day")
                }
            }
        }
    }

    private func filledActivity(_ activity: [DailyActivity]) -> [DailyActivity] {
        guard let first = activity.first else { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.startOfDay(for: first.date)
        let lookup = Dictionary(uniqueKeysWithValues: activity.map {
            (calendar.startOfDay(for: $0.date), $0.count)
        })

        var result: [DailyActivity] = []
        var current = start
        while current <= today {
            result.append(DailyActivity(date: current, count: lookup[current] ?? 0))
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? today.addingTimeInterval(86400)
        }
        return result
    }

    private func memoryStatItem(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .shFont(13, weight: .medium, design: .monospaced)
            Text(label)
                .shFont(11)
                .foregroundColor(Theme.inkTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Project summaries

    @ViewBuilder
    private var memoryProjectsView: some View {
        if manager.memoryManager.projectSummaries.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "folder")
                    .shFont(20)
                    .foregroundColor(Theme.inkTertiary)
                Text("No projects found")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 100)
        } else {
            VStack(spacing: 6) {
                ForEach(manager.memoryManager.projectSummaries) { summary in
                    projectSummaryRow(summary)
                }
            }
        }
    }

    private func projectSummaryRow(_ summary: ProjectSummary) -> some View {
        SHCard {
            VStack(alignment: .leading, spacing: 6) {
                // Header
                HStack {
                    Image(systemName: "folder.fill")
                        .shFont(11)
                        .foregroundColor(Theme.accent)
                    Text(summary.displayName)
                        .shFont(11, weight: .medium)
                    Spacer()
                    Text("\(summary.totalObservations) obs")
                        .shFont(11, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }

                // Last active
                Text("Last active: \(summary.lastActive.formatted(date: .abbreviated, time: .omitted))")
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)

                // Key facts
                if !summary.allFacts.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Key facts")
                            .shFont(11, weight: .medium)
                            .foregroundColor(Theme.inkTertiary)
                        ForEach(summary.allFacts.prefix(5), id: \.self) { fact in
                            HStack(alignment: .top, spacing: 4) {
                                Text("•")
                                    .shFont(11)
                                    .foregroundColor(Theme.accent)
                                Text(fact)
                                    .shFont(11)
                                    .lineLimit(1)
                            }
                        }
                        if summary.allFacts.count > 5 {
                            Text("+\(summary.allFacts.count - 5) more facts")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                // Concepts
                if !summary.allConcepts.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(summary.allConcepts.prefix(4), id: \.self) { concept in
                            memoryTag(concept, icon: "tag")
                        }
                        if summary.allConcepts.count > 4 {
                            Text("+\(summary.allConcepts.count - 4)")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                // Files
                if !summary.allFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Files (\(summary.allFiles.count))")
                            .shFont(11, weight: .medium)
                            .foregroundColor(Theme.inkTertiary)
                        ForEach(summary.allFiles.prefix(5), id: \.self) { file in
                            Button {
                                openFileInFinder(file)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.text")
                                        .shFont(11)
                                    Text((file as NSString).lastPathComponent)
                                        .shFont(11, design: .monospaced)
                                        .lineLimit(1)
                                }
                                .foregroundColor(Theme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                        if summary.allFiles.count > 5 {
                            Text("+\(summary.allFiles.count - 5) more files")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }

                // Actions
                HStack(spacing: 8) {
                    Button {
                        manager.memoryManager.selectedProject = summary.project
                        memorySection = .list
                        manager.memoryManager.refresh()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "list.bullet")
                                .shFont(11)
                            Text("View memories")
                                .shFont(11)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.accent)

                    Button {
                        let md = manager.memoryManager.exportProjectAsMarkdown(project: summary.project)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(md, forType: .string)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.doc")
                                .shFont(11)
                            Text("Copy Markdown")
                                .shFont(11)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.accent)

                    Button {
                        openFileInFinder(summary.project)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "folder")
                                .shFont(11)
                            Text("Open in Finder")
                                .shFont(11)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.accent)
                }
            }
        }
    }

    // MARK: - Superpowers detail view

    private var superpowersDetailView: some View {
        superpowersDetailContent(
            sm: manager.superpowersManager
        )
    }

    private func superpowersDetailContent(sm: SuperpowersManager) -> some View {
        let skills = sm.skills
        let plans = sm.plans
        let specs = sm.specs

        return VStack(alignment: .leading, spacing: 12) {
            // Header stats
            HStack(spacing: 8) {
                SHStatCard(label: "Skills", value: "\(skills.count)", sub: "v\(sm.pluginVersion)")
                SHStatCard(label: "Plans", value: "\(plans.count)", sub: "\(specs.count) specs")
            }

            // Skills list
            SHLabel("Skills")
            VStack(spacing: 4) {
                ForEach(skills) { skill in
                    superpowersSkillRow(skill)
                }
            }

            // Plans
            if !plans.isEmpty {
                SHLabel("Plans")
                VStack(spacing: 4) {
                    ForEach(plans) { plan in
                        superpowersPlanRow(plan)
                    }
                }
            }

            // Specs
            if !specs.isEmpty {
                SHLabel("Specs")
                VStack(spacing: 4) {
                    ForEach(specs) { spec in
                        superpowersSpecRow(spec)
                    }
                }
            }
        }
    }

    private func superpowersSkillRow(_ skill: SuperpowersSkill) -> some View {
        SHCard {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(skill.displayName)
                        .shFont(11, weight: .medium)
                    Spacer()
                    memoryTag(skill.category, icon: "tag")
                }

                Text(skill.description)
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.text")
                            .shFont(11)
                        Text("\(skill.lineCount) lines")
                            .shFont(11)
                    }
                    .foregroundColor(Theme.inkTertiary)

                    if skill.supportingFiles > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.doc")
                                .shFont(11)
                            Text("+\(skill.supportingFiles) files")
                                .shFont(11)
                        }
                        .foregroundColor(Theme.inkTertiary)
                    }

                    Spacer()

                    Button {
                        openFileInFinder(skill.path)
                    } label: {
                        Image(systemName: "folder")
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func superpowersPlanRow(_ plan: SuperpowersPlan) -> some View {
        SHCard {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(plan.title)
                        .shFont(11, weight: .medium)
                        .lineLimit(1)
                    Spacer()
                    Text(plan.date)
                        .shFont(11, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }

                if plan.totalSteps > 0 {
                    HStack(spacing: 8) {
                        // Progress bar
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(Theme.muted)
                                    .frame(height: 4)
                                RoundedRectangle(cornerRadius: 2, style: .continuous)
                                    .fill(plan.progress >= 1 ? Theme.positive : Theme.accent)
                                    .frame(width: geo.size.width * plan.progress, height: 4)
                            }
                        }
                        .frame(height: 4)

                        Text("\(plan.completedSteps)/\(plan.totalSteps)")
                            .shFont(11, design: .monospaced)
                            .foregroundColor(Theme.inkTertiary)

                        Button {
                            openFileInFinder(plan.path)
                        } label: {
                            Image(systemName: "folder")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func superpowersSpecRow(_ spec: SuperpowersSpec) -> some View {
        SHCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(spec.title)
                        .shFont(11, weight: .medium)
                        .lineLimit(1)
                    Text(spec.date)
                        .shFont(11, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
                Spacer()
                Button {
                    openFileInFinder(spec.path)
                } label: {
                    Image(systemName: "folder")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Frontend Design detail view

    private var frontendDesignDetailView: some View {
        frontendDesignContent(fm: manager.frontendDesignManager)
    }

    private func frontendDesignContent(fm: FrontendDesignManager) -> some View {
        let principles = fm.principles
        let antiPatterns = fm.antiPatterns
        let tones = fm.tones

        return VStack(alignment: .leading, spacing: 12) {
            // Description
            Text(fm.description)
                .shFont(11)
                .foregroundColor(Theme.inkTertiary)
                .lineLimit(3)

            // Design principles
            SHLabel("Design Principles")
            VStack(spacing: 4) {
                ForEach(principles) { principle in
                    SHCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: principle.icon)
                                .shFont(12)
                                .foregroundColor(Theme.accent)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(principle.name)
                                    .shFont(11, weight: .medium)
                                Text(principle.description)
                                    .shFont(11)
                                    .foregroundColor(Theme.inkTertiary)
                                    .lineLimit(3)
                            }
                        }
                    }
                }
            }

            // Aesthetic tones
            SHLabel("Aesthetic Tones")
            SHCard {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 4)], spacing: 4) {
                    ForEach(tones, id: \.self) { tone in
                        Text(tone)
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Theme.muted)
                            )
                    }
                }
            }

            // Anti-patterns
            SHLabel("Anti-Patterns")
            SHCard {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(antiPatterns) { pattern in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "xmark.circle.fill")
                                .shFont(11)
                                .foregroundColor(Theme.critical.opacity(0.7))
                            Text(pattern.text)
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                    }
                }
            }

            // Cookbook link
            Button {
                NSWorkspace.shared.open(URL(string: "https://github.com/anthropics/claude-cookbooks/blob/main/coding/prompting_for_frontend_aesthetics.ipynb")!)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "book")
                        .shFont(11)
                    Text("Frontend Aesthetics Cookbook")
                        .shFont(11)
                }
                .foregroundColor(Theme.accent)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - GitHub plugin detail view

    private var githubDetailView: some View {
        githubDetailContent(gm: manager.githubPluginManager)
    }

    private func githubDetailContent(gm: GitHubPluginManager) -> some View {
        let tools = gm.tools
        let categories = gm.categories

        return VStack(alignment: .leading, spacing: 12) {
            // Auth status
            SHCard {
                HStack(spacing: 8) {
                    Image(systemName: gm.isAuthenticated ? "checkmark.shield.fill" : "exclamationmark.shield")
                        .shFont(14)
                        .foregroundColor(gm.isAuthenticated ? Theme.positive : Theme.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(gm.isAuthenticated ? "Authenticated" : "Token not found")
                            .shFont(11, weight: .medium)
                        Text(gm.isAuthenticated ? "GitHub MCP server ready" : "Set GITHUB_PERSONAL_ACCESS_TOKEN")
                            .shFont(10)
                            .foregroundColor(Theme.inkTertiary)
                    }
                    Spacer()
                    Text("\(tools.count) tools")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
            }

            // Tools by category
            ForEach(categories, id: \.self) { category in
                githubCategorySection(category: category, tools: tools.filter { $0.category == category })
            }
        }
    }

    private func githubCategorySection(category: String, tools: [GitHubTool]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: tools.first?.icon ?? "wrench")
                    .shFont(10)
                    .foregroundColor(Theme.accent)
                SHLabel(category)
                Text("(\(tools.count))")
                    .shFont(10)
                    .foregroundColor(Theme.inkTertiary)
            }

            SHCard {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(tools) { tool in
                        HStack(alignment: .top, spacing: 6) {
                            Text(tool.name)
                                .shFont(10, design: .monospaced)
                                .foregroundColor(Theme.accent)
                                .lineLimit(1)
                            Spacer()
                            Text(tool.description)
                                .shFont(10)
                                .foregroundColor(Theme.inkTertiary)
                                .lineLimit(1)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Generic plugin detail view

    private func genericPluginDetailView(_ detail: PluginDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            SHCard {
                HStack(spacing: 8) {
                    Image(systemName: detail.isInstalled ? "checkmark.circle.fill" : "circle")
                        .shFont(14)
                        .foregroundColor(detail.isInstalled ? Theme.positive : Theme.inkTertiary)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(detail.name)
                                .shFont(11, weight: .medium)
                            Text(detail.type.rawValue)
                                .shFont(10, design: .monospaced)
                                .foregroundColor(Theme.inkTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(Theme.muted)
                                )
                        }
                        Text(detail.description)
                            .shFont(10)
                            .foregroundColor(Theme.inkTertiary)
                            .lineLimit(2)
                    }
                }
            }

            // Features
            SHLabel("Features")
            VStack(spacing: 4) {
                ForEach(detail.features) { feature in
                    SHCard {
                        HStack(spacing: 8) {
                            Image(systemName: feature.icon)
                                .shFont(12)
                                .foregroundColor(Theme.accent)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.name)
                                    .shFont(11, weight: .medium)
                                Text(feature.description)
                                    .shFont(10)
                                    .foregroundColor(Theme.inkTertiary)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Discover view (plugin marketplace)

    private var discoverView: some View {
        VStack(alignment: .leading, spacing: 10) {
            SearchField(
                placeholder: "Search plugins",
                text: Binding(
                    get: { manager.pluginManager.searchText },
                    set: { manager.pluginManager.searchText = $0 }
                )
            )

            if !manager.pluginManager.categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        FilterChip(label: "All", isSelected: manager.pluginManager.selectedCategory == nil) {
                            manager.pluginManager.selectedCategory = nil
                        }
                        ForEach(manager.pluginManager.categories, id: \.self) { category in
                            FilterChip(label: category.capitalized, isSelected: manager.pluginManager.selectedCategory == category) {
                                manager.pluginManager.selectedCategory = category
                            }
                        }
                    }
                }
            }

            let plugins = manager.pluginManager.filteredPlugins
            if manager.pluginManager.isLoading && manager.pluginManager.availablePlugins.isEmpty {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading plugins…")
                        .shFont(11)
                        .foregroundColor(Theme.inkTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
            } else if plugins.isEmpty {
                MessageState(
                    icon: "magnifyingglass",
                    title: "No plugins found",
                    message: "Try another search or category.",
                    verticalPadding: 24
                )
            } else {
                InsetGroup {
                    ForEach(Array(plugins.enumerated()), id: \.element.id) { index, plugin in
                        if index > 0 { GroupDivider() }
                        marketplaceRow(plugin)
                    }
                }
            }
        }
    }

    private func marketplaceRow(_ plugin: MarketplacePlugin) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PluginIconTile(icon: Self.pluginIcon(for: plugin.id), isHighlighted: false)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(plugin.name)
                        .shFont(12, weight: .medium)
                        .lineLimit(1)
                    Text("v\(plugin.version)")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
                Text(plugin.description)
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.metaLine(plugin))
                    .shFont(10)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            pluginActionButton(plugin)
        }
        .padding(.vertical, 10)
    }

    /// "Development · 12.3k installs · claude-plugins-official". The count is left
    /// out when it is 0: that means Claude Code hasn't cached counts, not no installs.
    static func metaLine(_ plugin: MarketplacePlugin) -> String {
        let installs = plugin.installCount > 0
            ? "\(PluginManager.formatInstallCount(plugin.installCount)) installs"
            : nil
        return [plugin.displayCategory.capitalized, installs, plugin.marketplace]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    @ViewBuilder
    private func pluginActionButton(_ plugin: MarketplacePlugin) -> some View {
        if manager.pluginManager.isInstalling == plugin.id {
            ProgressView()
                .controlSize(.small)
                .frame(width: 60)
        } else if plugin.isInstalled {
            HStack(spacing: 3) {
                Image(systemName: "checkmark")
                    .shFont(10, weight: .medium)
                Text("Installed")
                    .shFont(11, weight: .medium)
            }
            .foregroundColor(Theme.inkTertiary)
            .padding(.top, 2)
        } else {
            SHButton(label: "Install", style: .outline) {
                manager.pluginManager.installPlugin(plugin)
            }
        }
    }

    // MARK: - Installed plugins view

    @ViewBuilder
    private var installedPluginsView: some View {
        let installed = manager.pluginManager.installedPlugins
        let featured = installed.filter { Self.pluginsWithUI.contains($0.id) }
        let others = installed.filter { !Self.pluginsWithUI.contains($0.id) }

        if installed.isEmpty {
            VStack(spacing: 12) {
                MessageState(
                    icon: "puzzlepiece.extension",
                    title: "No plugins installed",
                    message: "Browse Discover to add plugins to Claude Code.",
                    verticalPadding: 24
                )
                SHButton(label: "Browse plugins", icon: "sparkle.magnifyingglass", style: .outline) {
                    extensionsSection = .discover
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if !featured.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionHeader(title: "With in-app views")
                        InsetGroup {
                            ForEach(Array(featured.enumerated()), id: \.element.id) { index, plugin in
                                if index > 0 { GroupDivider() }
                                featuredPluginRow(plugin)
                            }
                        }
                    }
                }
                if !others.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionHeader(title: featured.isEmpty ? "Installed" : "Other plugins")
                        InsetGroup {
                            ForEach(Array(others.enumerated()), id: \.element.id) { index, plugin in
                                if index > 0 { GroupDivider() }
                                installedPluginRow(plugin)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Featured plugin row (plugins with custom UI in the app)

    /// Refresh the manager behind a plugin's in-app view, then open it.
    private func openDetail(_ plugin: MarketplacePlugin) {
        switch plugin.id {
        case "claude-mem@thedotmack": manager.memoryManager.refresh()
        case "superpowers@claude-plugins-official": manager.superpowersManager.refresh()
        case "frontend-design@claude-plugins-official": manager.frontendDesignManager.refresh()
        case "github@claude-plugins-official": manager.githubPluginManager.refresh()
        default: manager.genericPluginManager.refresh()
        }
        openPluginDetail = plugin.id
    }

    private func featuredPluginRow(_ plugin: MarketplacePlugin) -> some View {
        HStack(spacing: 10) {
            Button {
                openDetail(plugin)
            } label: {
                HStack(spacing: 10) {
                    PluginIconTile(icon: Self.pluginIcon(for: plugin.id), isHighlighted: plugin.isEnabled)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(plugin.name)
                                .shFont(12, weight: .medium)
                                .foregroundColor(Theme.ink)
                                .lineLimit(1)
                            Text("v\(plugin.installedVersion ?? plugin.version)")
                                .shFont(10, design: .monospaced)
                                .foregroundColor(Theme.inkTertiary)
                        }
                        Text(plugin.description)
                            .shFont(11)
                            .foregroundColor(Theme.inkTertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .shFont(10, weight: .medium)
                        .foregroundColor(Theme.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open \(plugin.name)")

            enabledToggle(plugin)
        }
        .padding(.vertical, 8)
        .opacity(plugin.isEnabled ? 1 : 0.6)
    }

    static func pluginIcon(for pluginId: String) -> String {
        switch pluginId {
        case "claude-mem@thedotmack": return "brain"
        case "superpowers@claude-plugins-official": return "bolt.fill"
        case "frontend-design@claude-plugins-official": return "paintbrush.fill"
        case "github@claude-plugins-official": return "arrow.triangle.branch"
        case "swift-lsp@claude-plugins-official": return "swift"
        case "code-review@claude-plugins-official": return "eye"
        case "code-simplifier@claude-plugins-official": return "wand.and.stars"
        case "context7@claude-plugins-official": return "book.closed"
        case "playwright@claude-plugins-official": return "theatermasks"
        default: return "puzzlepiece.extension"
        }
    }

    private func enabledToggle(_ plugin: MarketplacePlugin) -> some View {
        Toggle("", isOn: Binding(
            get: { plugin.isEnabled },
            set: { manager.pluginManager.togglePlugin(plugin, enabled: $0) }
        ))
        .toggleStyle(.switch)
        .controlSize(.mini)
        .labelsHidden()
        .help(plugin.isEnabled ? "Disable \(plugin.name)" : "Enable \(plugin.name)")
    }

    // MARK: - Regular installed plugin row

    private func installedPluginRow(_ plugin: MarketplacePlugin) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PluginIconTile(icon: Self.pluginIcon(for: plugin.id), isHighlighted: false)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(plugin.name)
                        .shFont(12, weight: .medium)
                        .lineLimit(1)
                    Text("v\(plugin.installedVersion ?? plugin.version)")
                        .shFont(10, design: .monospaced)
                        .foregroundColor(Theme.inkTertiary)
                }
                Text(plugin.description)
                    .shFont(11)
                    .foregroundColor(Theme.inkTertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    if let installed = plugin.installedVersion, installed != plugin.version {
                        Button {
                            manager.pluginManager.updatePlugin(plugin)
                        } label: {
                            Label("Update to v\(plugin.version)", systemImage: "arrow.up.circle.fill")
                                .shFont(11, weight: .medium)
                                .foregroundColor(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                    if manager.pluginManager.isInstalling == plugin.id {
                        ProgressView().controlSize(.mini)
                    } else {
                        Button {
                            pluginPendingUninstall = plugin
                        } label: {
                            Label("Uninstall", systemImage: "trash")
                                .shFont(11)
                                .foregroundColor(Theme.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 8)

            enabledToggle(plugin)
        }
        .padding(.vertical, 10)
    }

    // MARK: - Memory helpers

    private func memoryTag(_ text: String, icon: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: icon)
                .shFont(11)
            Text(text)
                .shFont(11)
                .lineLimit(1)
        }
        .foregroundColor(Theme.inkTertiary)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Theme.muted)
        )
    }

    private func projectDisplayName(_ path: String) -> String {
        (path as NSString).lastPathComponent
    }

    private func openFileInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        if FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            // Try to open parent directory
            let parent = url.deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: parent.path) {
                NSWorkspace.shared.activateFileViewerSelecting([parent])
            }
        }
    }

}
