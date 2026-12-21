import SwiftUI

struct ActiveWorkoutLandscapeView: View {
    let store: ActiveWorkoutStore
    let voiceCommands: WorkoutVoiceCommandManager
    let onExitTap: () -> Void
    let onOverviewTap: () -> Void
    let onNoteTap: () -> Void
    let onRepCounterTap: () -> Void
    let onInstructionTap: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            WorkoutHeader(
                store: store, voice: voiceCommands, exit: onExitTap, overview: onOverviewTap,
                note: onNoteTap, counter: onRepCounterTap
            )
            .padding(.horizontal, AppTheme.Spacing.page)

            // Contenuto a 2 colonne
            HStack(spacing: 14) {
                // Colonna Sinistra: Contesto esercizio + timeline + footer
                if let ex = store.currentExercise {
                    VStack(spacing: 6) {
                        HStack {
                            Button {
                                store.previousExercise()
                            } label: {
                                Image(systemName: "arrow.left")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Esercizio precedente")
                            .disabled(store.currentExerciseIndex == 0)

                            VStack(spacing: 2) {
                                Text(store.currentHeaderBadgeText)
                                    .font(.caption2.monospacedDigit().weight(.black))
                                    .foregroundStyle(AppTheme.accent)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.65)
                                Text(ex.name)
                                    .font(.headline.weight(.black))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)

                            Button {
                                store.nextExercise()
                            } label: {
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Esercizio successivo")
                            .disabled(store.isLastExercise)
                        }

                        // Carico e note tecniche
                        HStack(spacing: 8) {
                            Label(store.currentWeightLabel, systemImage: "scalemass.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.accentLight)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(AppTheme.secondarySurface, in: Capsule())

                            if let note = ex.instructionNote, !note.isEmpty {
                                Button(action: onInstructionTap) {
                                    Label("Info", systemImage: "info.circle.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                            }
                        }

                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                        // Sequenza di set o round
                        landscapeTimeline(ex).frame(height: 44)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                        // Lista sub-esercizi compatta
                        if let subs = ex.subExercises, !subs.isEmpty {
                            ScrollView {
                                VStack(spacing: 6) {
                                    ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                                        HStack {
                                            Text("\(idx + 1). \(sub.name)")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Spacer()
                                            Text(
                                                sub.type.isDurationBased
                                                    ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                                                    : (isMaxTarget(sub.reps) ? "MAX REPS" : "\(sub.reps) REPS")
                                            )
                                            .font(.caption.monospacedDigit().weight(.black))
                                            .foregroundStyle(AppTheme.accentLight)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                }
                            }
                        } else {
                            Spacer()
                        }

                        if store.isResting {
                            Text("A seguire · \(store.upcomingRestPreview.title)")
                                .font(.subheadline.bold())
                                .lineLimit(2)
                        } else {
                            LabeledContent("Prossimo recupero", value: store.nextRecoveryLabel)
                                .font(.caption.monospacedDigit())
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .fitnessCard(cornerRadius: 22)
                }

                // Colonna Destra: Hero Display + CTA
                VStack(spacing: 8) {
                    WorkoutStage {
                        VStack(spacing: 6) {
                            if store.isResting {
                                Text(store.isRestPaused ? "In pausa" : "Recupero")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(store.isRestPaused ? AppTheme.subtleText : AppTheme.accent)
                                Text(formatDuration(store.restRemainingSeconds))
                                    .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                                    .foregroundStyle(.white)
                                Button {
                                    store.toggleRestPause()
                                } label: {
                                    Label(
                                        store.isRestPaused ? "Riprendi" : "Pausa",
                                        systemImage: store.isRestPaused ? "play.fill" : "pause.fill"
                                    )
                                    .font(.caption.weight(.bold))
                                }
                                .appleSecondaryButtonStyle()
                            } else if let ex = store.currentExercise {
                                heroDisplay(ex)
                            }
                        }
                    }
                    WorkoutActions(store: store, note: onNoteTap, counter: onRepCounterTap)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .fitnessCard(cornerRadius: 22)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private func heroDisplay(_ ex: Exercise) -> some View {
        switch ex.type {
        case .emom:
            VStack(spacing: 8) {
                Text(formatDuration(store.emomRoundRemainingSeconds))
                    .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(store.emomWorkFinished ? .green : (store.emomActive ? .white : AppTheme.subtleText))
                HStack(spacing: 6) {
                    Button(action: store.toggleEmomTimer) {
                        Image(systemName: store.emomActive ? "pause.fill" : "play.fill")
                            .frame(width: 44, height: 44)
                            .liquidGlassCircle()
                    }
                    .accessibilityLabel(store.emomActive ? "Pausa EMOM" : "Avvia EMOM")
                    Button(action: store.resetEmomTimer) {
                        Image(systemName: "arrow.counterclockwise")
                            .frame(width: 44, height: 44)
                            .liquidGlassCircle()
                    }
                    .accessibilityLabel("Azzera timer")
                    Button(action: store.toggleEmomWorkFinished) {
                        Text(store.emomWorkFinished ? "Riprendi" : "Lavoro finito")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .liquidGlassPill()
                            .foregroundStyle(store.emomWorkFinished ? .green : .white)
                    }
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        case .isometry, .cardio:
            let isMax = store.isCurrentTargetMaxDuration
            Text(formatDuration(isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                .foregroundStyle((isMax ? store.isometryStopwatchActive : store.isometryActive) ? .white : AppTheme.subtleText)
            WorkoutTimerControls(
                running: isMax ? store.isometryStopwatchActive : store.isometryActive,
                toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)
        case .circuit:
            VStack(spacing: 8) {
                Text(formatDuration(store.circuitStopwatchElapsed))
                    .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)
                Button(store.circuitStopwatchActive ? "Pausa" : "Avvia") {
                    store.toggleCircuitStopwatch()
                }
                .font(.caption.weight(.black))
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(AppTheme.secondarySurface, in: Capsule())
                .foregroundStyle(.white)
            }
        case .pyramid:
            let reps = store.currentPyramidStep?.reps ?? 0
            VStack(spacing: 4) {
                Text(isMaxTarget(reps) ? "MAX" : "\(reps)")
                    .font(AppTheme.metric(78)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(.white)
                Text("RIPETIZIONI")
                    .font(.caption2.weight(.black))
                    .foregroundStyle(AppTheme.subtleText)
            }
        case .superset:
            VStack(spacing: 4) {
                Text(store.currentSubExercise?.name ?? "Superset")
                    .font(.title2.weight(.black))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                if store.isCurrentTargetDurationBased {
                    let isMax = store.isCurrentTargetMaxDuration
                    Text(formatDuration(isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                        .font(.title.monospacedDigit().bold())
                    WorkoutTimerControls(
                        running: isMax ? store.isometryStopwatchActive : store.isometryActive,
                        toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)
                } else if let sub = store.currentSubExercise {
                    Text(
                        sub.type.isDurationBased
                            ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                            : (isMaxTarget(sub.reps) ? "MAX REPS" : "\(sub.reps) REPS")
                    )
                    .font(.title.monospacedDigit().weight(.black))
                    .foregroundStyle(AppTheme.accent)
                }
            }
        case .reps:
            VStack(spacing: 4) {
                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(AppTheme.metric(80)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(isMaxTarget(ex.reps) ? AppTheme.accent : .white)
                Text("RIPETIZIONI")
                    .font(.caption2.weight(.black))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
    }

    private func landscapeTimeline(_ ex: Exercise) -> some View {
        let count: Int
        let currentIdx: Int
        let prefix: String
        switch ex.type {
        case .emom:
            count = ex.effectiveEmomRounds
            currentIdx = store.currentEmomRoundIndex
            prefix = "R"
        case .pyramid:
            count = max(1, ex.pyramidSteps?.count ?? 1)
            currentIdx = store.currentPyramidStepIndex
            prefix = "S"
        case .circuit:
            count = ex.sets
            currentIdx = store.currentSetIndex
            prefix = "G"
        default:
            count = ex.sets
            currentIdx = store.currentSetIndex
            prefix = "S"
        }

        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { idx in
                        let isCurrent = idx == currentIdx
                        let isDone = idx < currentIdx
                        Button {
                            if ex.type == .emom {
                                store.jumpToEmomRound(idx)
                            }
                        } label: {
                            Text("\(prefix)\(idx + 1)\(isDone ? "✓" : "")")
                                .font(.caption2.monospacedDigit().weight(.black))
                                .padding(.horizontal, 8)
                                .frame(minWidth: 44, minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(
                                            isCurrent
                                                ? AppTheme.accent.opacity(0.28)
                                                : (isDone ? Color.green.opacity(0.18) : Color.white.opacity(0.06)))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(isCurrent ? AppTheme.accent : Color.clear, lineWidth: 1)
                                )
                                .foregroundStyle(isCurrent ? .white : (isDone ? .green : AppTheme.subtleText))
                        }
                        .disabled(ex.type != .emom)
                        .id(idx)
                    }
                }
            }
            .onChange(of: currentIdx) { _, newValue in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
            .onAppear {
                proxy.scrollTo(currentIdx, anchor: .center)
            }
        }
    }
}
