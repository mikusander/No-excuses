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
    @State private var voiceCoach = WorkoutVoiceCoach.shared

    var body: some View {
        VStack(spacing: 12) {
            // Top Bar
            HStack(spacing: 10) {
                Button(action: onExitTap) {
                    Label("Esci", systemImage: "xmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(AppTheme.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
                }

                Spacer()

                Button(action: onOverviewTap) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppTheme.accent)
                            .frame(width: 7, height: 7)
                        Text("\(store.currentExerciseIndex + 1) di \(max(1, store.scheda.exercises.count))")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                        Image(systemName: "list.bullet")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(AppTheme.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
                }

                Spacer()

                HStack(spacing: 6) {
                    Button {
                        voiceCoach.isVoiceCoachEnabled.toggle()
                        Haptics.light()
                    } label: {
                        Image(systemName: voiceCoach.isVoiceCoachEnabled ? "waveform.circle.fill" : "waveform.circle")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(voiceCoach.isVoiceCoachEnabled ? AppTheme.accent : AppTheme.subtleText)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.card, in: Circle())
                            .overlay(Circle().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
                    }

                    Button {
                        voiceCommands.toggleListening()
                        Haptics.light()
                    } label: {
                        Image(systemName: voiceCommands.isListening ? "mic.fill" : "mic.slash.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(voiceCommands.isListening ? .red : AppTheme.subtleText)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.card, in: Circle())
                            .overlay(
                                Circle().strokeBorder(
                                    voiceCommands.isListening ? Color.red.opacity(0.6) : AppTheme.cardBorder,
                                    lineWidth: 1
                                )
                            )
                    }

                    Button {
                        audioManager.isAudioEnabled.toggle()
                        Haptics.light()
                    } label: {
                        Image(systemName: audioManager.isAudioEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(audioManager.isAudioEnabled ? AppTheme.accent : AppTheme.subtleText)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.card, in: Circle())
                            .overlay(Circle().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            // Barra progresso lineare + timer sessione
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.1))
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: max(6, geo.size.width * store.overallProgressFraction))
                            .animation(.easeOut(duration: 0.35), value: store.overallProgressFraction)
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(store.scheda.nome)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                    Spacer()
                    Label(formatDuration(store.workoutElapsedSeconds), systemImage: "clock")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .padding(.horizontal, 16)

            // Navigazione e titolo esercizio
            if let ex = store.currentExercise {
                HStack(spacing: 12) {
                    Button {
                        store.previousExercise()
                    } label: {
                        Image(systemName: "arrow.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.currentExerciseIndex == 0 ? AppTheme.subtleText.opacity(0.4) : .white)
                            .frame(width: 38, height: 38)
                            .background(AppTheme.card, in: Circle())
                    }
                    .disabled(store.currentExerciseIndex == 0)

                    VStack(spacing: 3) {
                        Text("ESERCIZIO \(store.currentExerciseIndex + 1) DI \(store.scheda.exercises.count)")
                            .font(.caption2.weight(.black))
                            .tracking(1.0)
                            .foregroundStyle(AppTheme.accent)
                        Text(ex.name.isEmpty ? "Esercizio" : ex.name)
                            .font(.title2.weight(.black))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity)

                    Button {
                        store.nextExercise()
                    } label: {
                        Image(systemName: "arrow.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(store.isLastExercise ? AppTheme.subtleText.opacity(0.4) : .white)
                            .frame(width: 38, height: 38)
                            .background(AppTheme.card, in: Circle())
                    }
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

                // Prossimo recupero preview
                HStack {
                    Text(store.isResting ? "Prossimo" : "Prossimo recupero")
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .tracking(0.8)
                        .foregroundStyle(AppTheme.subtleText)
                    Spacer()
                    Text(store.isResting ? store.upcomingRestPreview.title : store.nextRecoveryLabel)
                        .font(.caption.monospacedDigit().weight(.black))
                        .foregroundStyle(AppTheme.accent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 20)
            }

            // Barra Azioni Inferiore
            HStack(spacing: 12) {
                Button(action: onNoteTap) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "doc.text.fill")
                            .font(.title3)
                            .foregroundStyle(store.hasNote(at: store.currentExerciseIndex) ? AppTheme.accent : .white)
                            .frame(width: 56, height: 56)
                            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(
                                        store.hasNote(at: store.currentExerciseIndex) ? AppTheme.accent.opacity(0.6) : AppTheme.cardBorder,
                                        lineWidth: 1
                                    )
                            )
                        if store.hasNote(at: store.currentExerciseIndex) {
                            Circle()
                                .fill(AppTheme.accent)
                                .frame(width: 10, height: 10)
                                .offset(x: 2, y: -2)
                        }
                    }
                }

                if store.canUseRepCounter {
                    Button(action: onRepCounterTap) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(.title3)
                            .foregroundStyle(AppTheme.accentLight)
                            .frame(width: 56, height: 56)
                            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                            )
                    }
                }

                Button {
                    store.completePrimaryAction()
                } label: {
                    HStack(spacing: 8) {
                        Text(store.primaryButtonTitle.uppercased())
                            .font(.headline.weight(.black))
                        Image(systemName: store.isFinalCompletionAction && !store.isResting ? "flag.checkered" : "arrow.right")
                            .font(.headline.weight(.black))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .foregroundStyle(.black)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    // MARK: - Stage Views

    private var restStageView: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.1), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: store.restProgressRatio)
                    .stroke(AppTheme.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: store.restProgressRatio)

                VStack(spacing: 6) {
                    Text("RECUPERO")
                        .font(.caption.weight(.black))
                        .tracking(1.4)
                        .foregroundStyle(AppTheme.accent)
                    Text(formatDuration(store.restRemainingSeconds))
                        .font(.system(size: 62, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                }
            }
            .frame(width: 240, height: 240)

            HStack(spacing: 14) {
                Button {
                    store.adjustRest(deltaSeconds: -15)
                } label: {
                    Text("-15s")
                        .font(.subheadline.monospacedDigit().weight(.black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(AppTheme.secondarySurface, in: Capsule())
                }

                Button {
                    store.adjustRest(deltaSeconds: 15)
                } label: {
                    Text("+15s")
                        .font(.subheadline.monospacedDigit().weight(.black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(AppTheme.secondarySurface, in: Capsule())
                }
            }

            let preview = store.upcomingRestPreview
            VStack(spacing: 4) {
                Text("IN ARRIVO")
                    .font(.caption2.weight(.black))
                    .tracking(1.0)
                    .foregroundStyle(AppTheme.subtleText)
                Text(preview.title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                Text(preview.subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accentLight)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .fitnessCard(cornerRadius: 20)
        }
    }

    private func emomStageView(_ ex: Exercise) -> some View {
        let isUrgent = store.emomActive && store.emomRoundRemainingSeconds <= 3 && store.emomRoundRemainingSeconds > 0
        let accentColor: Color = store.emomWorkFinished ? .green : AppTheme.accent

        return VStack(spacing: 14) {
            VStack(spacing: 16) {
                // Header Round + Set (solo se sets > 1)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text("ROUND \(store.currentEmomRoundIndex + 1)")
                                .font(.subheadline.monospacedDigit().weight(.black))
                                .foregroundStyle(accentColor)
                            Text("/ \(ex.effectiveEmomRounds)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(AppTheme.subtleText)
                        }
                        if ex.sets > 1 {
                            Text("Set \(store.currentSetIndex + 1) / \(ex.sets)")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(AppTheme.subtleText)
                        }
                    }
                    Spacer()
                    Text(store.emomWorkFinished ? "IN RIPOSO" : (store.emomActive ? "IN CORSO" : "IN PAUSA"))
                        .font(.caption2.weight(.black))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(accentColor.opacity(0.18), in: Capsule())
                        .overlay(Capsule().strokeBorder(accentColor.opacity(0.5), lineWidth: 1))
                        .foregroundStyle(accentColor)
                }

                // Timer tappabile
                VStack(spacing: 10) {
                    Text(formatDuration(store.emomRoundRemainingSeconds))
                        .font(.system(size: 76, weight: .black, design: .monospaced))
                        .foregroundStyle(store.emomWorkFinished ? .green : (isUrgent ? AppTheme.accent : (store.emomActive ? .white : AppTheme.subtleText)))
                        .contentTransition(.numericText(countsDown: true))

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Capsule()
                                .fill(accentColor)
                                .frame(width: max(0, geo.size.width * store.emomRoundProgressRatio))
                                .animation(.linear(duration: 0.25), value: store.emomRoundProgressRatio)
                        }
                    }
                    .frame(height: 8)

                    Text(store.emomWorkFinished
                         ? "Recupero guadagnato (\(store.emomRoundRemainingSeconds)s)"
                         : (store.emomActive ? "Tocca per mettere in pausa" : "Tocca per avviare • Tieni premuto per azzerare"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(store.emomWorkFinished ? .green : AppTheme.subtleText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .onTapGesture { store.toggleEmomTimer() }
                .onLongPressGesture { store.resetEmomTimer() }

                Button {
                    store.toggleEmomWorkFinished()
                } label: {
                    Label(
                        store.emomWorkFinished ? "In Riposo ✓" : "Lavoro Finito",
                        systemImage: "checkmark"
                    )
                    .font(.caption.weight(.black))
                    .textCase(.uppercase)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        store.emomWorkFinished ? Color.green.opacity(0.22) : AppTheme.secondarySurface,
                        in: Capsule()
                    )
                    .foregroundStyle(store.emomWorkFinished ? .green : .white)
                }

                // Sub-esercizi nel round
                if let subs = ex.subExercises, !subs.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                            HStack {
                                Text("\(idx + 1). \(sub.name)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text(subMetricText(sub))
                                    .font(.caption.monospacedDigit().weight(.black))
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
                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(20)
            .fitnessCard(cornerRadius: 28, borderColor: accentColor.opacity(0.65))

            // Strip pallini round scrollabile e centrata automaticamente (mai fuori schermo!)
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
                                        .fill(isCurrent ? AppTheme.accent : (isDone ? Color.green.opacity(0.85) : Color.white.opacity(0.2)))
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
        VStack(spacing: 18) {
            metricPillsRow(ex)

            VStack(spacing: 12) {
                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(.system(size: 92, weight: .black, design: .monospaced))
                    .foregroundStyle(isMaxTarget(ex.reps) ? AppTheme.accent : .white)
                Text("RIPETIZIONI TARGET")
                    .font(.caption.weight(.black))
                    .tracking(1.6)
                    .foregroundStyle(AppTheme.subtleText)
                weightBadge
                instructionButtonIfNeeded(ex)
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

        return VStack(spacing: 18) {
            metricPillsRow(ex)

            VStack(spacing: 14) {
                Text(ex.type == .cardio ? "CARDIO" : "ISOMETRIA")
                    .font(.caption.weight(.black))
                    .tracking(1.6)
                    .foregroundStyle(AppTheme.accent)

                Text(formatDuration(displaySeconds))
                    .font(.system(size: 76, weight: .black, design: .monospaced))
                    .foregroundStyle(isRunning ? .white : AppTheme.subtleText)
                    .contentTransition(.numericText(countsDown: !isMax))

                Text(isRunning ? "Tocca per pausa" : "Tocca per avviare • Tieni premuto per azzerare")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                    .multilineTextAlignment(.center)

                weightBadge
                instructionButtonIfNeeded(ex)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .contentShape(Rectangle())
            .onTapGesture { store.toggleIsometryTimer() }
            .onLongPressGesture { store.resetIsometryTimer() }
            .fitnessCard(cornerRadius: 28, borderColor: isRunning ? AppTheme.accent.opacity(0.6) : AppTheme.cardBorder)

            setProgressPills(count: ex.sets, currentIndex: store.currentSetIndex, prefix: "S")
        }
    }

    private func supersetStageView(_ ex: Exercise) -> some View {
        let subs = ex.subExercises ?? []
        return VStack(spacing: 14) {
            metricPillsRow(ex)

            VStack(spacing: 12) {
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
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isActive ? AppTheme.accentLight : AppTheme.subtleText)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isActive ? AppTheme.accent.opacity(0.16) : Color.black.opacity(0.35))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isActive ? AppTheme.accent.opacity(0.6) : Color.white.opacity(0.06), lineWidth: 1)
                    )
                }

                if store.isCurrentTargetDurationBased {
                    Button {
                        store.toggleIsometryTimer()
                    } label: {
                        HStack {
                            Image(systemName: store.isometryActive ? "pause.fill" : "play.fill")
                            Text(formatDuration(store.isCurrentTargetMaxDuration ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                                .font(.title3.monospacedDigit().weight(.black))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)
                    }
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
            metricPillsRow(ex)

            VStack(spacing: 12) {
                Text(formatDuration(store.circuitStopwatchElapsed))
                    .font(.system(size: 56, weight: .black, design: .monospaced))
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)

                Button {
                    store.toggleCircuitStopwatch()
                } label: {
                    Label(
                        store.circuitStopwatchActive ? "Pausa Cronometro" : "Avvia Cronometro",
                        systemImage: store.circuitStopwatchActive ? "pause.fill" : "play.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(AppTheme.secondarySurface, in: Capsule())
                    .foregroundStyle(.white)
                }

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
                    Text("Giri: " + store.circuitLapTimes.enumerated().map { "G\($0.offset + 1) \(formatDuration($0.element))" }.joined(separator: " · "))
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
            metricPillsRow(ex)

            VStack(spacing: 12) {
                Text("STEP \(store.currentPyramidStepIndex + 1) DI \(max(1, steps.count))")
                    .font(.caption.weight(.black))
                    .tracking(1.4)
                    .foregroundStyle(AppTheme.accent)
                Text(activeStep.map { isMaxTarget($0.reps) ? "MAX" : "\($0.reps)" } ?? "-")
                    .font(.system(size: 88, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                Text("RIPETIZIONI")
                    .font(.caption.weight(.bold))
                    .tracking(1.5)
                    .foregroundStyle(AppTheme.subtleText)
                weightBadge
                if let rest = activeStep?.restSeconds, rest > 0 {
                    Text("Recupero step: \(formatDuration(rest))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .fitnessCard(cornerRadius: 28)

            setProgressPills(count: max(1, steps.count), currentIndex: store.currentPyramidStepIndex, prefix: "P")
        }
    }

    // MARK: - Componenti Comuni

    private func metricPillsRow(_ ex: Exercise) -> some View {
        HStack(spacing: 8) {
            Text(store.currentHeaderBadgeText)
                .font(.caption.monospacedDigit().weight(.black))
                .foregroundStyle(AppTheme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(AppTheme.accent.opacity(0.15), in: Capsule())

            Text(ex.type.badgeName)
                .font(.caption2.weight(.black))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(AppTheme.card, in: Capsule())
        }
    }

    private var weightBadge: some View {
        Label(store.currentWeightLabel, systemImage: "scalemass.fill")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(AppTheme.accentLight)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(AppTheme.secondarySurface, in: Capsule())
    }

    @ViewBuilder
    private func instructionButtonIfNeeded(_ ex: Exercise) -> some View {
        if let note = ex.instructionNote, !note.isEmpty {
            Button(action: onInstructionTap) {
                Label("Note tecniche", systemImage: "info.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.accent)
            }
            .padding(.top, 2)
        }
    }

    private func setProgressPills(count: Int, currentIndex: Int, prefix: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(0..<max(1, count), id: \.self) { idx in
                        let isCurrent = idx == currentIndex
                        let isDone = idx < currentIndex
                        Text("\(prefix)\(idx + 1)\(isDone ? " ✓" : "")")
                            .font(.caption2.monospacedDigit().weight(.black))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isCurrent ? AppTheme.accent.opacity(0.25) : (isDone ? Color.green.opacity(0.18) : AppTheme.card))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isCurrent ? AppTheme.accent : Color.white.opacity(0.08), lineWidth: 1)
                            )
                            .foregroundStyle(isCurrent ? .white : (isDone ? .green : AppTheme.subtleText))
                            .id(idx)
                    }
                }
                .padding(.horizontal, 8)
            }
            .onChange(of: currentIndex) { _, newValue in
                withAnimation {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
        }
    }

    private func subMetricText(_ sub: SubExercise) -> String {
        if sub.type.isDurationBased {
            return isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds)
        }
        return isMaxTarget(sub.reps) ? "MAX REPS" : "\(sub.reps) REPS"
    }
}
