import SwiftUI

struct WorkoutOverviewSheet: View {
    let store: ActiveWorkoutStore
    let schedeStore: SchedeStore

    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(\.dismiss) private var dismiss

    @State private var isEditingGeneralNote = false
    @State private var generalNoteDraft = ""
    @State private var editingExerciseIndex: Int?
    @State private var editingNoteIndex: Int?
    @State private var transitionRestEditingIndex: Int?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 12) {
                            generalNoteCard

                            ForEach(Array(store.scheda.exercises.enumerated()), id: \.element.id) { index, exercise in
                                VStack(spacing: 10) {
                                    exerciseOverviewCard(index: index, exercise: exercise)
                                        .id(index)

                                    if index < store.scheda.exercises.count - 1 {
                                        Button {
                                            Haptics.light()
                                            transitionRestEditingIndex = index
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: exercise.transitionRestSeconds > 0 ? "clock.fill" : "clock")
                                                    .foregroundStyle(
                                                        exercise.transitionRestSeconds > 0 ? AppTheme.accent : AppTheme.subtleText
                                                    )
                                                Text(
                                                    exercise.transitionRestSeconds > 0
                                                        ? "Pausa tra esercizi: \(formatDuration(exercise.transitionRestSeconds))"
                                                        : "Aggiungi pausa tra esercizi"
                                                )
                                                .font(.caption.monospacedDigit().weight(.semibold))
                                                .foregroundStyle(
                                                    exercise.transitionRestSeconds > 0 ? .white : AppTheme.subtleText
                                                )
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlassPill(tint: exercise.transitionRestSeconds > 0 ? AppTheme.accent : nil)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(16)
                    }
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            withAnimation(.easeOut(duration: 0.35)) {
                                proxy.scrollTo(store.currentExerciseIndex, anchor: .center)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Panoramica Scheda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { dismiss() }
                        .foregroundStyle(AppTheme.accent)
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { editingExerciseIndex != nil },
                    set: { if !$0 { editingExerciseIndex = nil } }
                )
            ) {
                if let idx = editingExerciseIndex, store.scheda.exercises.indices.contains(idx) {
                    LiveExerciseEditSheet(
                        exercise: store.scheda.exercises[idx],
                        isCurrentExercise: idx == store.currentExerciseIndex,
                        minSets: idx == store.currentExerciseIndex ? store.currentSetIndex + 1 : 1,
                        minEmomRounds: idx == store.currentExerciseIndex ? store.currentEmomRoundIndex + 1 : 1
                    ) { updated, persistToTemplate in
                        Task {
                            await store.updateExerciseLive(
                                at: idx,
                                updated: updated,
                                persistToTemplate: persistToTemplate,
                                schedeStore: schedeStore,
                                syncManager: syncManager
                            )
                        }
                    }
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { editingNoteIndex != nil },
                    set: { if !$0 { editingNoteIndex = nil } }
                )
            ) {
                if let idx = editingNoteIndex, store.scheda.exercises.indices.contains(idx) {
                    ExerciseNoteSheet(
                        exerciseName: store.scheda.exercises[idx].name,
                        initialNote: store.exerciseNote(at: idx)
                    ) { note in
                        store.saveExerciseNote(at: idx, text: note)
                    }
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { transitionRestEditingIndex != nil },
                    set: { if !$0 { transitionRestEditingIndex = nil } }
                )
            ) {
                if let idx = transitionRestEditingIndex,
                    store.scheda.exercises.indices.contains(idx),
                    store.scheda.exercises.indices.contains(idx + 1)
                {
                    TransitionRestSheet(
                        fromExerciseName: store.scheda.exercises[idx].name,
                        toExerciseName: store.scheda.exercises[idx + 1].name,
                        initialSeconds: store.scheda.exercises[idx].transitionRestSeconds
                    ) { seconds in
                        store.updateTransitionRest(at: idx, seconds: seconds)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var generalNoteCard: some View {
        if isEditingGeneralNote {
            VStack(alignment: .leading, spacing: 10) {
                Label("Note Generali Scheda", systemImage: "doc.text.fill")
                    .font(.caption.weight(.black))
                    .foregroundStyle(AppTheme.accent)
                TextField("Scrivi una nota per l'intera scheda...", text: $generalNoteDraft, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(10)
                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
                HStack {
                    Spacer()
                    Button("Annulla") { isEditingGeneralNote = false }
                        .foregroundStyle(AppTheme.subtleText)
                    Button("Salva") {
                        store.saveGeneralNote(generalNoteDraft)
                        isEditingGeneralNote = false
                    }
                    .bold()
                    .foregroundStyle(AppTheme.accent)
                }
            }
            .padding(14)
            .fitnessCard(cornerRadius: 18, borderColor: AppTheme.accent.opacity(0.5))
        } else if !store.generalNote.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Note Generali Scheda", systemImage: "doc.text.fill")
                        .font(.caption.weight(.black))
                        .foregroundStyle(AppTheme.accent)
                    Spacer()
                    Button("Modifica") {
                        generalNoteDraft = store.generalNote
                        isEditingGeneralNote = true
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.accent)
                }
                Text(store.generalNote)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(14)
            .fitnessCard(cornerRadius: 18, borderColor: AppTheme.accent.opacity(0.35))
        } else {
            Button {
                generalNoteDraft = ""
                isEditingGeneralNote = true
            } label: {
                Label("Aggiungi note per l'intera scheda", systemImage: "doc.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(AppTheme.accent.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [5]))
                    )
            }
        }
    }

    private func exerciseOverviewCard(index: Int, exercise: Exercise) -> some View {
        let isCurrent = index == store.currentExerciseIndex
        let isDone = index < store.currentExerciseIndex
        let progress = store.exerciseProgressFraction(at: index)
        let borderColor: Color = isCurrent ? AppTheme.accent : (isDone ? Color.green.opacity(0.45) : AppTheme.cardBorder)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isDone ? "Completato" : (isCurrent ? "In corso" : "Esercizio \(index + 1)"))
                        .font(.caption2.weight(.black))
                        .textCase(.uppercase)
                        .foregroundStyle(isDone ? .green : (isCurrent ? AppTheme.accent : AppTheme.subtleText))
                    Text(exercise.name.isEmpty ? "Esercizio \(index + 1)" : exercise.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(exercise.summaryLine)
                        .font(.caption)
                        .foregroundStyle(isCurrent ? AppTheme.accentLight : AppTheme.subtleText)
                }
                Spacer()
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            if isCurrent && progress > 0 {
                ProgressView(value: progress)
                    .tint(AppTheme.accent)
            }

            if store.hasNote(at: index) {
                Text(store.exerciseNote(at: index))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 8) {
                if !isCurrent {
                    Button {
                        store.jumpToExercise(index)
                        dismiss()
                    } label: {
                        Label("Vai", systemImage: "arrow.right")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AppTheme.accent.opacity(0.2), in: Capsule())
                            .foregroundStyle(AppTheme.accent)
                    }
                }

                Button {
                    editingNoteIndex = index
                } label: {
                    Label(store.hasNote(at: index) ? "Modifica Nota" : "Nota", systemImage: "doc.text")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(.white)
                }

                Spacer()

                Button {
                    editingExerciseIndex = index
                } label: {
                    Label("Parametri", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isCurrent ? AppTheme.accent : AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(isCurrent ? .black : .white)
                }
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 20, borderColor: borderColor)
    }
}
