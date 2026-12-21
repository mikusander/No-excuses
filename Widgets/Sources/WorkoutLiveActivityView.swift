import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutLiveActivityWidget: Widget {
    private let accent = Color(red: 1.0, green: 0.369, blue: 0.0)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            // Lock Screen / Banner
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(context.attributes.workoutName, systemImage: "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                    Spacer()
                    let now = Date()
                    if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                        Text(timerInterval: now...endDate, countsDown: true)
                            .font(.title3.monospacedDigit().weight(.black))
                            .foregroundStyle(.white)
                    } else {
                        Text(context.state.phase == .rest && context.state.isPaused ? "IN PAUSA" : phaseLabel(context.state.phase))
                            .font(.caption.weight(.black))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                Text(context.state.exerciseName)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(context.state.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ProgressView(value: min(1.0, max(0.0, context.state.progressFraction)))
                    .tint(accent)
            }
            .padding(14)
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(phaseLabel(context.state.phase), systemImage: "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    let now = Date()
                    if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                        Text(timerInterval: now...endDate, countsDown: true)
                            .font(.headline.monospacedDigit().weight(.black))
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.exerciseName)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(context.state.subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        ProgressView(value: min(1.0, max(0.0, context.state.progressFraction)))
                            .tint(accent)
                    }
                }
            } compactLeading: {
                Image(systemName: "flame.fill")
                    .foregroundStyle(accent)
            } compactTrailing: {
                let now = Date()
                if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                    Text(timerInterval: now...endDate, countsDown: true)
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .frame(maxWidth: 44)
                } else {
                    Text("\(Int((context.state.progressFraction * 100).rounded()))%")
                        .font(.caption2.monospacedDigit().weight(.bold))
                }
            } minimal: {
                Image(systemName: "flame.fill")
                    .foregroundStyle(accent)
            }
        }
    }

    private func phaseLabel(_ phase: WorkoutActivityAttributes.Phase) -> String {
        switch phase {
        case .work: return "IN CORSO"
        case .rest: return "RECUPERO"
        case .emom: return "EMOM"
        }
    }
}
