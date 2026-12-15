// DayTimelineView.swift
// Timeline tab: one day at a time. The day's spend is the hero, a 24-hour strip
// shows when each session ran, and sessions expand to their messages.
// (Named DayTimelineView to avoid clashing with SwiftUI's TimelineView.)

import SwiftUI

struct DayTimelineView: View {
    @ObservedObject var manager: UsageManager
    @State private var expandedSessions: Set<String> = []

    /// Categorical palette for projects. Avoids green/orange/red, which mean status here.
    static let projectPalette: [Color] = [
        Theme.accent, .blue, .teal, .pink, .indigo, .cyan, .mint, .brown,
    ]

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE d MMM"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            dayNavigator

            if manager.isLoadingTimeline {
                loadingState
            } else if manager.displayedTimelineSessions.isEmpty {
                emptyState
            } else {
                hero
                DayStrip(sessions: manager.displayedTimelineSessions, day: manager.timelineDate)
                sessionsSection
            }
        }
    }

    // MARK: - Pure helpers

    static func projectColor(_ session: TimelineSession) -> Color {
        projectPalette[abs(session.projectColor) % projectPalette.count]
    }

    static func dayTitle(_ date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return dayFormatter.string(from: date)
    }

    /// "3h 20m" of summed session time.
    static func activeTimeLabel(_ sessions: [TimelineSession]) -> String {
        let minutes = Int(sessions.map(\.duration).reduce(0, +)) / 60
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }

    // MARK: - Navigator

    private var isToday: Bool { Calendar.current.isDateInToday(manager.timelineDate) }

    private var dayNavigator: some View {
        HStack(spacing: 8) {
            SHIconButton(icon: "chevron.left") {
                manager.timelineGoToPreviousDay()
            }
            .help("Previous day")

            Spacer()

            VStack(spacing: 0) {
                Text(Self.dayTitle(manager.timelineDate))
                    .shFont(13, weight: .semibold)
                if !isToday {
                    Text(manager.timelineDate.formatted(date: .abbreviated, time: .omitted))
                        .shFont(10)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            SHIconButton(icon: "chevron.right") {
                manager.timelineGoToNextDay()
            }
            .disabled(isToday)
            .opacity(isToday ? 0.35 : 1)
            .help("Next day")
        }
    }

    // MARK: - States

    private var loadingState: some View {
        VStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Reading sessions…")
                .shFont(11)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "moon.zzz")
                .shFont(26, weight: .light)
                .foregroundColor(.secondary)
            Text(isToday ? "No sessions yet today" : "No sessions that day")
                .shFont(13, weight: .semibold)
            Text("Use the arrows to browse other days.")
                .shFont(11)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: - Hero

    private var hero: some View {
        let sessions = manager.displayedTimelineSessions
        let totalCost = sessions.map(\.cost).reduce(0, +)
        let totalMessages = sessions.map(\.messageCount).reduce(0, +)

        return VStack(alignment: .leading, spacing: 2) {
            Text("Spent")
                .shFont(11, weight: .medium)
                .foregroundColor(.secondary)
            Text(Format.cost(totalCost))
                .shFont(32, weight: .bold, design: .rounded)
                .contentTransition(.numericText())
            Text("\(sessions.count) sessions · \(totalMessages) msgs · \(Self.activeTimeLabel(sessions)) active")
                .shFont(11)
                .foregroundColor(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Sessions

    private var sessionsSection: some View {
        let sessions = manager.displayedTimelineSessions
        return VStack(alignment: .leading, spacing: 6) {
            SectionHeader(title: "Sessions")
            InsetGroup {
                ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                    if index > 0 { GroupDivider() }
                    SessionRow(
                        session: session,
                        tint: Self.projectColor(session),
                        isExpanded: expandedSessions.contains(session.id)
                    ) {
                        withAnimation(.easeOut(duration: 0.15)) {
                            expandedSessions = expandedSessions.symmetricDifference([session.id])
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Day strip

/// 24-hour track with one block per session, placed by start/end time.
private struct DayStrip: View {
    let sessions: [TimelineSession]
    let day: Date

    private static let trackHeight: CGFloat = 18
    private static let minBlockWidth: CGFloat = 3
    private static let hourMarks = [0, 6, 12, 18, 24]
    private static let secondsPerDay: TimeInterval = 24 * 3600

    /// Start and end of `session` as fractions (0...1) of `day`, clamped for sessions crossing midnight.
    static func span(of session: TimelineSession, in day: Date, calendar: Calendar = .current) -> (start: Double, end: Double) {
        let dayStart = calendar.startOfDay(for: day)
        let fraction = { (date: Date) in
            min(max(date.timeIntervalSince(dayStart) / secondsPerDay, 0), 1)
        }
        return (fraction(session.startTime), fraction(session.endTime))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Theme.groupFill)
                    // Faint hour guides every 6h
                    ForEach(Self.hourMarks.dropFirst().dropLast(), id: \.self) { hour in
                        Rectangle()
                            .fill(Theme.border)
                            .frame(width: 1)
                            .offset(x: geo.size.width * CGFloat(hour) / 24)
                    }
                    ForEach(sessions) { session in
                        let span = Self.span(of: session, in: day)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(DayTimelineView.projectColor(session).opacity(0.85))
                            .frame(
                                width: max(Self.minBlockWidth, geo.size.width * CGFloat(span.end - span.start)),
                                height: Self.trackHeight - 6
                            )
                            .offset(x: geo.size.width * CGFloat(span.start))
                            .help("\(session.projectName) · \(session.timeRangeLabel) · \(Format.cost(session.cost))")
                    }
                }
            }
            .frame(height: Self.trackHeight)

            HStack(spacing: 0) {
                ForEach(Self.hourMarks, id: \.self) { hour in
                    Text(String(format: "%02d", hour % 24))
                        .shFont(9, design: .monospaced)
                        .foregroundColor(.secondary)
                    if hour != Self.hourMarks.last { Spacer(minLength: 0) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sessions.count) sessions across the day")
    }
}

// MARK: - Session row

private struct SessionRow: View {
    let session: TimelineSession
    let tint: Color
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(tint)
                        .frame(width: 3)
                        .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(session.projectName)
                                .shFont(12, weight: .medium)
                                .lineLimit(1)
                            Text(session.timeRangeLabel)
                                .shFont(10, design: .monospaced)
                                .foregroundColor(.secondary)
                        }
                        Text(session.topic)
                            .shFont(11)
                            .foregroundColor(.secondary)
                            .lineLimit(isExpanded ? 3 : 1)
                        Text("\(session.durationLabel) · \(session.messageCount) msgs · \(session.primaryModel)")
                            .shFont(10)
                            .foregroundColor(.secondary)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(Format.cost(session.cost))
                            .shFont(12, weight: .semibold, design: .monospaced)
                        Image(systemName: "chevron.right")
                            .shFont(10, weight: .semibold)
                            .foregroundColor(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Hide messages" : "Show messages")

            if isExpanded {
                VStack(spacing: 0) {
                    ForEach(session.messages) { message in
                        MessageRow(message: message)
                    }
                }
                .padding(.leading, 11)
                .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Message row

private struct MessageRow: View {
    let message: TimelineMessage

    var body: some View {
        HStack(spacing: 8) {
            Text(message.timeLabel)
                .shFont(10, design: .monospaced)
                .foregroundColor(.secondary)
                .frame(width: 36, alignment: .leading)

            Circle()
                .fill(Theme.modelColor(message.model))
                .frame(width: 6, height: 6)
                .help(message.shortModel)

            Text(message.topic)
                .shFont(11)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(String(format: "$%.4f", message.cost))
                .shFont(10, design: .monospaced)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(message.timeLabel), \(message.shortModel), \(message.topic)")
    }
}
