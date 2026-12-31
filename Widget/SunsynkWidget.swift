import SwiftUI
import WidgetKit

struct StatsEntry: TimelineEntry {
    let date: Date
    let configuration: StatsIntent
    let snapshot: Snapshot
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsEntry(date: .now, configuration: StatsIntent(), snapshot: Snapshot())
    }

    func snapshot(for configuration: StatsIntent, in context: Context) async -> StatsEntry {
        if context.isPreview {
            let demo = Snapshot(values: ["soc": 72, "house": 840, "solar": 2600, "battery": -1600,
                                         "grid": -100, "volts": 53.1], error: "Preview")
            return StatsEntry(date: .now, configuration: configuration, snapshot: demo)
        }
        let reading = (try? await Bridge.fetch()) ?? Snapshot(error: "Open Sunsynk")
        return StatsEntry(date: .now, configuration: configuration, snapshot: reading)
    }

    func timeline(for configuration: StatsIntent, in context: Context) async -> Timeline<StatsEntry> {
        let current = await snapshot(for: configuration, in: context)
        var entries = [current]
        if current.snapshot.error == nil, let date = current.snapshot.updated {
            // Leave a stale indication even if macOS defers the next refresh.
            entries.append(StatsEntry(date: date.addingTimeInterval(360), configuration: configuration,
                                      snapshot: current.snapshot.stale()))
        }
        return Timeline(entries: entries, policy: .after(.now.addingTimeInterval(300)))
    }
}

struct StatsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatsEntry

    var body: some View {
        let data = entry.snapshot
        let stats = entry.configuration.stats(for: family)
        let columns = family == .systemSmall ? 1 : 2
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: columns),
                      alignment: .leading, spacing: family == .systemLarge ? 22 : 10) {
                ForEach(stats.indices, id: \.self) { index in
                    let stat = stats[index]
                    let value = data.values[stat.rawValue]
                    VStack(alignment: .leading, spacing: 2) {
                        Label(stat.title(value), systemImage: stat.symbol)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                        Text(stat.format(value))
                            .font(.title2.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            if let error = data.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption2).foregroundStyle(.orange).lineLimit(1).minimumScaleFactor(0.75)
            } else if let updated = data.updated {
                Text("Updated \(updated, style: .time)").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct SunsynkWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Bridge.kind, intent: StatsIntent.self, provider: Provider()) { entry in
            StatsView(entry: entry)
        }
        .configurationDisplayName("Sunsynk Inverter")
        .description("Choose readings from your local Sunsynk inverter.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
