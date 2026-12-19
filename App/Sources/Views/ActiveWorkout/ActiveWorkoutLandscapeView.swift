import SwiftUI

struct ActiveWorkoutLandscapeView: View {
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
        VStack(spacing: 8) {
            // Top Bar Compatta
            HStack(spacing: 10) {
                Button(action: onExitTap) {
                    Label("Esci", systemImage: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppTheme.card, in: Capsule())
                }

                Button(action: onOverviewTap) {
                    HStack(spacing: 5) {
                        Circle().fill(AppTheme.accent).frame(width: 6, height: 6)
                        Text("\(store.currentExerciseIndex + 1) di \(max(1, store.scheda.exercises.count))")
                            .font(.caption.monospacedDigit().weight(.bold))
                        Image(systemName: "list.bullet").font(.caption2)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppTheme.card, in: Capsule())
                }

                Spacer()

                Label(formatDuration(store.workoutElapsedSeconds), systemImage: "clock")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.subtleText)

                Button {
                    voiceCoach.isVoiceCoachEnabled.toggle()
                    Haptics.light()
                } label: {
                    Image(systemName: voiceCoach.isVoiceCoachEnabled ? "waveform.circle.fill" : "waveform.circle")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(voiceCoach.isVoiceCoachEnabled ? AppTheme.accent : AppTheme.subtleText)
                        .frame(width: 30, height: 30)
                        .background(AppTheme.card, in: Circle())
                }

                Button {
                    voiceCommands.toggleListening()
                    Haptics.light()
                } label: {
                    Image(systemName: voiceCommands.isListening ? "mic.fill" : "mic.slash.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(voiceCommands.isListening ? .red : AppTheme.subtleText)
                        .frame(width: 30, height: 30)
                        .background(AppTheme.card, in: Circle())
                }

                Button {
                    audioManager.isAudioEnabled.toggle()
                    Haptics.light()
                } label: {
                    Image(systemName: audioManager.isAudioEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(audioManager.isAudioEnabled ? AppTheme.accent : AppTheme.subtleText)
                        .frame(width: 30, height: 30)
                        .background(AppTheme.card, in: Circle())
                }
            }
            .padding(.horizontal, 14)

            // Contenuto a 2 colonne
            HStack(spacing: 14) {
                // Colonna Sinistra: Contesto esercizio + timeline + footer
                if let ex = store.currentExercise {
                    VStack(spacing: 10) {
                        HStack {
                            Button {
                                store.previousExercise()
                            } label: {
                                Image(systemName: "arrow.left")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 32, height: 32)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .disabled(store.currentExerciseIndex == 0)

                            VStack(spacing: 2) {
                                Text(store.currentHeaderBadgeText)
                                    .font(.caption2.monospacedDigit().weight(.black))
                                    .foregroundStyle(AppTheme.accent)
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
                                    .frame(width: 32, height: 32)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .disabled(store.isLastExercise)
                        }

                        // Carico + info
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

                        // Timeline Compatta scrollabile (nessun overflow anche con 30 round EMOM)
                        landscapeTimeline(ex)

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
                                            Text(sub.type.isDurationBased
                                                 ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                                                 : (isMaxTarget(sub.reps) ? "MAX REPS" : "\(sub.reps) REPS"))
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

                        // Footer prossimo recupero
                        HStack {
                            Text("PROSSIMO RECUPERO")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AppTheme.subtleText)
                            Spacer()
                            Text(store.nextRecoveryLabel)
                                .font(.caption.monospacedDigit().weight(.black))
                                .foregroundStyle(AppTheme.accent)
                        }
                        .padding(.top, 4)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .fitnessCard(cornerRadius: 22)
                }

                // Colonna Destra: Hero Display + CTA
                VStack(spacing: 12) {
                    Spacer()

                    if store.isResting {
                        Text("RECUPERO")
                            .font(.caption.weight(.black))
                            .tracking(1.4)
                            .foregroundStyle(AppTheme.accent)
                        Text(formatDuration(store.restRemainingSeconds))
                            .font(.system(size: 72, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                        HStack(spacing: 12) {
                            Button("-15s") { store.adjustRest(deltaSeconds: -15) }
                                .font(.caption.monospacedDigit().weight(.black))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(AppTheme.secondarySurface, in: Capsule())
                                .foregroundStyle(.white)
                            Button("+15s") { store.adjustRest(deltaSeconds: 15) }
                                .font(.caption.monospacedDigit().weight(.black))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(AppTheme.secondarySurface, in: Capsule())
                                .foregroundStyle(.white)
                        }
                    } else if let ex = store.currentExercise {
                        heroDisplay(ex)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        Button(action: onNoteTap) {
                            Image(systemName: "doc.text.fill")
                                .foregroundStyle(store.hasNote(at: store.currentExerciseIndex) ? AppTheme.accent : .white)
                                .frame(width: 48, height: 48)
                                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        if store.canUseRepCounter {
                            Button(action: onRepCounterTap) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .foregroundStyle(AppTheme.accentLight)
                                    .frame(width: 48, height: 48)
                                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }

                        Button {
                            store.completePrimaryAction()
                        } label: {
                            Text(store.primaryButtonTitle.uppercased())
                                .font(.subheadline.weight(.black))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundStyle(.black)
                        }
                    }
                }
                .padding(14)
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
                    .font(.system(size: 72, weight: .black, design: .monospaced))
                    .foregroundStyle(store.emomWorkFinished ? .green : (store.emomActive ? .white : AppTheme.subtleText))
                    .onTapGesture { store.toggleEmomTimer() }
                    .onLongPressGesture { store.resetEmomTimer() }
                Button {
                    store.toggleEmomWorkFinished()
                } label: {
                    Text(store.emomWorkFinished ? "In Riposo ✓" : "Lavoro Finito")
                        .font(.caption.weight(.black))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(store.emomWorkFinished ? Color.green.opacity(0.25) : AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(store.emomWorkFinished ? .green : .white)
                }
            }
        case .isometry, .cardio:
            let isMax = store.isCurrentTargetMaxDuration
            Text(formatDuration(isMax ? store.isometryStopwatchElapsed : store.isometryRemainingSeconds))
                .font(.system(size: 72, weight: .black, design: .monospaced))
                .foregroundStyle((isMax ? store.isometryStopwatchActive : store.isometryActive) ? .white : AppTheme.subtleText)
                .onTapGesture { store.toggleIsometryTimer() }
                .onLongPressGesture { store.resetIsometryTimer() }
        case .circuit:
            VStack(spacing: 8) {
                Text(formatDuration(store.circuitStopwatchElapsed))
                    .font(.system(size: 62, weight: .black, design: .monospaced))
                    .foregroundStyle(store.circuitStopwatchActive ? .white : AppTheme.subtleText)
                Button(store.circuitStopwatchActive ? "Pausa" : "Avvia") {
                    store.toggleCircuitStopwatch()
                }
                .font(.caption.weight(.black))
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(AppTheme.secondarySurface, in: Capsule())
                .foregroundStyle(.white)
            }
        case .pyramid:
            let reps = store.currentPyramidStep?.reps ?? 0
            VStack(spacing: 4) {
                Text(isMaxTarget(reps) ? "MAX" : "\(reps)")
                    .font(.system(size: 78, weight: .black, design: .monospaced))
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
                if let sub = store.currentSubExercise {
                    Text(sub.type.isDurationBased
                         ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                         : (isMaxTarget(sub.reps) ? "MAX REPS" : "\(sub.reps) REPS"))
                        .font(.title.monospacedDigit().weight(.black))
                        .foregroundStyle(AppTheme.accent)
                }
            }
        case .reps:
            VStack(spacing: 4) {
                Text(isMaxTarget(ex.reps) ? "MAX" : "\(ex.reps)")
                    .font(.system(size: 80, weight: .black, design: .monospaced))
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
                HStack(spacing: 6) {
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
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isCurrent ? AppTheme.accent.opacity(0.28) : (isDone ? Color.green.opacity(0.18) : Color.white.opacity(0.06)))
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
                withAnimation {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
            .onAppear {
                proxy.scrollTo(currentIdx, anchor: .center)
            }
        }
    }
}
