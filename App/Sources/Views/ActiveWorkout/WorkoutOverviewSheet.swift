import SwiftUI

struct WorkoutOverviewSheet: View {
    let store: ActiveWorkoutStore
    let schedeStore: SchedeStore

    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(\.dismiss) private var dismiss

    @State private var editMode: EditMode = .inactive
    @State private var isEditingGeneralNote = false
    @State private var generalNoteDraft = ""
    @State private var editingExerciseIndex: Int?
    @State private var editingNoteIndex: Int?
    @State private var transitionRestEditingIndex: Int?
    @State private var isAddingExercise = false
    @State private var addToTemplate = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollViewReader { proxy in
                    List {
                        // Card stato sessione in cima
                        Section {
                            sessionSummaryCard
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))

                            if editMode == .inactive {
                                generalNoteCard
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 8, trailing: 16))
                            }
                        }

                        // Elenco esercizi riordinabili via drag & drop
                        Section {
                            ForEach(Array(store.scheda.exercises.enumerated()), id: \.element.id) { index, exercise in
                                VStack(spacing: 8) {
                                    exerciseOverviewCard(index: index, exercise: exercise)

                                    if editMode == .inactive && index < store.scheda.exercises.count - 1
                                        && exercise.transitionRestSeconds > 0
                                    {
                                        Button {
                                            Haptics.light()
                                            transitionRestEditingIndex = index
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "clock.fill")
                                                    .foregroundStyle(AppTheme.accent)
                                                Text("Pausa: \(formatDuration(exercise.transitionRestSeconds))")
                                                    .font(.caption.monospacedDigit().weight(.semibold))
                                                    .foregroundStyle(.white)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlassPill(tint: AppTheme.accent)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .id(index)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            }
                            .onMove { offsets, destination in
                                store.moveExerciseLive(from: offsets, to: destination)
                            }
                            .moveDisabled(editMode == .inactive)

                            if editMode == .inactive {
                                Button {
                                    Haptics.light()
                                    addToTemplate = false
                                    isAddingExercise = true
                                } label: {
                                    Label("Aggiungi esercizio", systemImage: "plus.circle.fill")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(AppTheme.accentLight)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 14)
                                        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .strokeBorder(
                                                    Color.white.opacity(0.18),
                                                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                                                )
                                        )
                                }
                                .pressScaleButtonStyle()
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .environment(\.editMode, $editMode)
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
                if store.scheda.exercises.count > 1 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(editMode == .active ? "Fine" : "Riordina") {
                            Haptics.selection()
                            withAnimation {
                                editMode = editMode == .active ? .inactive : .active
                            }
                        }
                        .foregroundStyle(AppTheme.accent)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { dismiss() }
                        .foregroundStyle(AppTheme.accent)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $isAddingExercise) {
                ExerciseEditorSheet(
                    exercise: Exercise(
                        id: UUID().uuidString,
                        type: .reps,
                        name: "",
                        sets: 3,
                        reps: 10,
                        durationSeconds: 30,
                        restSeconds: 60,
                        orderIndex: store.scheda.exercises.count
                    ),
                    isNew: true,
                    liveTemplate: $addToTemplate,
                    suggestionsProvider: { query in
                        schedeStore.exerciseHistorySuggestions(matching: query)
                    }
                ) { newExercise in
                    Task {
                        await store.addExerciseLive(
                            newExercise,
                            persistToTemplate: addToTemplate,
                            schedeStore: schedeStore,
                            syncManager: syncManager
                        )
                    }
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

    // MARK: - Stato Sessione

    private var sessionSummaryCard: some View {
        let total = max(1, store.scheda.exercises.count)
        let done = store.completedExercisesCount
        let progress = store.overallProgressFraction

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.scheda.nome)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(done) di \(total) completati")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.subtleText)
                }
                Spacer()
                Label(formatDuration(store.workoutElapsedSeconds), systemImage: "clock.fill")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accentLight)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppTheme.accent.opacity(0.14), in: Capsule())
            }

            ProgressView(value: progress)
                .tint(AppTheme.accent)
        }
        .padding(14)
        .heroFitnessCard(cornerRadius: 20, glowColor: AppTheme.accent)
    }

    // MARK: - Note Generali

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
            .buttonStyle(.plain)
        }
    }

    // MARK: - Card Esercizio

    private func exerciseOverviewCard(index: Int, exercise: Exercise) -> some View {
        let status = store.completionStatus(at: index)
        let isCurrent = index == store.currentExerciseIndex
        let isDone = status == .completed
        let isPartial = status == .partial
        let progress = store.exerciseProgressFraction(at: index)

        let borderColor: Color = {
            switch status {
            case .completed: return AppTheme.Semantic.success.opacity(0.5)
            case .inProgress: return AppTheme.accent
            case .partial: return AppTheme.Semantic.warning.opacity(0.45)
            case .notStarted: return AppTheme.cardBorder
            }
        }()

        let statusText: String = {
            switch status {
            case .completed: return "Completato"
            case .inProgress: return "In corso · \(store.currentHeaderBadgeText)"
            case .partial: return "Parziale"
            case .notStarted: return "Esercizio \(index + 1)"
            }
        }()

        let statusColor: Color = {
            switch status {
            case .completed: return AppTheme.Semantic.success
            case .inProgress: return AppTheme.accent
            case .partial: return AppTheme.Semantic.warning
            case .notStarted: return AppTheme.subtleText
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(statusText)
                        .font(.caption2.weight(.black))
                        .textCase(.uppercase)
                        .foregroundStyle(statusColor)
                    Text(exercise.name.isEmpty ? "Esercizio \(index + 1)" : exercise.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    HStack(spacing: 6) {
                        Text(exercise.summaryLine)
                            .foregroundStyle(isCurrent ? AppTheme.accentLight : AppTheme.subtleText)
                        if !exercise.type.isComplex, let w = exercise.weightKg, w > 0 {
                            Text("· \(formatWeight(w))")
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .font(.caption)
                    .lineLimit(1)
                }
                Spacer()

                if editMode == .inactive {
                    Button {
                        store.toggleExerciseCompleted(at: index)
                    } label: {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isDone ? AppTheme.Semantic.success : (isPartial ? AppTheme.Semantic.warning : AppTheme.subtleText))
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isDone ? "Segna come da fare" : "Segna come completato")
                }
            }

            if (isCurrent || isPartial) && progress > 0 && !isDone {
                ProgressView(value: progress)
                    .tint(isCurrent ? AppTheme.accent : AppTheme.Semantic.warning)
            }

            // Sub-esercizi o step compatti
            if let subs = exercise.subExercises, !subs.isEmpty {
                let compactSubs = subs.map { sub in
                    let metric =
                        sub.type.isDurationBased
                        ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                        : (isMaxTarget(sub.reps) ? "MAX" : "\(sub.reps)")
                    return "\(sub.name) (\(metric))"
                }.joined(separator: " · ")
                Text(compactSubs)
                    .font(.caption2)
                    .foregroundStyle(AppTheme.subtleText)
                    .lineLimit(2)
            } else if let steps = exercise.pyramidSteps, !steps.isEmpty {
                let compactSteps = steps.map { step in
                    step.type.isDurationBased
                        ? (isMaxTarget(step.durationSeconds) ? "MAX" : formatDuration(step.durationSeconds))
                        : (isMaxTarget(step.reps) ? "MAX" : "\(step.reps)")
                }.joined(separator: " → ")
                Text("Step: \(compactSteps)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AppTheme.subtleText)
                    .lineLimit(1)
            }

            // Eventuali risultati già registrati (MAX o tempi giro circuito)
            if let recordsText = recordedResultsSummary(for: exercise) {
                Text(recordsText)
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AppTheme.Semantic.success)
            }

            if store.hasNote(at: index) {
                Text(store.exerciseNote(at: index))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if editMode == .inactive {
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
                        .buttonStyle(.plain)
                    }

                    Button {
                        editingNoteIndex = index
                    } label: {
                        Label(store.hasNote(at: index) ? "Modifica" : "Nota", systemImage: "doc.text")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(AppTheme.secondarySurface, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    if index < store.scheda.exercises.count - 1 {
                        Button {
                            transitionRestEditingIndex = index
                        } label: {
                            Image(systemName: exercise.transitionRestSeconds > 0 ? "clock.fill" : "clock")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    exercise.transitionRestSeconds > 0
                                        ? AppTheme.accent.opacity(0.18)
                                        : AppTheme.secondarySurface,
                                    in: Capsule()
                                )
                                .foregroundStyle(exercise.transitionRestSeconds > 0 ? AppTheme.accent : AppTheme.subtleText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Imposta pausa dopo \(exercise.name)")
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
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 20, borderColor: borderColor)
    }

    private func recordedResultsSummary(for exercise: Exercise) -> String? {
        if let laps = exercise.lapDurationsSeconds, laps.contains(where: { $0 > 0 }) {
            return laps.enumerated().map { "G\($0.offset + 1): \($0.element > 0 ? formatDuration($0.element) : "—")" }
                .joined(separator: " · ")
        }
        guard let records = exercise.completedSetsRecords, records.contains(where: { ($0 ?? 0) > 0 }) else {
            return nil
        }
        let items = records.enumerated().compactMap { idx, val -> String? in
            guard let v = val, WorkoutLimits.validRecord(v) else { return nil }
            let rounded = Int(v.rounded())
            if exercise.type == .pyramid, let steps = exercise.pyramidSteps, steps.indices.contains(idx) {
                return "St\(idx + 1): \(steps[idx].type.isDurationBased ? formatDuration(rounded) : "\(rounded) rep")"
            }
            if exercise.type == .isometry || exercise.type == .cardio {
                return "S\(idx + 1): \(formatDuration(rounded))"
            }
            return "S\(idx + 1): \(rounded) rep"
        }
        return items.isEmpty ? nil : items.joined(separator: " · ")
    }
}
