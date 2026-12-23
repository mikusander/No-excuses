import SwiftUI

struct ActiveWorkoutPortraitView: View {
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
        VStack(spacing: 10) {
            WorkoutHeader(
                store: store,
                voice: voiceCommands,
                exit: onExitTap,
                overview: onOverviewTap,
                note: onNoteTap,
                counter: onRepCounterTap,
                onAudioModeCycled: onAudioModeCycled
            )
            .padding(.horizontal, 16)
            .padding(.top, 4)

            if let ex = store.currentExercise {
                // Navigazione e titolo esercizio (mantenuti attivi anche durante il recupero)
                HStack(spacing: 10) {
                    Button {
                        store.previousExercise()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.currentExerciseIndex == 0 ? AppTheme.subtleText.opacity(0.3) : .white)
                            .frame(width: 44, height: 44)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Esercizio precedente")
                    .disabled(store.currentExerciseIndex == 0)

                    Text(ex.name.isEmpty ? "Esercizio" : ex.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)

                    Button {
                        store.nextExercise()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.isLastExercise ? AppTheme.subtleText.opacity(0.3) : .white)
                            .frame(width: 44, height: 44)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Esercizio successivo")
                    .disabled(store.isLastExercise)
                }
                .padding(.horizontal, 16)
                .exerciseSwipe(store)

                // Stage centrale
                WorkoutStage {
                    if store.isResting {
                        restStageView
                    } else {
                        switch ex.type {
                        case .emom:
                            emomStageView(ex)
                        case .circuit:
                            circuitStageView(ex)
                        case .superset:
                            supersetStageView(ex)
                        case .pyramid:
                            if store.isCurrentTargetDurationBased {
                                durationStageView(ex)
                            } else {
                                pyramidStageView(ex)
                            }
                        case .isometry, .cardio:
                            durationStageView(ex)
                        case .reps:
                            repsStageView(ex)
                        }
                    }
                }
                .id(store.currentExerciseIndex)
                .padding(.horizontal, 16)

                if !store.isResting {
                    WorkoutTimeline(store: store, exercise: ex)
                        .padding(.horizontal, 16)
                    HStack {
                        Text("Prossimo recupero")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppTheme.subtleText)
                        Spacer()
                        Text(store.nextRecoveryLabel)
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(AppTheme.accent)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 22)
                }
            }

            WorkoutActions(store: store, note: onNoteTap, counter: onRepCounterTap)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }

    // MARK: - Recupero

    private var restStageView: some View {
        let isUrgent = !store.isRestPaused && store.restRemainingSeconds > 0 && store.restRemainingSeconds <= 3
        let ringColor: Color =
            store.isRestPaused
            ? AppTheme.subtleText
            : (isUrgent ? AppTheme.accent : AppTheme.Semantic.rest)

        return VStack(spacing: 12) {
            Spacer(minLength: 0)

            ZStack {
                if !store.isRestPaused {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [ringColor.opacity(isUrgent ? 0.28 : 0.16), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 140
                            )
                        )
                        .scaleEffect(isUrgent && !reduceMotion ? 1.07 : 1.0)
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 0.45),
                            value: store.restRemainingSeconds
                        )
                }

                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: store.restProgressRatio)
                    .stroke(
                        ringColor,
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .linear(duration: 0.25), value: store.restProgressRatio)

                VStack(spacing: 4) {
                    Text(store.isRestPaused ? "In pausa" : "Recupero")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ringColor)
                    Text(formatDuration(store.restRemainingSeconds))
                        .font(AppTheme.metric(56)).lineLimit(1).minimumScaleFactor(0.48)
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                        .scaleEffect(isUrgent && !reduceMotion ? 1.05 : 1.0)
                        .animation(
                            reduceMotion ? nil : .spring(duration: 0.22),
                            value: store.restRemainingSeconds
                        )
                }
                .padding(.horizontal, 15)
            }
            .aspectRatio(1, contentMode: .fit)
            .containerRelativeFrame(.vertical) { height, _ in min(240, max(150, height - 220)) }
            .timerGestures(toggle: store.toggleRestPause, reset: store.restartRest)
            .accessibilityLabel(store.isRestPaused ? "Riprendi recupero" : "Metti in pausa recupero")
            .accessibilityValue(formatDurationCompact(store.restRemainingSeconds))
            .padding(.top, 4)

            Button {
                store.toggleRestPause()
            } label: {
                Label(
                    store.isRestPaused ? "Riprendi" : "Pausa",
                    systemImage: store.isRestPaused ? "play.fill" : "pause.fill"
                )
                .font(.subheadline.weight(.bold))
                .padding(.horizontal, 18)
            }
            .appleSecondaryButtonStyle()

            UpcomingRestCard(details: store.upcomingRestDetails, onWeightTap: onUpcomingWeightTap)

            Spacer(minLength: 0)
        }
    }

    // MARK: - EMOM

    private func emomStageView(_ ex: Exercise) -> some View {
        let isUrgent = store.emomActive && store.emomRoundRemainingSeconds <= 3 && store.emomRoundRemainingSeconds > 0
        let accentColor: Color = store.emomWorkFinished ? AppTheme.Semantic.success : AppTheme.accent

        return VStack(spacing: 12) {
            VStack(spacing: 14) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    if store.emomWorkFinished {
                        Label("Lavoro finito", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppTheme.Semantic.success)
                    } else {
                        Text("EMOM")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                }

                VStack(spacing: 8) {
                    Text(formatDuration(store.emomRoundRemainingSeconds))
                        .font(AppTheme.metric(74)).lineLimit(1).minimumScaleFactor(0.48)
                        .foregroundStyle(
                            store.emomWorkFinished
                                ? AppTheme.Semantic.success
                                : (isUrgent ? AppTheme.accent : (store.emomActive ? .white : AppTheme.subtleText))
                        )
                        .contentTransition(.numericText(countsDown: true))

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(accentColor)
                                .frame(width: max(0, geo.size.width * store.emomRoundProgressRatio))
                                .animation(reduceMotion ? nil : .linear(duration: 0.25), value: store.emomRoundProgressRatio)
                        }
                    }
                    .frame(height: 5)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .timerGestures(toggle: store.toggleEmomTimer, reset: store.resetEmomTimer)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(store.emomActive ? "Pausa EMOM" : "Avvia EMOM")
                .accessibilityValue(formatDurationCompact(store.emomRoundRemainingSeconds))

                HStack(spacing: 8) {
                    Button {
                        store.toggleEmomTimer()
                    } label: {
                        Label(
                            store.emomActive ? "Pausa" : "Avvia",
                            systemImage: store.emomActive ? "pause.fill" : "play.fill"
                        )
                        .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.toggleEmomWorkFinished()
                    } label: {
                        Label(
                            store.emomWorkFinished ? "Riprendi" : "Finito",
                            systemImage: store.emomWorkFinished ? "arrow.uturn.backward" : "checkmark"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.emomWorkFinished ? AppTheme.Semantic.success : .white)
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.resetEmomTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()
                    .accessibilityLabel("Azzera timer")
                }

                if let subs = ex.subExercises, !subs.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                            HStack {
                                Text("\(idx + 1). \(sub.name)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(subMetricText(sub))
                                    .font(.caption.monospacedDigit().weight(.bold))
                                    .foregroundStyle(AppTheme.accentLight)
                                if let w = sub.weightKg, w > 0 {
                                    Text("· \(formatWeight(w))")
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.subtleText)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                instructionButtonIfNeeded(ex)
            }
            .padding(18)
            .fitnessCard(
                cornerRadius: 26,
                backgroundColor: store.emomWorkFinished ? AppTheme.Semantic.success.opacity(0.08) : AppTheme.card,
                borderColor: accentColor.opacity(0.45)
            )
        }
    }

    // MARK: - Reps

    private func repsStageView(_ ex: Exercise) -> some View {
        VStack(spacing: typeSize.isAccessibilitySize ? 4 : 14) {
            VStack(spacing: typeSize.isAccessibilitySize ? 4 : 10) {
                Text(store.currentHeaderBadgeText)
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accent)

                Spacer(minLength: 0)

                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(.system(size: typeSize.isAccessibilitySize ? 64 : 104, weight: .black, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(isMaxTarget(ex.reps) ? AppTheme.accent : .white)

                Text(isMaxTarget(ex.reps) ? "massime ripetizioni" : "ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightButton
                    .padding(.top, typeSize.isAccessibilitySize ? 0 : 6)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(typeSize.isAccessibilitySize ? 10 : 22)
            .fitnessCard(cornerRadius: 28)
        }
    }

    // MARK: - Isometria / Cardio

    private func durationStageView(_ ex: Exercise) -> some View {
        let isMax = store.isCurrentTargetMaxDuration
        let displaySeconds = isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds
        let isRunning = isMax ? store.isometryStopwatchActive : store.isometryActive
        let isDone = !isMax && !isRunning && store.isDurationTimerCompleted && displaySeconds == 0

        return VStack(spacing: 14) {
            VStack(spacing: 12) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(isDone ? AppTheme.Semantic.success : AppTheme.accent)
                    Spacer()
                    if isDone {
                        Label("Completato", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.Semantic.success)
                    } else {
                        Text(store.currentPyramidStep?.type.displayName ?? ex.type.displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    Text(formatDuration(displaySeconds))
                        .font(AppTheme.metric(76)).lineLimit(1).minimumScaleFactor(0.48)
                        .foregroundStyle(
                            isDone ? AppTheme.Semantic.success : (isRunning ? .white : AppTheme.subtleText)
                        )
                        .contentTransition(.numericText(countsDown: !isMax))
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .timerGestures(toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)

                WorkoutTimerControls(running: isRunning, toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)

                weightButton
                    .padding(.top, 2)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(typeSize.isAccessibilitySize ? 10 : 22)
            .fitnessCard(
                cornerRadius: 28,
                borderColor: isDone
                    ? AppTheme.Semantic.success.opacity(0.6)
                    : (isRunning ? AppTheme.accent.opacity(0.5) : AppTheme.cardBorder)
            )
        }
    }

    // MARK: - Superset

    private func supersetStageView(_ ex: Exercise) -> some View {
        let subs = ex.subExercises ?? []
        return VStack(spacing: 12) {
            VStack(spacing: 10) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Text("Superset")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                    let isActive = idx == store.currentSubExerciseIndex
                    let isDone = idx < store.currentSubExerciseIndex
                    HStack(spacing: 12) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : (isActive ? "flame.fill" : "circle"))
                            .foregroundStyle(isDone ? AppTheme.Semantic.success : (isActive ? AppTheme.accent : AppTheme.subtleText))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sub.name)
                                .font(.headline)
                                .foregroundStyle(isActive ? .white : (isDone ? AppTheme.Semantic.success : .white.opacity(0.75)))
                            Text("\(subMetricText(sub)) · \(formatWeight(sub.weightKg))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(isActive ? AppTheme.accentLight : AppTheme.subtleText)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isActive ? AppTheme.accent.opacity(0.14) : Color.black.opacity(0.28))
                    )
                }

                weightButton
                    .padding(.top, 2)

                if store.isCurrentTargetDurationBased {
                    let isMax = store.isCurrentTargetMaxDuration
                    VStack(spacing: 8) {
                        Text(formatDuration(isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                            .font(.title2.monospacedDigit().bold())
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .timerGestures(toggle: store.toggleIsometryTimer, reset: store.resetIsometryTimer)
                        WorkoutTimerControls(
                            running: isMax ? store.isometryStopwatchActive : store.isometryActive,
                            toggle: store.toggleIsometryTimer,
                            reset: store.resetIsometryTimer
                        )
                    }
                }

                instructionButtonIfNeeded(ex)
            }
            .padding(16)
            .fitnessCard(cornerRadius: 24)

            Spacer(minLength: 0)
        }
    }

    // MARK: - Circuito

    private func circuitStageView(_ ex: Exercise) -> some View {
        let subs = ex.subExercises ?? []
        return VStack(spacing: 12) {
            VStack(spacing: 12) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Text("Circuito")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                Text(formatDuration(store.circuitStopwatchElapsed))
                    .font(AppTheme.metric(56)).lineLimit(1).minimumScaleFactor(0.48)
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .timerGestures(toggle: store.toggleCircuitStopwatch, reset: store.resetCurrentCircuit)

                WorkoutTimerControls(
                    running: store.circuitStopwatchActive,
                    toggle: store.toggleCircuitStopwatch,
                    reset: store.resetCurrentCircuit
                )

                Divider().overlay(Color.white.opacity(0.08))

                VStack(spacing: 7) {
                    ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                        HStack {
                            Text("\(idx + 1). \(sub.name)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text(subMetricText(sub))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accentLight)
                        }
                    }
                }

                if !store.circuitLapTimes.isEmpty {
                    Text(
                        store.circuitLapTimes.enumerated().map { "G\($0.offset + 1) \($0.element > 0 ? formatDuration($0.element) : "—")" }
                            .joined(separator: " · ")
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AppTheme.subtleText)
                }

                instructionButtonIfNeeded(ex)
            }
            .padding(18)
            .fitnessCard(cornerRadius: 26)
        }
    }

    // MARK: - Piramidale

    private func pyramidStageView(_ ex: Exercise) -> some View {
        let activeStep = store.currentPyramidStep
        return VStack(spacing: 14) {
            VStack(spacing: 10) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Text("Piramidale")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                Spacer(minLength: 0)

                Text(activeStep.map { isMaxTarget($0.reps) ? "MAX" : "\($0.reps)" } ?? "-")
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(.white)
                Text("ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightButton
                    .padding(.top, typeSize.isAccessibilitySize ? 0 : 6)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(typeSize.isAccessibilitySize ? 10 : 22)
            .fitnessCard(cornerRadius: 28)
        }
    }

    // MARK: - Componenti Comuni

    private var weightButton: some View {
        Button {
            Haptics.light()
            onWeightTap()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "scalemass.fill")
                Text(store.currentWeightLabel)
                Image(systemName: "pencil")
                    .font(.caption2.weight(.bold))
                    .opacity(0.75)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.accentLight)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .liquidGlassPill()
        }
        .pressScaleButtonStyle()
        .accessibilityLabel("Modifica carico: \(store.currentWeightLabel)")
    }

    @ViewBuilder
    private func instructionButtonIfNeeded(_ ex: Exercise) -> some View {
        if let note = ex.instructionNote, !note.isEmpty {
            Button(action: onInstructionTap) {
                Label("Note tecniche", systemImage: "info.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }

    private func subMetricText(_ sub: SubExercise) -> String {
        if sub.type.isDurationBased {
            return isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds)
        }
        return isMaxTarget(sub.reps) ? "MAX reps" : "\(sub.reps) reps"
    }
}
