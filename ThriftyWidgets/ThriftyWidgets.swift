import SwiftUI
import WidgetKit
import AppIntents

enum BudgetWidgetAppearance: String, AppEnum {
    case automatic, light, dark
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Appearance"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "Automatic", .light: "Light", .dark: "Dark"
    ]
    var presentation: WidgetBudgetAppearance { WidgetBudgetAppearance(rawValue: rawValue) ?? .automatic }
}

enum BudgetWidgetAmount: String, AppEnum {
    case left, spent
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Amount"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .left: "Amount Left", .spent: "Amount Spent"
    ]
    var presentation: WidgetBudgetAmount { self == .left ? .left : .spent }
}

struct BudgetWidgetConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Budget widget"
    static var description = IntentDescription("Choose the amount and appearance of your spending widget.")
    @Parameter(title: "Appearance", default: .automatic)
    var appearance: BudgetWidgetAppearance
    @Parameter(title: "Show", default: .left)
    var amount: BudgetWidgetAmount
}

struct BudgetWidgetEntry: TimelineEntry {
    var date: Date
    var budget: WidgetBudget?
    var appearance: WidgetBudgetAppearance = .automatic
    var amount: WidgetBudgetAmount = .left
}

private func entry(date: Date, snapshot: WidgetBudgetSnapshot?, appearance: WidgetBudgetAppearance = .automatic,
                   amount: WidgetBudgetAmount = .left) -> BudgetWidgetEntry {
    BudgetWidgetEntry(date: date, budget: snapshot?.budget(at: date), appearance: appearance, amount: amount)
}

struct HomeBudgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BudgetWidgetEntry {
        entry(date: Date(), snapshot: .example())
    }
    func snapshot(for configuration: BudgetWidgetConfiguration, in context: Context) async -> BudgetWidgetEntry {
        let snapshot = context.isPreview ? WidgetBudgetSnapshot.example() : try? WidgetBudgetStore.shared.read()
        return entry(date: Date(), snapshot: snapshot, appearance: configuration.appearance.presentation, amount: configuration.amount.presentation)
    }
    func timeline(for configuration: BudgetWidgetConfiguration, in context: Context) async -> Timeline<BudgetWidgetEntry> {
        let snapshot = try? WidgetBudgetStore.shared.read()
        let entries = WidgetBudgetTimeline.dates(from: Date()).map {
            entry(date: $0, snapshot: snapshot, appearance: configuration.appearance.presentation, amount: configuration.amount.presentation)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct AccessoryBudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetWidgetEntry {
        entry(date: Date(), snapshot: .example())
    }
    func getSnapshot(in context: Context, completion: @escaping (BudgetWidgetEntry) -> Void) {
        completion(entry(date: Date(), snapshot: context.isPreview ? .example() : try? WidgetBudgetStore.shared.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetWidgetEntry>) -> Void) {
        let snapshot = try? WidgetBudgetStore.shared.read()
        completion(Timeline(entries: WidgetBudgetTimeline.dates(from: Date()).map {
            entry(date: $0, snapshot: snapshot)
        }, policy: .atEnd))
    }
}

struct HomeBudgetWidgetView: View {
    var entry: BudgetWidgetEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    private var layout: WidgetBudgetLayout {
        switch family { case .systemSmall: return .small; case .systemLarge: return .large; default: return .medium }
    }
    var body: some View {
        WidgetBudgetView(budget: entry.budget, layout: layout, appearance: entry.appearance, amount: entry.amount)
            .padding(family == .systemSmall ? 12 : 14)
            .containerBackground(for: .widget) {
                entry.appearance.scheme(systemScheme) == .dark ? Color(white: 0.14) : .white
            }
            .widgetURL(URL(string: "thrifty://summary"))
    }
}

struct SpendingBudgetWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ThriftyBudget", intent: BudgetWidgetConfiguration.self, provider: HomeBudgetProvider()) { entry in
            HomeBudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Spending budget")
        .description("Your remaining budget, daily allowance, and latest purchases.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct RemainingBudgetRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ThriftyBudgetRing", provider: AccessoryBudgetProvider()) { entry in
            WidgetBudgetView(budget: entry.budget, layout: .circular)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "thrifty://summary"))
        }
        .configurationDisplayName("Budget ring — Left")
        .description("A ring with the amount left in your budget.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct RemainingBudgetInlineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ThriftyBudgetInline", provider: AccessoryBudgetProvider()) { entry in
            WidgetBudgetView(budget: entry.budget, layout: .inline)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "thrifty://summary"))
        }
        .configurationDisplayName("Budget balance — Left")
        .description("The amount left in your budget at a glance.")
        .supportedFamilies([.accessoryInline])
    }
}

struct SpentBudgetRingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ThriftyBudgetRingSpent", provider: AccessoryBudgetProvider()) { entry in
            WidgetBudgetView(budget: entry.budget, layout: .circular, amount: .spent)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "thrifty://summary"))
        }
        .configurationDisplayName("Budget ring — Spent")
        .description("A ring with the amount spent this month.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct SpentBudgetInlineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ThriftyBudgetInlineSpent", provider: AccessoryBudgetProvider()) { entry in
            WidgetBudgetView(budget: entry.budget, layout: .inline, amount: .spent)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "thrifty://summary"))
        }
        .configurationDisplayName("Budget balance — Spent")
        .description("The amount spent this month at a glance.")
        .supportedFamilies([.accessoryInline])
    }
}

@main
struct ThriftyWidgets: WidgetBundle {
    var body: some Widget {
        SpendingBudgetWidget()
        RemainingBudgetRingWidget()
        RemainingBudgetInlineWidget()
        SpentBudgetRingWidget()
        SpentBudgetInlineWidget()
    }
}
