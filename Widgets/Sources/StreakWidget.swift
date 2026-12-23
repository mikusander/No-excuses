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
                streakDays: 3,
                weeklyCompletedDays: [true, true, false, true, false, false, false],
                weeklyGoalDays: 4,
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
                .widgetURL(entry.snapshot.widgetDeepLinkURL)
        }
        .configurationDisplayName("Obiettivo Settimanale")
        .description("Mostra i progressi della settimana, l'obiettivo settimanale e la prossima scheda consigliata.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    private let accent = Color(red: 1.0, green: 0.369, blue: 0.0)
    private let successGreen = Color(red: 0.188, green: 0.820, blue: 0.345)
    private let dayLabels = ["L", "M", "M", "G", "V", "S", "D"]

    private var snap: SharedWidgetSnapshot { entry.snapshot }
    private var done: Int { snap.weeklyCompletedCount }
    private var goal: Int { snap.clampedWeeklyGoalDays }
    private var progress: Double { snap.weeklyGoalProgress }
    private var highlightColor: Color { snap.isWeeklyGoalMet ? successGreen : accent }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "figure.strengthtraining.traditional")
            } currentValueLabel: {
                Text("\(done)/\(goal)")
                    .font(.caption2.monospacedDigit().weight(.black))
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: snap.isWeeklyGoalMet ? "checkmark.seal.fill" : "target")
                        .font(.caption.weight(.bold))
                    Text("Settimana \(done)/\(goal)")
                        .font(.headline.monospacedDigit().weight(.bold))
                        .lineLimit(1)
                }
                Gauge(value: progress) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinearCapacity)
                Text(snap.recommendedSchedaName ?? "Apri calendario")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("SETTIMANA")
                        .font(.system(size: 10, weight: .black))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(done)")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(snap.isWeeklyGoalMet ? successGreen : .white)
                        Text("/\(goal)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()

                    Text(snap.isWeeklyGoalMet ? "Obiettivo raggiunto" : "giorni questa settimana")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(snap.isWeeklyGoalMet ? successGreen : .secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Label(snap.recommendedSchedaName ?? "Calendario", systemImage: snap.recommendedSchedaName != nil ? "play.fill" : "calendar")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 12) {
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { idx in
                            let isDone = idx < snap.weeklyCompletedDays.count && snap.weeklyCompletedDays[idx]
                            VStack(spacing: 5) {
                                Circle()
                                    .fill(isDone ? highlightColor : Color.white.opacity(0.15))
                                    .frame(width: 15, height: 15)
                                Text(dayLabels[idx])
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(isDone ? .white : .secondary)
                            }
                        }
                    }

                    ProgressView(value: progress)
                        .tint(highlightColor)
                        .scaleEffect(x: 1, y: 1.35, anchor: .center)
                        .frame(width: 141)
                }
            }
            .padding(.horizontal, 4)

        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    Text("SETTIMANA")
                        .font(.system(size: 10, weight: .black))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if snap.isWeeklyGoalMet {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(successGreen)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(done)")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundStyle(snap.isWeeklyGoalMet ? successGreen : .white)
                    Text("/\(goal)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .monospacedDigit()

                ProgressView(value: progress)
                    .tint(highlightColor)

                Spacer(minLength: 2)

                Label(snap.recommendedSchedaName ?? "Calendario", systemImage: snap.recommendedSchedaName != nil ? "play.fill" : "calendar")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
