import SwiftUI

struct SchedaPreviewSheet: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftScheda: Scheda
    @State private var hasUnsavedChanges = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var editingIndex: Int?
    @State private var transitionRestEditingIndex: Int?
    @State private var isFullEditorPresented = false
    @State private var isWorkoutPlaceholderPresented = false

    init(userId: String, initialScheda: Scheda) {
        self.userId = userId
        self._draftScheda = State(initialValue: initialScheda)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        if let errorMessage {
                            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        ForEach(Array(draftScheda.exercises.enumerated()), id: \.element.id) { index, exercise in
                            VStack(spacing: 10) {
                                Button {
                                    Haptics.light()
                                    editingIndex = index
                                } label: {
                                    exerciseCard(index: index, exercise: exercise)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if index < draftScheda.exercises.count - 1 {
                                    Button {
                                        Haptics.light()
                                        transitionRestEditingIndex = index
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: exercise.transitionRestSeconds > 0 ? "clock.fill" : "plus.circle")
                                                .foregroundStyle(exercise.transitionRestSeconds > 0 ? AppTheme.accent : AppTheme.subtleText)
                                            Text(exercise.transitionRestSeconds > 0
                                                 ? "Pausa tra esercizi: \(formatDuration(exercise.transitionRestSeconds))"
                                                 : "Aggiungi pausa tra esercizi")
                                                .font(.caption.monospacedDigit().weight(.semibold))
                                                .foregroundStyle(exercise.transitionRestSeconds > 0 ? .white : AppTheme.subtleText)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .liquidGlassPill(tint: exercise.transitionRestSeconds > 0 ? AppTheme.accent : nil)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if draftScheda.exercises.isEmpty {
                            ContentUnavailableView(
                                "Scheda Vuota",
                                systemImage: "list.bullet.clipboard",
                                description: Text("Questa scheda non contiene ancora esercizi.")
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 100)
                }
            }
            .navigationTitle(draftScheda.nome)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isFullEditorPresented = true
                    } label: {
                        Label("Modifica", systemImage: "pencil")
                    }
                }
                if hasUnsavedChanges {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            Task { await saveChanges() }
                        } label: {
                            if isSaving {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Salva").bold()
                            }
                        }
                        .disabled(isSaving)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                LiquidGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        if hasUnsavedChanges {
                            Button {
                                Task { await saveChanges() }
                            } label: {
                                Text(isSaving ? "Salvataggio..." : "Salva")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                            }
                            .appleSecondaryButtonStyle()
                            .disabled(isSaving)
                        }

                        Button {
                            Haptics.medium()
                            isWorkoutPlaceholderPresented = true
                        } label: {
                            Label("Inizia Allenamento", systemImage: "play.fill")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                        }
                        .applePrimaryButtonStyle()
                        .disabled(draftScheda.exercises.isEmpty)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .sheet(isPresented: Binding(
                get: { editingIndex != nil },
                set: { if !$0 { editingIndex = nil } }
            )) {
                if let idx = editingIndex, draftScheda.exercises.indices.contains(idx) {
                    ExerciseEditorSheet(
                        exercise: draftScheda.exercises[idx],
                        isNew: false,
                        suggestionsProvider: { query in
                            schedeStore.exerciseHistorySuggestions(matching: query)
                        }
                    ) { updated in
                        draftScheda.exercises[idx] = updated
                        hasUnsavedChanges = true
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { transitionRestEditingIndex != nil },
                set: { if !$0 { transitionRestEditingIndex = nil } }
            )) {
                if let idx = transitionRestEditingIndex,
                   draftScheda.exercises.indices.contains(idx),
                   draftScheda.exercises.indices.contains(idx + 1) {
                    TransitionRestSheet(
                        fromExerciseName: draftScheda.exercises[idx].name,
                        toExerciseName: draftScheda.exercises[idx + 1].name,
                        initialSeconds: draftScheda.exercises[idx].transitionRestSeconds
                    ) { seconds in
                        draftScheda.exercises[idx].transitionRestSeconds = seconds
                        hasUnsavedChanges = true
                    }
                }
            }
            .sheet(isPresented: $isFullEditorPresented) {
                WorkoutEditorView(
                    userId: userId,
                    existingScheda: draftScheda,
                    initialFolderId: FolderRepository.folderForScheda(
                        schedaId: draftScheda.idScheda,
                        state: schedeStore.folderState
                    )
                ) { updated, _ in
                    draftScheda = updated
                    hasUnsavedChanges = false
                }
            }
            .fullScreenCover(isPresented: $isWorkoutPlaceholderPresented) {
                ActiveWorkoutView(userId: userId, scheda: draftScheda) {
                    isWorkoutPlaceholderPresented = false
                    Task {
                        await homeStore.loadDashboard(
                            userId: userId,
                            schede: schedeStore.schede,
                            folderState: schedeStore.folderState
                        )
                        await historyStore.loadAndSync(userId: userId)
                    }
                    dismiss()
                }
                .environment(schedeStore)
            }
        }
    }

    private func exerciseCard(index: Int, exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(index + 1)")
                    .font(.caption.monospacedDigit().weight(.black))
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.accent.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name.isEmpty ? "Esercizio \(index + 1)" : exercise.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(exercise.summaryLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accentLight)
                }

                Spacer()

                if exercise.type != .reps {
                    Text(exercise.type.badgeName)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            // Dettagli sub-esercizi per Superset / Circuito / EMOM
            if let subs = exercise.subExercises, !subs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(subs.enumerated()), id: \.element.id) { subIdx, sub in
                        HStack {
                            Text("\(subIdx + 1). \(sub.name)")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            Spacer()
                            Text(subMetricLabel(sub))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accentLight)
                            if let w = sub.weightKg, w > 0 {
                                Text("· \(formatWeight(w))")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                    }
                }
                .padding(.leading, 34)
            }

            // Dettagli step piramidali
            if let steps = exercise.pyramidSteps, !steps.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { stepIdx, step in
                        HStack {
                            Text("Step \(stepIdx + 1)")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.92))
                            Spacer()
                            Text(isMaxTarget(step.reps) ? "MAX reps" : "\(step.reps) reps")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accentLight)
                            Text("· \(formatWeight(step.weightKg))")
                                .font(.caption)
                                .foregroundStyle(AppTheme.subtleText)
                            Text("· \(formatDuration(step.restSeconds))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppTheme.subtleText)
                        }
                    }
                }
                .padding(.leading, 34)
            }

            // Peso e note per esercizi singoli
            if !exercise.type.isComplex {
                HStack(spacing: 12) {
                    Label(formatWeight(exercise.weightKg), systemImage: "scalemass.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                    if let note = exercise.instructionNote, !note.isEmpty {
                        Label(note, systemImage: "note.text")
                            .font(.caption)
                            .foregroundStyle(AppTheme.subtleText)
                            .lineLimit(1)
                    }
                }
                .padding(.leading, 34)
            } else if let note = exercise.instructionNote, !note.isEmpty {
                Label(note, systemImage: "note.text")
                    .font(.caption)
                    .foregroundStyle(AppTheme.subtleText)
                    .lineLimit(2)
                    .padding(.leading, 34)
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20)
    }

    private func subMetricLabel(_ sub: SubExercise) -> String {
        if sub.type.isDurationBased {
            return isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds)
        }
        return isMaxTarget(sub.reps) ? "MAX reps" : "\(sub.reps) reps"
    }

    private func saveChanges() async {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }
        do {
            let refreshed = try await schedeStore.saveUpdatedScheda(draftScheda, userId: userId)
            draftScheda = refreshed
            hasUnsavedChanges = false
            homeStore.updateRecommendations(
                schede: schedeStore.schede,
                folderState: schedeStore.folderState
            )
        } catch {
            Haptics.error()
            errorMessage = "Errore durante il salvataggio: \(error.localizedDescription)"
        }
    }
}
