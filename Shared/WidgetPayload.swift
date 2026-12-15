// WidgetPayload.swift
// What the app hands the desktop widget through the shared app group: one
// section per subscription provider, each with its labelled gauges. Compiled
// into both the app and the widget extension so the two agree on the format.

import Foundation

struct WidgetPayload: Codable, Equatable {
    struct Gauge: Codable, Equatable {
        let label: String
        let utilization: Double   // 0-100
    }

    struct Section: Codable, Equatable {
        /// ProviderID raw value ("anthropic", "openai", "gemini").
        let provider: String
        let name: String
        let gauges: [Gauge]
    }

    let sections: [Section]
    let todayCost: Double
    let todayMessages: Int
    let updatedAt: Date

    static let appGroup = "group.com.lcharvol.claude-god"
    static let defaultsKey = "widgetPayload"

    /// Sections that have at least one gauge to draw.
    var visibleSections: [Section] { sections.filter { !$0.gauges.isEmpty } }

    func encoded() -> Data? {
        try? JSONEncoder().encode(self)
    }

    static func decode(_ data: Data) -> WidgetPayload? {
        try? JSONDecoder().decode(WidgetPayload.self, from: data)
    }
}
