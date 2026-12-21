import SwiftUI
import WidgetKit

struct StreakEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedWidgetSnapshot
}

struct StreakTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry {
        StreakEntry(
            date: Date(),
            snapshot: SharedWidgetSnapshot(
                streakDays: 5,
                weeklyCompletedDays: [true, true, false, true, false, false, false],
                recommendedSchedaId: 1,
                recommendedSchedaName: "Push Day",
                updatedAt: Date()
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        let snap =
            AppGroupStore.load(SharedWidgetSnapshot.self, fileName: SharedWidgetSnapshot.fileName)
            ?? .placeholder
        completion(StreakEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let snap =
            AppGroupStore.load(SharedWidgetSnapshot.self, fileName: SharedWidgetSnapshot.fileName)
            ?? .placeholder
        let entry = StreakEntry(date: Date(), snapshot: snap)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct StreakWidget: Widget {
    let kind = "NoExcusesStreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StreakTimelineProvider()) { entry in
            StreakWidgetView(entry: entry)
                .containerBackground(Color.black, for: .widget)
        }
        .configurationDisplayName("Serie e Prossima Scheda")
        .description("Mostra la tua serie attiva, la settimana corrente e la prossima scheda consigliata.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    private let accent = Color(red: 1.0, green: 0.369, blue: 0.0)
    private let dayLabels = ["L", "M", "M", "G", "V", "S", "D"]

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "flame.fill")
                        .font(.caption)
                    Text("\(entry.snapshot.streakDays)")
                        .font(.headline.monospacedDigit().weight(.black))
                }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                    Text("\(entry.snapshot.streakDays) giorni")
                        .font(.headline.weight(.bold))
                }
                if let name = entry.snapshot.recommendedSchedaName {
                    Text(name)
                        .font(.caption)
                        .lineLimit(1)
                }
            }
        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(accent)
                        Text("\(entry.snapshot.streakDays)")
                            .font(.system(size: 32, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text(entry.snapshot.streakDays == 1 ? "giorno di serie" : "giorni di serie")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let name = entry.snapshot.recommendedSchedaName {
                        Text(name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(accent)
                            .lineLimit(1)
                    }
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { idx in
                        let done = idx < entry.snapshot.weeklyCompletedDays.count && entry.snapshot.weeklyCompletedDays[idx]
                        VStack(spacing: 4) {
                            Circle()
                                .fill(done ? accent : Color.white.opacity(0.15))
                                .frame(width: 14, height: 14)
                            Text(dayLabels[idx])
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(done ? .white : .secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.title3)
                        .foregroundStyle(accent)
                    Text("\(entry.snapshot.streakDays)")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }
                Text(entry.snapshot.streakDays == 1 ? "giorno attivo" : "giorni attivi")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let name = entry.snapshot.recommendedSchedaName {
                    Text(name)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                        .lineLimit(2)
                } else {
                    Text("No Excuses")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
