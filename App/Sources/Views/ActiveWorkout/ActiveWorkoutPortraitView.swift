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
        VStack(spacing: 12) {
            topBar
                .padding(.horizontal, 16)
                .padding(.top, 6)

            // Barra progresso lineare essenziale + durata totale
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1))
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: max(6, geo.size.width * store.overallProgressFraction))
                            .animation(.easeOut(duration: 0.3), value: store.overallProgressFraction)
                    }
                }
                .frame(height: 4)

                HStack {
                    Text(store.scheda.nome)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                    Spacer()
                    Text(formatDuration(store.workoutElapsedSeconds))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .padding(.horizontal, 16)

            if let ex = store.currentExercise {
                // Navigazione e titolo esercizio (ZERO etichette "ESERCIZIO X DI Y" duplicate!)
                HStack(spacing: 12) {
                    Button {
                        store.previousExercise()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.currentExerciseIndex == 0 ? AppTheme.subtleText.opacity(0.35) : .white)
                            .frame(width: 40, height: 40)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .disabled(store.currentExerciseIndex == 0)

                    Text(ex.name.isEmpty ? "Esercizio" : ex.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity)

                    Button {
                        store.nextExercise()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.isLastExercise ? AppTheme.subtleText.opacity(0.35) : .white)
                            .frame(width: 40, height: 40)
                            .liquidGlassCircle()
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isLastExercise)
                }
                .padding(.horizontal, 16)

                // Stage Centrale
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

                // Prossimo recupero visibile SOLO durante lavoro (mai duplicato col box "In arrivo" in recupero)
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
                    .padding(.horizontal, 20)
                }
            }

            bottomActionBar
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
        }
    }

    // MARK: - Top Bar Liquid Glass

    private var topBar: some View {
        LiquidGlassContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onExitTap) {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .liquidGlassCircle()
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: onOverviewTap) {
                    HStack(spacing: 6) {
                        Text("\(store.currentExerciseIndex + 1) / \(max(1, store.scheda.exercises.count))")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                        Image(systemName: "list.bullet")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .liquidGlassPill()
                }
                .buttonStyle(.plain)

                Spacer()

                // Pillola unica raggruppata: Audio Mode (Completa/Minimale/Off) + Mic comandi vocali
                HStack(spacing: 2) {
                    Button {
                        audioManager.cycleAudioMode()
                    } label: {
                        Image(systemName: audioManager.audioMode.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(audioManager.audioMode == .disabled ? AppTheme.subtleText : AppTheme.accent)
                            .frame(width: 36, height: 38)
                    }
                    .buttonStyle(.plain)

                    Button {
                        voiceCommands.toggleListening()
                        Haptics.light()
                    } label: {
                        Image(systemName: voiceCommands.isListening ? "mic.fill" : "mic.slash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(voiceCommands.isListening ? .red : AppTheme.subtleText)
                            .frame(width: 36, height: 38)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
                .liquidGlassPill()
            }
        }
    }

    // MARK: - Bottom Action Bar Liquid Glass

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

    // MARK: - Stage Views (Puliti, zero badge ridondanti)

    private var restStageView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: store.restProgressRatio)
                    .stroke(
                        store.isRestPaused ? AppTheme.subtleText : AppTheme.accent,
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: store.restProgressRatio)

                VStack(spacing: 4) {
                    Text(store.isRestPaused ? "In pausa" : "Recupero")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.isRestPaused ? AppTheme.subtleText : AppTheme.accent)
                    Text(formatDuration(store.restRemainingSeconds))
                        .font(.system(size: 58, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                }
            }
            .frame(width: 230, height: 230)

            LiquidGlassContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        store.adjustRest(deltaSeconds: -15)
                    } label: {
                        Text("-15s")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .frame(minWidth: 56)
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.toggleRestPause()
                    } label: {
                        Image(systemName: store.isRestPaused ? "play.fill" : "pause.fill")
                            .font(.headline.weight(.bold))
                            .frame(minWidth: 44)
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        store.adjustRest(deltaSeconds: 15)
                    } label: {
                        Text("+15s")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .frame(minWidth: 56)
                    }
                    .appleSecondaryButtonStyle()
                }
            }

            let preview = store.upcomingRestPreview
            VStack(spacing: 4) {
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
            .padding(14)
            .fitnessCard(cornerRadius: 20)
        }
    }

    private func emomStageView(_ ex: Exercise) -> some View {
        let isUrgent = store.emomActive && store.emomRoundRemainingSeconds <= 3 && store.emomRoundRemainingSeconds > 0
        let accentColor: Color = store.emomWorkFinished ? .green : AppTheme.accent

        return VStack(spacing: 14) {
            VStack(spacing: 16) {
                // Header essenziale: solo posizione attuale (zero badge duplicati!)
                HStack {
                    Text(store.currentHeaderBadgeText)
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .foregroundStyle(accentColor)
                    Spacer()
                    Text("EMOM")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(AppTheme.subtleText)
                }

                // Timer tappabile
                VStack(spacing: 10) {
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
                    .frame(height: 6)

                    Text(store.emomWorkFinished
                         ? "Riposo guadagnato: \(store.emomRoundRemainingSeconds)s"
                         : (store.emomActive ? "Tocca per pausa" : "Tocca per avviare"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(store.emomWorkFinished ? .green : AppTheme.subtleText)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .onTapGesture { store.toggleEmomTimer() }
                .onLongPressGesture { store.resetEmomTimer() }

                Button {
                    store.toggleEmomWorkFinished()
                } label: {
                    Label(
                        store.emomWorkFinished ? "Riprendi lavoro" : "Lavoro finito",
                        systemImage: store.emomWorkFinished ? "arrow.uturn.backward" : "checkmark"
                    )
                    .font(.subheadline.weight(.bold))
                }
                .appleSecondaryButtonStyle()

                // Sub-esercizi nel round (senza etichette duplicate)
                if let subs = ex.subExercises, !subs.isEmpty {
                    VStack(spacing: 8) {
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
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(20)
            .fitnessCard(cornerRadius: 28, borderColor: accentColor.opacity(0.45))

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
                                        .frame(width: isCurrent ? 24 : 8, height: 8)
                                }
                                .id(roundIdx)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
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

    private func repsStageView(_ ex: Exercise) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 12) {
                Text(store.currentHeaderBadgeText)
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accent)

                Spacer(minLength: 0)

                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(.system(size: 92, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isMaxTarget(ex.reps) ? AppTheme.accent : .white)
                Text(isMaxTarget(ex.reps) ? "massime ripetizioni" : "ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightPill
                    .padding(.top, 4)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .fitnessCard(cornerRadius: 28)

            setProgressPills(count: ex.sets, currentIndex: store.currentSetIndex, prefix: "S")
        }
    }

    private func durationStageView(_ ex: Exercise) -> some View {
        let isMax = store.isCurrentTargetMaxDuration
        let displaySeconds = isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds
        let isRunning = isMax ? store.isometryStopwatchActive : store.isometryActive

        return VStack(spacing: 16) {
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

                Text(formatDuration(displaySeconds))
                    .font(.system(size: 74, weight: .black, design: .monospaced))
                    .foregroundStyle(isRunning ? .white : AppTheme.subtleText)
                    .contentTransition(.numericText(countsDown: !isMax))

                Text(isRunning ? "Tocca per pausa" : "Tocca per avviare")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightPill
                    .padding(.top, 4)

                instructionButtonIfNeeded(ex)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .contentShape(Rectangle())
            .onTapGesture { store.toggleIsometryTimer() }
            .onLongPressGesture { store.resetIsometryTimer() }
            .fitnessCard(cornerRadius: 28, borderColor: isRunning ? AppTheme.accent.opacity(0.55) : AppTheme.cardBorder)

            setProgressPills(count: ex.sets, currentIndex: store.currentSetIndex, prefix: "S")
        }
    }

    private func supersetStageView(_ ex: Exercise) -> some View {
        let subs = ex.subExercises ?? []
        return VStack(spacing: 14) {
            VStack(spacing: 12) {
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
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isActive ? AppTheme.accent.opacity(0.14) : Color.black.opacity(0.32))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isActive ? AppTheme.accent.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 0.75)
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
            .padding(18)
            .fitnessCard(cornerRadius: 24)

            Spacer(minLength: 0)
            setProgressPills(count: ex.sets, currentIndex: store.currentSetIndex, prefix: "R")
        }
    }

    private func circuitStageView(_ ex: Exercise) -> some View {
        let subs = ex.subExercises ?? []
        return VStack(spacing: 14) {
            VStack(spacing: 14) {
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
                    VStack(spacing: 8) {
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
                .frame(maxHeight: 150)

                if !store.circuitLapTimes.isEmpty {
                    Text(store.circuitLapTimes.enumerated().map { "G\($0.offset + 1) \(formatDuration($0.element))" }.joined(separator: " · "))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .padding(20)
            .fitnessCard(cornerRadius: 26)

            setProgressPills(count: ex.sets, currentIndex: store.currentSetIndex, prefix: "G")
        }
    }

    private func pyramidStageView(_ ex: Exercise) -> some View {
        let steps = ex.pyramidSteps ?? []
        let activeStep = store.currentPyramidStep
        return VStack(spacing: 16) {
            VStack(spacing: 12) {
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
                    .font(.system(size: 88, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("ripetizioni")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)

                weightPill
                    .padding(.top, 4)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .fitnessCard(cornerRadius: 28)

            setProgressPills(count: max(1, steps.count), currentIndex: store.currentPyramidStepIndex, prefix: "P")
        }
    }

    // MARK: - Componenti Comuni

    private var weightPill: some View {
        Label(store.currentWeightLabel, systemImage: "scalemass.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.accentLight)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .liquidGlassPill(interactive: false)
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

    private func setProgressPills(count: Int, currentIndex: Int, prefix: String) -> some View {
        let safeCount = max(1, count)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(0..<safeCount, id: \.self) { idx in
                    let isDone = idx < currentIndex
                    let isCurrent = idx == currentIndex
                    Text("\(prefix)\(idx + 1)")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(isCurrent ? .black : (isDone ? .green : AppTheme.subtleText))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(
                                isCurrent ? AppTheme.accent : (isDone ? Color.green.opacity(0.18) : AppTheme.card)
                            )
                        )
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func subMetricText(_ sub: SubExercise) -> String {
        if sub.type.isDurationBased {
            return isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds)
        }
        return isMaxTarget(sub.reps) ? "MAX reps" : "\(sub.reps) reps"
    }
}
