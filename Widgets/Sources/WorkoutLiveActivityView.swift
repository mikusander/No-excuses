import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            let tint = phaseColor(context.state.phase)
            let icon = phaseIcon(context.state.phase)
            let progress = min(1.0, max(0.0, context.state.progressFraction))

            // Lock Screen / Banner
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Label(context.attributes.workoutName, systemImage: icon)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                        .lineLimit(1)
                    Spacer()
                    let now = Date()
                    if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                        Text(timerInterval: now...endDate, countsDown: true)
                            .font(.title3.monospacedDigit().weight(.black))
                            .foregroundStyle(.white)
                    } else {
                        Text(context.state.phase == .rest && context.state.isPaused ? "IN PAUSA" : phaseLabel(context.state.phase))
                            .font(.caption2.weight(.black))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(tint.opacity(0.18), in: Capsule())
                    }
                }

                HStack(alignment: .center, spacing: 8) {
                    Text(context.state.exerciseName)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let weight = context.state.weightLabel, !weight.isEmpty {
                        Text(weight)
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(tint.opacity(0.16), in: Capsule())
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let detail = context.state.nextDetail, !detail.isEmpty {
                        Text(detail)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }
                }

                ProgressView(value: progress)
                    .tint(tint)
            }
            .padding(14)
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let tint = phaseColor(context.state.phase)
            let icon = phaseIcon(context.state.phase)
            let progress = min(1.0, max(0.0, context.state.progressFraction))

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(phaseLabel(context.state.phase), systemImage: icon)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    let now = Date()
                    if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                        Text(timerInterval: now...endDate, countsDown: true)
                            .font(.headline.monospacedDigit().weight(.black))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.trailing)
                    } else if context.state.isPaused && context.state.phase == .rest {
                        Text("PAUSA")
                            .font(.caption.weight(.black))
                            .foregroundStyle(tint)
                    } else {
                        Text("\(Int((progress * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(tint)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(context.state.exerciseName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if let weight = context.state.weightLabel, !weight.isEmpty {
                                Text(weight)
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundStyle(tint)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(tint.opacity(0.18), in: Capsule())
                            }
                        }
                        Text(combinedSubtitle(context.state))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        ProgressView(value: progress)
                            .tint(tint)
                    }
                }
            } compactLeading: {
                Image(systemName: icon)
                    .foregroundStyle(tint)
            } compactTrailing: {
                let now = Date()
                if let endDate = context.state.timerEndDate, !context.state.isPaused, endDate > now {
                    Text(timerInterval: now...endDate, countsDown: true)
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(tint)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 36, maxWidth: 54, alignment: .trailing)
                } else {
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(tint)
                        .multilineTextAlignment(.trailing)
                        .frame(minWidth: 36, maxWidth: 54, alignment: .trailing)
                }
            } minimal: {
                Image(systemName: icon)
                    .foregroundStyle(tint)
            }
        }
    }

    private func combinedSubtitle(_ state: WorkoutActivityAttributes.ContentState) -> String {
        if let detail = state.nextDetail, !detail.isEmpty {
            return "\(state.subtitle) · \(detail)"
        }
        return state.subtitle
    }

    private func phaseLabel(_ phase: WorkoutActivityAttributes.Phase) -> String {
        switch phase {
        case .work: return "IN CORSO"
        case .rest: return "RECUPERO"
        case .emom: return "EMOM"
        }
    }

    private func phaseColor(_ phase: WorkoutActivityAttributes.Phase) -> Color {
        switch phase {
        case .work: return Color(red: 1.0, green: 0.369, blue: 0.0)
        case .rest: return Color(red: 0.22, green: 0.741, blue: 0.973)
        case .emom: return Color(red: 1.0, green: 0.62, blue: 0.04)
        }
    }

    private func phaseIcon(_ phase: WorkoutActivityAttributes.Phase) -> String {
        switch phase {
        case .work: return "flame.fill"
        case .rest: return "timer"
        case .emom: return "bolt.fill"
        }
    }
}
