import SwiftUI

struct WorkoutHeader: View {
    let store: ActiveWorkoutStore
    let voice: WorkoutVoiceCommandManager
    let exit: () -> Void
    let overview: () -> Void
    let note: () -> Void
    let counter: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private let audio = WorkoutAudioManager.shared
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        VStack(spacing: AppTheme.Spacing.tight) {
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: AppTheme.Spacing.compact) {
                    Button(action: exit) {
                        Image(systemName: "xmark")
                            .frame(width: AppTheme.touchSize, height: AppTheme.touchSize)
                            .liquidGlassCircle()
                    }
                    .accessibilityLabel("Esci dall’allenamento")

                    Button(action: overview) {
                        if typeSize.isAccessibilitySize && verticalSize != .compact {
                            Image(systemName: "list.bullet")
                                .frame(width: 44, height: 44)
                                .liquidGlassCircle()
                        } else {
                            Label("\(store.currentExerciseIndex + 1) / \(store.scheda.exercises.count)", systemImage: "list.bullet")
                                .monospacedDigit()
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .liquidGlassPill()
                        }
                    }
                    .accessibilityLabel("Panoramica")
                    .accessibilityValue("Esercizio \(store.currentExerciseIndex + 1) di \(store.scheda.exercises.count)")
                    Spacer(minLength: 0)
                    if typeSize.isAccessibilitySize {
                        WorkoutTools(store: store, note: note, counter: counter)
                    }
                    if verticalSize == .compact { elapsed }
                    HStack(spacing: 0) {
                        Button {
                            audio.cycleAudioMode()
                        } label: {
                            Image(systemName: audio.audioMode.systemImage)
                                .foregroundStyle(audio.audioMode == .disabled ? AppTheme.subtleText : AppTheme.accent)
                                .frame(width: AppTheme.touchSize, height: AppTheme.touchSize)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Modalità audio")
                        .accessibilityValue(audio.audioMode.title)
                        Button {
                            voice.toggleListening()
                        } label: {
                            Image(systemName: voice.isListening ? "mic.fill" : "mic.slash")
                                .foregroundStyle(voice.isListening ? .red : AppTheme.subtleText)
                                .frame(width: AppTheme.touchSize, height: AppTheme.touchSize)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(voice.isListening ? "Disattiva comandi vocali" : "Attiva comandi vocali")
                    }
                    .liquidGlassPill()
                }
                .buttonStyle(.plain)
                .font(.subheadline.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            }
            if verticalSize != .compact {
                HStack {
                    if typeSize.isAccessibilitySize {
                        Text("\(store.currentExerciseIndex + 1) / \(store.scheda.exercises.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.subtleText)
                            .accessibilityHidden(true)
                    }
                    ProgressView(value: store.overallProgressFraction)
                        .tint(AppTheme.accent)
                        .accessibilityLabel("Avanzamento allenamento")
                    elapsed
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var elapsed: some View {
        Text(formatDuration(store.workoutElapsedSeconds))
            .font(.caption.monospacedDigit().weight(.medium))
            .foregroundStyle(AppTheme.subtleText)
            .accessibilityLabel("Tempo trascorso")
            .accessibilityValue(formatDurationCompact(store.workoutElapsedSeconds))
    }
}

private struct WorkoutTools: View {
    let store: ActiveWorkoutStore
    let note: () -> Void
    let counter: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            let hasNote = store.hasNote(at: store.currentExerciseIndex)
            Button(action: note) {
                Image(systemName: "note.text")
                    .foregroundStyle(hasNote ? AppTheme.accent : .white)
                    .frame(width: 46, height: 46)
                    .liquidGlassCircle()
            }
            .accessibilityLabel(hasNote ? "Modifica nota" : "Aggiungi nota")
            if store.canUseRepCounter {
                Button(action: counter) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .frame(width: 46, height: 46)
                        .liquidGlassCircle()
                }
                .accessibilityLabel("Conta ripetizioni")
            }
        }
        .font(.title3)
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

struct WorkoutActions: View {
    let store: ActiveWorkoutStore
    let note: () -> Void
    let counter: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 10) {
            if !typeSize.isAccessibilitySize {
                WorkoutTools(store: store, note: note, counter: counter)
            }

            Button {
                store.completePrimaryAction()
            } label: {
                Text(store.primaryButtonTitle)
                    .font(.headline)
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .applePrimaryButtonStyle()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

struct WorkoutTimerControls: View {
    let running: Bool
    let toggle: () -> Void
    let reset: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: toggle) {
                Label(running ? "Pausa" : "Avvia", systemImage: running ? "pause.fill" : "play.fill")
                    .font(.subheadline.bold())
            }
            Button(action: reset) {
                Image(systemName: "arrow.counterclockwise")
            }
            .accessibilityLabel("Azzera timer")
        }
        .appleSecondaryButtonStyle()
    }
}

/// Con spazio sufficiente centra il contenuto, altrimenti consente lo scorrimento.
struct WorkoutStage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content()
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
