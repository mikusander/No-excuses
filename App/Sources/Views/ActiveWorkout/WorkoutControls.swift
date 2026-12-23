import SwiftUI

struct WorkoutHeader: View {
    let store: ActiveWorkoutStore
    let voice: WorkoutVoiceCommandManager
    let exit: () -> Void
    let overview: () -> Void
    let note: () -> Void
    let counter: () -> Void
    var onAudioModeCycled: (AudioMode) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var typeSize
    private let audio = WorkoutAudioManager.shared
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        VStack(spacing: AppTheme.Spacing.tight) {
            LiquidGlassContainer(spacing: 8) {
                ZStack {
                    // Centro assoluto: pillola Panoramica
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

                    // Estremità sinistra e destra
                    HStack(spacing: AppTheme.Spacing.compact) {
                        Button(action: exit) {
                            Image(systemName: "xmark")
                                .frame(width: AppTheme.touchSize, height: AppTheme.touchSize)
                                .liquidGlassCircle()
                        }
                        .accessibilityLabel("Esci dall’allenamento")

                        Spacer(minLength: 0)

                        if typeSize.isAccessibilitySize {
                            WorkoutTools(store: store, note: note, counter: counter)
                        }
                        if verticalSize == .compact { elapsed }
                        HStack(spacing: 0) {
                            Button {
                                audio.cycleAudioMode()
                                onAudioModeCycled(audio.audioMode)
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
                                    .foregroundStyle(voice.isListening ? AppTheme.Semantic.danger : AppTheme.subtleText)
                                    .frame(width: AppTheme.touchSize, height: AppTheme.touchSize)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel(voice.isListening ? "Disattiva comandi vocali" : "Attiva comandi vocali")
                        }
                        .liquidGlassPill()
                    }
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

/// Card condivisa "In arrivo" mostrata durante il recupero (Portrait & Landscape).
struct UpcomingRestCard: View {
    let details: ActiveWorkoutStore.UpcomingRestDetails
    var compact: Bool = false
    var onWeightTap: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            HStack(spacing: 8) {
                Text(details.badge.uppercased())
                    .font(.system(size: 10, weight: .black))
                    .tracking(0.6)
                    .foregroundStyle(AppTheme.Semantic.rest)

                if let structureBadge = details.structureBadge {
                    Text(structureBadge)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AppTheme.secondarySurface, in: Capsule())
                }

                Spacer(minLength: 4)

                if !details.positionLabel.isEmpty {
                    Text(details.positionLabel)
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                }
            }

            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(details.title)
                        .font(compact ? .subheadline.weight(.bold) : .headline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(compact ? 1 : 2)
                    if !details.targetLabel.isEmpty {
                        Text(details.targetLabel)
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(AppTheme.accentLight)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)

                if details.canEditWeight {
                    Button {
                        Haptics.light()
                        onWeightTap()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "scalemass.fill")
                            Text(details.weightLabel)
                            Image(systemName: "pencil")
                                .font(.system(size: 9, weight: .bold))
                                .opacity(0.75)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accentLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .liquidGlassPill(tint: AppTheme.accent)
                    }
                    .pressScaleButtonStyle()
                    .accessibilityLabel("Modifica carico prossimo set: \(details.weightLabel)")
                } else if details.weightKg != nil {
                    Label(details.weightLabel, systemImage: "scalemass.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                }
            }

            if !details.subExercises.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(details.subExercises.prefix(compact ? 3 : 5).enumerated()), id: \.element.id) { idx, sub in
                        HStack {
                            Text("\(idx + 1). \(sub.name)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            Spacer()
                            Text(
                                sub.type.isDurationBased
                                    ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                                    : (isMaxTarget(sub.reps) ? "MAX reps" : "\(sub.reps) reps")
                            )
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(AppTheme.accentLight)
                            if let w = sub.weightKg, w > 0 {
                                Text("· \(formatWeight(w))")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let note = details.instructionNote, !note.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.subtleText)
                        .padding(.top, 1)
                    Text(note)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(compact ? 1 : 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 10 : 14)
        .fitnessCard(cornerRadius: compact ? 16 : 20, borderColor: AppTheme.Semantic.rest.opacity(0.28))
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

extension View {
    func exerciseSwipe(_ store: ActiveWorkoutStore) -> some View {
        contentShape(Rectangle()).simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { gesture in
                let delta = gesture.translation
                guard abs(delta.width) >= 60, abs(delta.height) < 48,
                    !store.isResting, !store.isSavingWorkout, !store.isCompleted, store.pendingMaxRecordRequest == nil
                else { return }
                if delta.width < 0 { store.nextExercise() } else { store.previousExercise() }
            })
    }
}

struct WorkoutTimeline: View {
    let store: ActiveWorkoutStore
    let exercise: Exercise
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editingSlot: Int?
    @State private var input = ""

    private var editable: Bool {
        [.reps, .isometry, .cardio, .pyramid].contains(exercise.type)
    }

    private func label(_ index: Int) -> String {
        let stride = store.timelineStride
        let outer = index / stride + 1
        let inner = index % stride + 1
        switch exercise.type {
        case .emom: return exercise.sets > 1 ? "Set \(outer) · R\(inner)" : "Round \(inner)"
        case .superset: return "Round \(outer) · \(inner)"
        case .circuit: return "Giro \(outer)"
        case .pyramid: return "Step \(index + 1)"
        default: return "Set \(index + 1)"
        }
    }

    private func timed(_ slot: Int) -> Bool {
        if exercise.type == .pyramid, let steps = exercise.pyramidSteps, steps.indices.contains(slot) {
            return steps[slot].type.isDurationBased
        }
        return exercise.type == .cardio || exercise.type == .isometry
    }

    private func result(_ index: Int) -> Int? {
        guard let records = exercise.completedSetsRecords, records.indices.contains(index),
            let value = records[index], WorkoutLimits.validRecord(value)
        else { return nil }
        return Int(value.rounded())
    }

    var body: some View {
        let current = store.timelineIndex
        if store.timelineCount > 1 || editable {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(0..<store.timelineCount, id: \.self) { index in
                            let selected = current == index
                            let completed = !selected && store.isSlotCompleted(exerciseId: exercise.id, slot: index)
                            let backgroundColor: Color =
                                selected
                                ? AppTheme.accent
                                : (completed ? AppTheme.accent.opacity(0.16) : AppTheme.card)
                            let foregroundColor: Color =
                                selected
                                ? .black
                                : (completed ? .white.opacity(0.75) : .white.opacity(0.85))
                            let borderColor: Color =
                                completed ? AppTheme.accent.opacity(0.32) : Color.clear

                            Button {
                                if selected && editable {
                                    input = result(index).map(String.init) ?? ""
                                    editingSlot = index
                                } else {
                                    store.selectPosition(index)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(label(index))
                                    if let value = result(index) {
                                        Text(timed(index) ? formatDuration(value) : "\(value) rep")
                                    }
                                    if selected && editable { Image(systemName: "pencil") }
                                }
                                .font(.subheadline.monospacedDigit().bold())
                                .foregroundStyle(foregroundColor)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(backgroundColor, in: Capsule())
                                .overlay(
                                    Capsule().strokeBorder(borderColor, lineWidth: completed ? 1 : 0)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(selected && !editable)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityValue(completed ? "Completato" : (selected ? "Attivo" : "Da eseguire"))
                            .accessibilityHint(selected ? (editable ? "Modifica risultato" : "") : "Vai a questa posizione")
                            .id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .defaultScrollAnchor(.center, for: .alignment)
                .frame(height: 44)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .onChange(of: current, initial: true) { old, new in
                    withAnimation(reduceMotion || old == new ? nil : .easeOut(duration: 0.2)) {
                        proxy.scrollTo(new, anchor: .center)
                    }
                }
            }
            .id(exercise.id)
            .alert(
                "Risultato · " + label(editingSlot ?? current),
                isPresented: Binding(
                    get: { editingSlot != nil }, set: { if !$0 { editingSlot = nil } }
                ), presenting: editingSlot
            ) { slot in
                TextField(timed(slot) ? "Secondi" : "Ripetizioni", text: $input).keyboardType(.numberPad)
                Button("Salva") {
                    if let value = WorkoutLimits.record(input) {
                        store.editResult(value, exerciseID: exercise.id, slot: slot)
                    }
                }.disabled(WorkoutLimits.record(input) == nil)
                if result(slot) != nil {
                    Button("Rimuovi risultato", role: .destructive) {
                        store.editResult(nil, exerciseID: exercise.id, slot: slot)
                    }
                }
                Button("Annulla", role: .cancel) {}
            } message: { slot in
                Text(timed(slot) ? "Durata effettiva in secondi" : "Ripetizioni effettuate")
            }
        }
    }
}

struct TimerGestureModifier: ViewModifier {
    let toggle: () -> Void
    let reset: () -> Void
    @GestureState private var isPressing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .scaleEffect(isPressing && !reduceMotion ? 0.96 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isPressing)
            .gesture(
                LongPressGesture(minimumDuration: 0.55)
                    .updating($isPressing) { current, state, _ in
                        state = current
                    }
                    .exclusively(before: TapGesture())
                    .onEnded { action in
                        switch action {
                        case .first: reset()
                        case .second: toggle()
                        }
                    }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle() }
            .accessibilityAction(named: "Reimposta timer") { reset() }
    }
}

extension View {
    func timerGestures(toggle: @escaping () -> Void, reset: @escaping () -> Void) -> some View {
        modifier(TimerGestureModifier(toggle: toggle, reset: reset))
    }
}
