import SwiftUI

struct ActiveWorkoutPortraitView: View {
    let store: ActiveWorkoutStore
    let voiceCommands: WorkoutVoiceCommandManager
    let onExitTap: () -> Void
    let onOverviewTap: () -> Void
    let onNoteTap: () -> Void
    let onRepCounterTap: () -> Void
    let onInstructionTap: () -> Void

    @State private var audioManager = WorkoutAudioManager.shared

    var body: some View {
        VStack(spacing: 10) {
            headerSection
                .padding(.horizontal, 16)
                .padding(.top, 4)

            if let ex = store.currentExercise {
                // Navigazione minimale + titolo esercizio
                HStack(spacing: 10) {
                    Button {
                        store.previousExercise()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.currentExerciseIndex == 0 ? AppTheme.subtleText.opacity(0.3) : .white)
                            .frame(width: 38, height: 38)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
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
                            .frame(width: 38, height: 38)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isLastExercise)
                }
                .padding(.horizontal, 16)

                // Stage centrale minimale a tutto spazio
                Group {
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
                            pyramidStageView(ex)
                        case .isometry, .cardio:
                            durationStageView(ex)
                        case .reps:
                            repsStageView(ex)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)

                if !store.isResting {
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

            bottomActionBar
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }

    // MARK: - Top Bar & Progresso Compatti

    private var headerSection: some View {
        VStack(spacing: 8) {
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button(action: onExitTap) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button(action: onOverviewTap) {
                        HStack(spacing: 5) {
                            Text("\(store.currentExerciseIndex + 1) / \(max(1, store.scheda.exercises.count))")
                                .font(.subheadline.monospacedDigit().weight(.bold))
                            Image(systemName: "list.bullet")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .liquidGlassPill()
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    HStack(spacing: 2) {
                        Button {
                            audioManager.cycleAudioMode()
                        } label: {
                            Image(systemName: audioManager.audioMode.systemImage)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(audioManager.audioMode == .disabled ? AppTheme.subtleText : AppTheme.accent)
                                .frame(width: 34, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            voiceCommands.toggleListening()
                            Haptics.light()
                        } label: {
                            Image(systemName: voiceCommands.isListening ? "mic.fill" : "mic.slash")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(voiceCommands.isListening ? .red : AppTheme.subtleText)
                                .frame(width: 34, height: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)
                    .liquidGlassPill()
                }
            }

            HStack(spacing: 10) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: max(6, geo.size.width * store.overallProgressFraction))
                            .animation(.easeOut(duration: 0.3), value: store.overallProgressFraction)
                    }
                }
                .frame(height: 3)

                Text(formatDuration(store.workoutElapsedSeconds))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
    }

    // MARK: - Bottom Action Bar (Rep Counter SOLO se supportato)

    private var bottomActionBar: some View {
        LiquidGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onNoteTap) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "note.text")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(store.hasNote(at: store.currentExerciseIndex) ? AppTheme.accent : .white)
                            .frame(width: 52, height: 52)
                            .liquidGlassCircle(tint: store.hasNote(at: store.currentExerciseIndex) ? AppTheme.accent : nil)
                        if store.hasNote(at: store.currentExerciseIndex) {
                            Circle()
                                .fill(AppTheme.accent)
                                .frame(width: 9, height: 9)
                                .offset(x: -4, y: 4)
                        }
                    }
                }
                .buttonStyle(.plain)

                if store.canUseRepCounter {
                    Button(action: onRepCounterTap) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.white)
                            .frame(width: 52, height: 52)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    store.completePrimaryAction()
                } label: {
                    HStack(spacing: 8) {
                        Text(store.primaryButtonTitle)
                            .font(.headline.weight(.bold))
                        Image(systemName: store.isFinalCompletionAction && !store.isResting ? "flag.checkered" : "arrow.right")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                }
                .applePrimaryButtonStyle()
            }
        }
    }

    // MARK: - Stage Recupero (ZERO pulsanti -15s / +15s)

    private var restStageView: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: store.restProgressRatio)
                    .stroke(
                        store.isRestPaused ? AppTheme.subtleText : AppTheme.accent,
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: store.restProgressRatio)

                VStack(spacing: 4) {
                    Text(store.isRestPaused ? "In pausa" : "Recupero")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(store.isRestPaused ? AppTheme.subtleText : AppTheme.accent)
                    Text(formatDuration(store.restRemainingSeconds))
                        .font(.system(size: 62, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                }
            }
            .frame(width: 240, height: 240)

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

            let preview = store.upcomingRestPreview
            VStack(spacing: 3) {
                Text("In arrivo")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Text(preview.title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !preview.subtitle.isEmpty {
                    Text(preview.subtitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accentLight)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .fitnessCard(cornerRadius: 20)

            Spacer(minLength: 0)
        }
    }

    // MARK: - EMOM (Minimale, tap immediato senza onLongPressGesture)

    private func emomStageView(_ ex: Exercise) -> some View {
        let isUrgent = store.emomActive && store.emomRoundRemainingSeconds <= 3 && store.emomRoundRemainingSeconds > 0
        let accentColor: Color = store.emomWorkFinished ? .green : AppTheme.accent

        return VStack(spacing: 12) {
            VStack(spacing: 14) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    Text("EMOM")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                Button {
                    store.toggleEmomTimer()
                } label: {
                    VStack(spacing: 8) {
                        Text(formatDuration(store.emomRoundRemainingSeconds))
                            .font(.system(size: 74, weight: .black, design: .monospaced))
                            .foregroundStyle(store.emomWorkFinished ? .green : (isUrgent ? AppTheme.accent : (store.emomActive ? .white : AppTheme.subtleText)))
                            .contentTransition(.numericText(countsDown: true))

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.08))
                                Capsule()
                                    .fill(accentColor)
                                    .frame(width: max(0, geo.size.width * store.emomRoundProgressRatio))
                                    .animation(.linear(duration: 0.25), value: store.emomRoundProgressRatio)
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 8) {
                    Button {
                        store.toggleEmomWorkFinished()
                    } label: {
                        Label(
                            store.emomWorkFinished ? "Riprendi" : "Lavoro finito",
                            systemImage: store.emomWorkFinished ? "arrow.uturn.backward" : "checkmark"
                        )
                        .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.resetEmomTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()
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
            }
            .padding(18)
            .fitnessCard(cornerRadius: 26, borderColor: accentColor.opacity(0.4))

            if ex.effectiveEmomRounds > 1 {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(0..<ex.effectiveEmomRounds, id: \.self) { roundIdx in
                                let isCurrent = roundIdx == store.currentEmomRoundIndex
                                let isDone = roundIdx < store.currentEmomRoundIndex
                                Button {
                                    store.jumpToEmomRound(roundIdx)
                                } label: {
                                    Capsule()
                                        .fill(isCurrent ? AppTheme.accent : (isDone ? Color.green.opacity(0.85) : Color.white.opacity(0.18)))
                                        .frame(width: isCurrent ? 22 : 7, height: 7)
                                }
                                .id(roundIdx)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .onChange(of: store.currentEmomRoundIndex) { _, newValue in
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo(newValue, anchor: .center)
                        }
                    }
                    .onAppear {
                        proxy.scrollTo(store.currentEmomRoundIndex, anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Reps (Minimale e pulito)

    private func repsStageView(_ ex: Exercise) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                Text(store.currentHeaderBadgeText)
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accent)

                Spacer(minLength: 0)

                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(.system(size: 104, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isMaxTarget(ex.reps) ? AppTheme.accent : .white)

                Text(isMaxTarget(ex.reps) ? "massime ripetizioni" : "ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightPill
                    .padding(.top, 6)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(22)
            .fitnessCard(cornerRadius: 28)

            compactSetDots(count: ex.sets, currentIndex: store.currentSetIndex)
        }
    }

    // MARK: - Isometria / Cardio (Tap diretto senza onLongPressGesture)

    private func durationStageView(_ ex: Exercise) -> some View {
        let isMax = store.isCurrentTargetMaxDuration
        let displaySeconds = isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds
        let isRunning = isMax ? store.isometryStopwatchActive : store.isometryActive

        return VStack(spacing: 14) {
            VStack(spacing: 12) {
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Text(ex.type.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }

                Spacer(minLength: 0)

                Button {
                    store.toggleIsometryTimer()
                } label: {
                    Text(formatDuration(displaySeconds))
                        .font(.system(size: 76, weight: .black, design: .monospaced))
                        .foregroundStyle(isRunning ? .white : AppTheme.subtleText)
                        .contentTransition(.numericText(countsDown: !isMax))
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 8) {
                    Button {
                        store.toggleIsometryTimer()
                    } label: {
                        Label(isRunning ? "Pausa" : "Avvia", systemImage: isRunning ? "pause.fill" : "play.fill")
                            .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.resetIsometryTimer()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.bold))
                    }
                    .appleSecondaryButtonStyle()
                }

                weightPill
                    .padding(.top, 2)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(22)
            .fitnessCard(cornerRadius: 28, borderColor: isRunning ? AppTheme.accent.opacity(0.5) : AppTheme.cardBorder)

            compactSetDots(count: ex.sets, currentIndex: store.currentSetIndex)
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
                            .foregroundStyle(isDone ? .green : (isActive ? AppTheme.accent : AppTheme.subtleText))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(sub.name)
                                .font(.headline)
                                .foregroundStyle(isActive ? .white : (isDone ? .green : .white.opacity(0.75)))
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

                if store.isCurrentTargetDurationBased {
                    Button {
                        store.toggleIsometryTimer()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: store.isometryActive ? "pause.fill" : "play.fill")
                            Text(formatDuration(store.isCurrentTargetMaxDuration ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                                .font(.title3.monospacedDigit().weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .appleSecondaryButtonStyle()
                }
            }
            .padding(16)
            .fitnessCard(cornerRadius: 24)

            Spacer(minLength: 0)
            compactSetDots(count: ex.sets, currentIndex: store.currentSetIndex)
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
                    .font(.system(size: 56, weight: .black, design: .monospaced))
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)

                Button {
                    store.toggleCircuitStopwatch()
                } label: {
                    Label(
                        store.circuitStopwatchActive ? "Pausa" : "Avvia",
                        systemImage: store.circuitStopwatchActive ? "pause.fill" : "play.fill"
                    )
                    .font(.subheadline.weight(.bold))
                }
                .appleSecondaryButtonStyle()

                Divider().overlay(Color.white.opacity(0.08))

                ScrollView {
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
                }
                .frame(maxHeight: 160)

                if !store.circuitLapTimes.isEmpty {
                    Text(store.circuitLapTimes.enumerated().map { "G\($0.offset + 1) \(formatDuration($0.element))" }.joined(separator: " · "))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .padding(18)
            .fitnessCard(cornerRadius: 26)

            compactSetDots(count: ex.sets, currentIndex: store.currentSetIndex)
        }
    }

    // MARK: - Piramidale

    private func pyramidStageView(_ ex: Exercise) -> some View {
        let steps = ex.pyramidSteps ?? []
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
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightPill
                    .padding(.top, 6)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(22)
            .fitnessCard(cornerRadius: 28)

            compactSetDots(count: max(1, steps.count), currentIndex: store.currentPyramidStepIndex)
        }
    }

    // MARK: - Componenti Comuni

    private var weightPill: some View {
        Label(store.currentWeightLabel, systemImage: "scalemass.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.accentLight)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .liquidGlassPill()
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

    private func compactSetDots(count: Int, currentIndex: Int) -> some View {
        let safeCount = max(1, count)
        return HStack(spacing: 6) {
            ForEach(0..<safeCount, id: \.self) { idx in
                let isDone = idx < currentIndex
                let isCurrent = idx == currentIndex
                Capsule()
                    .fill(isCurrent ? AppTheme.accent : (isDone ? Color.green.opacity(0.85) : Color.white.opacity(0.16)))
                    .frame(width: isCurrent ? 22 : 7, height: 6)
                    .animation(.easeOut(duration: 0.2), value: currentIndex)
            }
        }
        .padding(.vertical, 2)
    }

    private func subMetricText(_ sub: SubExercise) -> String {
        if sub.type.isDurationBased {
            return isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds)
        }
        return isMaxTarget(sub.reps) ? "MAX reps" : "\(sub.reps) reps"
    }
}
