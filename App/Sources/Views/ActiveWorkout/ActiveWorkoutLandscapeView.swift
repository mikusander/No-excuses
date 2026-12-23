import SwiftUI

struct ActiveWorkoutLandscapeView: View {
    let store: ActiveWorkoutStore
    let voiceCommands: WorkoutVoiceCommandManager
    let onExitTap: () -> Void
    let onOverviewTap: () -> Void
    let onNoteTap: () -> Void
    let onRepCounterTap: () -> Void
    let onInstructionTap: () -> Void
    var onWeightTap: () -> Void = {}
    var onUpcomingWeightTap: () -> Void = {}
    var onAudioModeCycled: (AudioMode) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            WorkoutHeader(
                store: store,
                voice: voiceCommands,
                exit: onExitTap,
                overview: onOverviewTap,
                note: onNoteTap,
                counter: onRepCounterTap,
                onAudioModeCycled: onAudioModeCycled
            )
            .padding(.horizontal, AppTheme.Spacing.page)

            // Contenuto a 2 colonne
            HStack(spacing: 14) {
                // Colonna Sinistra: Contesto esercizio + timeline / card "In arrivo"
                if let ex = store.currentExercise {
                    VStack(spacing: 6) {
                        HStack {
                            Button {
                                store.previousExercise()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(store.currentExerciseIndex == 0 ? AppTheme.subtleText.opacity(0.3) : .white)
                                    .liquidGlassCircle()
                            }
                            .buttonStyle(.plain)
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
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(store.isLastExercise ? AppTheme.subtleText.opacity(0.3) : .white)
                                    .liquidGlassCircle()
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Esercizio successivo")
                            .disabled(store.isLastExercise)
                        }
                        .exerciseSwipe(store)

                        if store.isResting {
                            ScrollView {
                                UpcomingRestCard(
                                    details: store.upcomingRestDetails,
                                    compact: true,
                                    onWeightTap: onUpcomingWeightTap
                                )
                            }
                        } else {
                            // Carico cliccabile e note tecniche
                            HStack(spacing: 8) {
                                Button {
                                    Haptics.light()
                                    onWeightTap()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "scalemass.fill")
                                        Text(store.currentWeightLabel)
                                        Image(systemName: "pencil")
                                            .font(.system(size: 9, weight: .bold))
                                            .opacity(0.75)
                                    }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.accentLight)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .liquidGlassPill()
                                }
                                .pressScaleButtonStyle()

                                if let note = ex.instructionNote, !note.isEmpty {
                                    Button(action: onInstructionTap) {
                                        Label("Info", systemImage: "info.circle.fill")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(AppTheme.accent)
                                    }
                                }
                            }
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                            // Sequenza di set o round (3 stati)
                            WorkoutTimeline(store: store, exercise: ex)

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

                            LabeledContent("Prossimo recupero", value: store.nextRecoveryLabel)
                                .font(.caption.monospacedDigit())
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .fitnessCard(cornerRadius: 22)
                }

                // Colonna Destra: Hero Display (anello circolare nel recupero) + CTA
                VStack(spacing: 8) {
                    WorkoutStage {
                        VStack(spacing: 6) {
                            if store.isResting {
                                restRingDisplay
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

    private var restRingDisplay: some View {
        let isUrgent = !store.isRestPaused && store.restRemainingSeconds > 0 && store.restRemainingSeconds <= 3
        let ringColor: Color =
            store.isRestPaused
            ? AppTheme.subtleText
            : (isUrgent ? AppTheme.accent : AppTheme.Semantic.rest)

        return HStack(spacing: 14) {
            ZStack {
                if !store.isRestPaused {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [ringColor.opacity(isUrgent ? 0.25 : 0.14), .clear],
                                center: .center,
                                startRadius: 6,
                                endRadius: 85
                            )
                        )
                        .scaleEffect(isUrgent && !reduceMotion ? 1.07 : 1.0)
                }
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: store.restProgressRatio)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .linear(duration: 0.25), value: store.restProgressRatio)

                VStack(spacing: 2) {
                    Text(store.isRestPaused ? "Pausa" : "Recupero")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(ringColor)
                    Text(formatDuration(store.restRemainingSeconds))
                        .font(AppTheme.metric(36)).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                }
                .padding(.horizontal, 8)
            }
            .frame(width: 140, height: 140)
            .timerGestures(toggle: store.toggleRestPause, reset: store.restartRest)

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
        }
    }

    @ViewBuilder
    private func heroDisplay(_ ex: Exercise) -> some View {
        switch ex.type {
        case .emom:
            VStack(spacing: 8) {
                Text(formatDuration(store.emomRoundRemainingSeconds))
                    .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(store.emomWorkFinished ? AppTheme.Semantic.success : (store.emomActive ? .white : AppTheme.subtleText))
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .timerGestures(toggle: store.toggleEmomTimer, reset: store.resetEmomTimer)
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
                        Text(store.emomWorkFinished ? "Riprendi" : "Finito")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .liquidGlassPill(tint: store.emomWorkFinished ? AppTheme.Semantic.success : nil)
                            .foregroundStyle(store.emomWorkFinished ? AppTheme.Semantic.success : .white)
                    }
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        case .isometry, .cardio:
            durationDisplay
        case .circuit:
            VStack(spacing: 8) {
                Text(formatDuration(store.circuitStopwatchElapsed))
                    .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .timerGestures(toggle: store.toggleCircuitStopwatch, reset: store.resetCurrentCircuit)
                WorkoutTimerControls(
                    running: store.circuitStopwatchActive,
                    toggle: store.toggleCircuitStopwatch,
                    reset: store.resetCurrentCircuit
                )
            }
        case .pyramid:
            if store.isCurrentTargetDurationBased {
                durationDisplay
            } else {
                let reps = store.currentPyramidStep?.reps ?? 0
                VStack(spacing: 4) {
                    Text(isMaxTarget(reps) ? "MAX" : "\(reps)")
                        .font(AppTheme.metric(78)).lineLimit(1).minimumScaleFactor(0.48)
                        .foregroundStyle(.white)
                    Text("RIPETIZIONI")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
        case .superset:
            VStack(spacing: 4) {
                Text(store.currentSubExercise?.name ?? "Superset")
                    .font(.title2.weight(.black))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                if store.isCurrentTargetDurationBased {
                    durationDisplay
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

    private var durationDisplay: some View {
        let isMax = store.isCurrentTargetMaxDuration
        let isRunning = isMax ? store.isometryStopwatchActive : store.isometryActive
        let seconds = isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds
        let isDone = !isMax && !isRunning && store.isDurationTimerCompleted && seconds == 0
        return VStack(spacing: AppTheme.Spacing.compact) {
            if isDone {
                Label("Completato", systemImage: "checkmark.circle.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppTheme.Semantic.success)
            }
            Text(formatDuration(seconds))
                .font(AppTheme.metric(62)).lineLimit(1).minimumScaleFactor(0.48)
                .foregroundStyle(isDone ? AppTheme.Semantic.success : (isRunning ? .white : AppTheme.subtleText))
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .timerGestures(toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)
            WorkoutTimerControls(running: isRunning, toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)
        }
    }
}
