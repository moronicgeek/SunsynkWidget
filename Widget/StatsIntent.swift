import AppIntents
import WidgetKit

/// What shows up under right-click > Edit Widget.
struct StatsIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose stats"
    static let description = IntentDescription("Pick which inverter values this widget shows.")

    @Parameter(title: "Stat 1", default: .batterySoc) var stat1: Stat
    @Parameter(title: "Stat 2", default: .houseNow) var stat2: Stat
    @Parameter(title: "Stat 3 (medium/large)", default: .solarNow) var stat3: Stat
    @Parameter(title: "Stat 4 (medium/large)", default: .batteryPower) var stat4: Stat
    @Parameter(title: "Stat 5 (large)", default: .gridNow) var stat5: Stat
    @Parameter(title: "Stat 6 (large)", default: .batteryVoltage) var stat6: Stat

    func stats(for family: WidgetFamily) -> [Stat] {
        let all = [stat1, stat2, stat3, stat4, stat5, stat6]
        let count = switch family {
        case .systemSmall: 2
        case .systemMedium: 4
        default: 6
        }
        return all.prefix(count).filter { $0 != .empty }
    }
}
