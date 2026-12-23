import SwiftUI

struct SchedaPreviewSheet: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftScheda: Scheda
    @State private var hasUnsavedChanges = false
    @State private var isSaving = false
    @State private var isStartingWorkout = false
    @State private var errorMessage: String?
    @State private var saveSuccessMessage: String?
    @State private var editingIndex: Int?
    @State private var quickWeightIndex: Int?
    @State private var insertExerciseAtIndex: Int?
    @State private var transitionRestEditingIndex: Int?
    @State private var isFullEditorPresented = false
    @State private var isUnsavedExitDialogPresented = false
    @State private var isReplaceSessionDialogPresented = false
    @State private var activeLaunchPayload: PreviewLaunchPayload?

    init(userId: String, initialScheda: Scheda) {
        self.userId = userId
        self._draftScheda = State(initialValue: initialScheda)
    }

    private var isActiveCheckpoint: Bool {
        homeStore.activeCheckpoint?.schedaId == draftScheda.idScheda
    }

    private var otherActiveCheckpoint: ActiveWorkoutCheckpointMeta? {
        guard let meta = homeStore.activeCheckpoint, meta.schedaId != draftScheda.idScheda else {
            return nil
        }
        return meta
    }

    private var latestRunForScheda: WorkoutRunDetail? {
        historyStore.runs
            .filter { $0.idScheda == draftScheda.idScheda }
            .sorted { ($0.executionDate ?? .distantPast) > ($1.executionDate ?? .distantPast) }
            .first
    }

    private var latestParsedNotes: (dateLabel: String?, general: String, byIndex: [Int: String], byUniqueName: [String: String]) {
        guard let run = latestRunForScheda else {
            return (nil, "", [:], [:])
        }
        let parsed = WorkoutNoteParser.parse(notes: run.notes, exercises: draftScheda.exercises)
        let dateLabel = run.executionDate?.formatted(
            .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT"))
        )

        var nameCounts: [String: Int] = [:]
        for ex in draftScheda.exercises {
            let key = WorkoutNoteParser.normalizeName(ex.name)
            if !key.isEmpty { nameCounts[key, default: 0] += 1 }
        }
        let runParsed = WorkoutNoteParser.parse(notes: run.notes, exercises: run.exercisesSnapshot)
        var byUniqueName: [String: String] = [:]
        for (idx, text) in runParsed.exerciseNotesByIndex {
            guard run.exercisesSnapshot.indices.contains(idx) else { continue }
            let key = WorkoutNoteParser.normalizeName(run.exercisesSnapshot[idx].name)
            if !key.isEmpty, nameCounts[key] == 1 {
                byUniqueName[key] = text
            }
        }
        return (dateLabel, parsed.generalNote, parsed.exerciseNotesByIndex, byUniqueName)
    }

    private func latestNote(
        for index: Int,
        exercise: Exercise,
        parsed: (dateLabel: String?, general: String, byIndex: [Int: String], byUniqueName: [String: String])
    ) -> String? {
        if let direct = parsed.byIndex[index], !direct.isEmpty {
            return direct
        }
        let key = WorkoutNoteParser.normalizeName(exercise.name)
        if !key.isEmpty, let byName = parsed.byUniqueName[key], !byName.isEmpty {
            return byName
        }
        return nil
    }

    var body: some View {
        let notesInfo = latestParsedNotes

        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        summaryBar(lastDateLabel: notesInfo.dateLabel)

                        if let errorMessage {
                            Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppTheme.Semantic.danger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    AppTheme.Semantic.danger.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }

                        if let saveSuccessMessage {
                            Label(saveSuccessMessage, systemImage: "checkmark.circle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.Semantic.success)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    AppTheme.Semantic.success.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }

                        if !notesInfo.general.isEmpty {
                            latestGeneralNoteCard(text: notesInfo.general, dateLabel: notesInfo.dateLabel)
                        }

                        ForEach(Array(draftScheda.exercises.enumerated()), id: \.element.id) { index, exercise in
                            let lastNote = latestNote(for: index, exercise: exercise, parsed: notesInfo)

                            VStack(spacing: 8) {
                                exerciseCard(index: index, exercise: exercise, lastSessionNote: lastNote)

                                // Separatore pulito: mostra la pausa SOLO se > 0
                                if index < draftScheda.exercises.count - 1 && exercise.transitionRestSeconds > 0 {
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
                                    .pressScaleButtonStyle()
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

                        // Pulsante Aggiungi Nuovo Esercizio a fondo lista
                        Button {
                            Haptics.light()
                            insertExerciseAtIndex = draftScheda.exercises.count
                        } label: {
                            Label("Aggiungi Nuovo Esercizio", systemImage: "plus.circle.fill")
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
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 108)
                }
            }
            .interactiveDismissDisabled(hasUnsavedChanges || isSaving || isStartingWorkout)
            .navigationTitle(draftScheda.nome)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        if hasUnsavedChanges {
                            isUnsavedExitDialogPresented = true
                        } else {
                            dismiss()
                        }
                    }
                    .disabled(isSaving || isStartingWorkout)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isFullEditorPresented = true
                    } label: {
                        Label("Modifica", systemImage: "pencil")
                    }
                    .disabled(isSaving || isStartingWorkout)
                }
            }
            .safeAreaInset(edge: .bottom) {
                LiquidGlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        if hasUnsavedChanges {
                            Button {
                                Task { await saveChanges() }
                            } label: {
                                Text(isSaving && !isStartingWorkout ? "Salvataggio..." : "Salva")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                            }
                            .appleSecondaryButtonStyle()
                            .disabled(isSaving || isStartingWorkout)
                        }

                        Button {
                            if otherActiveCheckpoint != nil {
                                isReplaceSessionDialogPresented = true
                            } else {
                                Task { await startOrResumeWorkout() }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if isStartingWorkout {
                                    ProgressView().tint(.black)
                                } else {
                                    Image(systemName: isActiveCheckpoint ? "flame.fill" : "play.fill")
                                }
                                Text(
                                    isStartingWorkout
                                        ? "Avvio..."
                                        : (isActiveCheckpoint ? "Riprendi Workout" : "Inizia Allenamento")
                                )
                                .font(.headline.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                        }
                        .applePrimaryButtonStyle()
                        .disabled(isSaving || isStartingWorkout || draftScheda.exercises.isEmpty)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .confirmationDialog(
                "Modifiche non salvate",
                isPresented: $isUnsavedExitDialogPresented,
                titleVisibility: .visible
            ) {
                Button("Salva e chiudi") {
                    Task {
                        if await saveChanges() {
                            dismiss()
                        }
                    }
                }
                Button("Scarta modifiche", role: .destructive) {
                    dismiss()
                }
                Button("Continua", role: .cancel) {}
            }
            .confirmationDialog(
                "Hai già un allenamento in sospeso",
                isPresented: $isReplaceSessionDialogPresented,
                titleVisibility: .visible
            ) {
                Button("Sostituisci e avvia", role: .destructive) {
                    WorkoutCheckpointStore.clear(userId: userId)
                    homeStore.activeCheckpoint = nil
                    Task { await startOrResumeWorkout() }
                }
                Button("Annulla", role: .cancel) {}
            } message: {
                if let other = otherActiveCheckpoint {
                    Text("\"\(other.workoutName)\" è attualmente in sospeso. Avviando questa scheda la sessione precedente verrà scartata.")
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { quickWeightIndex != nil },
                    set: { if !$0 { quickWeightIndex = nil } }
                )
            ) {
                if let idx = quickWeightIndex, draftScheda.exercises.indices.contains(idx) {
                    QuickWeightEditSheet(
                        exerciseName: draftScheda.exercises[idx].name,
                        initialWeightKg: draftScheda.exercises[idx].weightKg
                    ) { updatedWeight in
                        draftScheda.exercises[idx].weightKg = updatedWeight
                        markDirty()
                    }
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { editingIndex != nil },
                    set: { if !$0 { editingIndex = nil } }
                )
            ) {
                if let idx = editingIndex, draftScheda.exercises.indices.contains(idx) {
                    ExerciseEditorSheet(
                        exercise: draftScheda.exercises[idx],
                        isNew: false,
                        suggestionsProvider: { query in
                            schedeStore.exerciseHistorySuggestions(matching: query)
                        }
                    ) { updated in
                        draftScheda.exercises[idx] = updated
                        markDirty()
                    }
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { insertExerciseAtIndex != nil },
                    set: { if !$0 { insertExerciseAtIndex = nil } }
                )
            ) {
                let targetIdx = insertExerciseAtIndex ?? draftScheda.exercises.count
                ExerciseEditorSheet(
                    exercise: makeNewExercise(orderIndex: targetIdx),
                    isNew: true,
                    suggestionsProvider: { query in
                        schedeStore.exerciseHistorySuggestions(matching: query)
                    }
                ) { newExercise in
                    let clamped = min(max(0, targetIdx), draftScheda.exercises.count)
                    draftScheda.exercises.insert(newExercise, at: clamped)
                    reindexExercises()
                    markDirty()
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { transitionRestEditingIndex != nil },
                    set: { if !$0 { transitionRestEditingIndex = nil } }
                )
            ) {
                if let idx = transitionRestEditingIndex,
                    draftScheda.exercises.indices.contains(idx),
                    draftScheda.exercises.indices.contains(idx + 1)
                {
                    TransitionRestSheet(
                        fromExerciseName: draftScheda.exercises[idx].name,
                        toExerciseName: draftScheda.exercises[idx + 1].name,
                        initialSeconds: draftScheda.exercises[idx].transitionRestSeconds
                    ) { seconds in
                        draftScheda.exercises[idx].transitionRestSeconds = seconds
                        markDirty()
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
                    saveSuccessMessage = "Modifiche salvate."
                }
            }
            .fullScreenCover(item: $activeLaunchPayload) { payload in
                Group {
                    switch payload {
                    case .scheda(let scheda):
                        ActiveWorkoutView(userId: userId, scheda: scheda) {
                            handleWorkoutDismissed()
                        }
                    case .checkpoint(let checkpoint):
                        ActiveWorkoutView(userId: userId, checkpoint: checkpoint) {
                            handleWorkoutDismissed()
                        }
                    }
                }
                .environment(schedeStore)
            }
        }
    }

    // MARK: - Barra Riepilogo

    private func summaryBar(lastDateLabel: String?) -> some View {
        HStack(spacing: 10) {
            summaryChip(icon: "list.bullet", value: "\(draftScheda.exercises.count) es.")
            summaryChip(icon: "square.stack.3d.up.fill", value: "\(draftScheda.totalSetsCount) serie")
            if !draftScheda.estimatedDurationLabel.isEmpty {
                summaryChip(icon: "clock.fill", value: draftScheda.estimatedDurationLabel, highlighted: true)
            }
            Spacer(minLength: 0)
            if let lastDateLabel {
                Text("Ultima: \(lastDateLabel)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AppTheme.subtleText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .fitnessCard(cornerRadius: 18)
    }

    private func summaryChip(icon: String, value: String, highlighted: Bool = false) -> some View {
        Label(value, systemImage: icon)
            .font(.caption.monospacedDigit().weight(.bold))
            .foregroundStyle(highlighted ? AppTheme.accentLight : .white)
            .lineLimit(1)
    }

    private func latestGeneralNoteCard(text: String, dateLabel: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Nota Generale Ultimo Workout", systemImage: "doc.text.fill")
                    .font(.caption.weight(.black))
                    .foregroundStyle(AppTheme.accent)
                Spacer()
                if let dateLabel {
                    Text(dateLabel)
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitnessCard(
            cornerRadius: 18,
            backgroundColor: AppTheme.accent.opacity(0.09),
            borderColor: AppTheme.accent.opacity(0.32)
        )
    }

    private func exerciseCard(index: Int, exercise: Exercise, lastSessionNote: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    Haptics.light()
                    editingIndex = index
                } label: {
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
                                .multilineTextAlignment(.leading)
                            Text(exercise.summaryLine)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(AppTheme.accentLight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                HStack(spacing: 6) {
                    if exercise.type != .reps {
                        Text(exercise.type.badgeName)
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(AppTheme.secondarySurface, in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    Menu {
                        Button {
                            editingIndex = index
                        } label: {
                            Label("Modifica esercizio", systemImage: "pencil")
                        }

                        if !exercise.type.isComplex {
                            Button {
                                quickWeightIndex = index
                            } label: {
                                Label("Modifica carico (kg)", systemImage: "scalemass")
                            }
                        }

                        if index < draftScheda.exercises.count - 1 {
                            Button {
                                transitionRestEditingIndex = index
                            } label: {
                                Label(
                                    exercise.transitionRestSeconds > 0
                                        ? "Modifica pausa (\(formatDuration(exercise.transitionRestSeconds)))"
                                        : "Imposta pausa dopo",
                                    systemImage: "clock"
                                )
                            }
                        }

                        Button {
                            insertExerciseAtIndex = index + 1
                        } label: {
                            Label("Aggiungi esercizio sotto", systemImage: "plus.circle")
                        }

                        Button {
                            moveExercise(at: index, offset: -1)
                        } label: {
                            Label("Sposta su", systemImage: "arrow.up")
                        }
                        .disabled(index == 0)

                        Button {
                            moveExercise(at: index, offset: 1)
                        } label: {
                            Label("Sposta giù", systemImage: "arrow.down")
                        }
                        .disabled(index >= draftScheda.exercises.count - 1)

                        Button {
                            duplicateExercise(at: index)
                        } label: {
                            Label("Duplica esercizio", systemImage: "plus.square.on.square")
                        }

                        Divider()

                        Button(role: .destructive) {
                            deleteExercise(at: index)
                        } label: {
                            Label("Elimina esercizio", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .accessibilityLabel("Azioni per \(exercise.name)")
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
                            Text(step.targetLabel)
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

            // Peso cliccabile (quick-edit) e note per esercizi singoli
            if !exercise.type.isComplex {
                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        quickWeightIndex = index
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "scalemass.fill")
                            Text(formatWeight(exercise.weightKg))
                            Image(systemName: "pencil")
                                .font(.system(size: 9, weight: .bold))
                                .opacity(0.75)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.accent.opacity(0.12), in: Capsule())
                    }
                    .pressScaleButtonStyle()
                    .accessibilityLabel("Modifica carico per \(exercise.name): \(formatWeight(exercise.weightKg))")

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

            // Nota ultima sessione dell'esercizio
            if let lastSessionNote {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ultima volta")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AppTheme.accentLight)
                            .textCase(.uppercase)
                        Text(lastSessionNote)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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

    private func markDirty() {
        hasUnsavedChanges = true
        saveSuccessMessage = nil
    }

    private func reindexExercises() {
        for i in draftScheda.exercises.indices {
            draftScheda.exercises[i].orderIndex = i
        }
        if !draftScheda.exercises.isEmpty {
            draftScheda.exercises[draftScheda.exercises.count - 1].transitionRestSeconds = 0
        }
    }

    private func makeNewExercise(orderIndex: Int) -> Exercise {
        Exercise(
            id: UUID().uuidString,
            type: .reps,
            name: "",
            sets: 3,
            reps: 10,
            durationSeconds: 30,
            restSeconds: 60,
            transitionRestSeconds: 0,
            weightKg: nil,
            orderIndex: orderIndex
        )
    }

    private func moveExercise(at index: Int, offset: Int) {
        let target = index + offset
        guard draftScheda.exercises.indices.contains(index),
            draftScheda.exercises.indices.contains(target)
        else { return }
        withAnimation(.snappy(duration: 0.25)) {
            draftScheda.exercises.swapAt(index, target)
            reindexExercises()
        }
        Haptics.light()
        markDirty()
    }

    private func duplicateExercise(at index: Int) {
        guard draftScheda.exercises.indices.contains(index) else { return }
        var clone = draftScheda.exercises[index]
        clone.id = UUID().uuidString
        clone.subExercises = clone.subExercises?.map { sub in
            var s = sub
            s.id = UUID().uuidString
            return s
        }
        clone.pyramidSteps = clone.pyramidSteps?.map { step in
            var st = step
            st.id = UUID().uuidString
            return st
        }
        withAnimation(.snappy(duration: 0.25)) {
            draftScheda.exercises.insert(clone, at: index + 1)
            reindexExercises()
        }
        Haptics.light()
        markDirty()
    }

    private func deleteExercise(at index: Int) {
        guard draftScheda.exercises.indices.contains(index) else { return }
        withAnimation(.snappy(duration: 0.25)) {
            draftScheda.exercises.remove(at: index)
            reindexExercises()
        }
        Haptics.warning()
        markDirty()
    }

    private func handleWorkoutDismissed() {
        activeLaunchPayload = nil
        Task {
            await historyStore.loadAndSync(userId: userId)
            homeStore.updateDashboard(
                userId: userId,
                history: historyStore.runs,
                schede: schedeStore.schede,
                folderState: schedeStore.folderState
            )
        }
        dismiss()
    }

    @discardableResult
    private func saveChanges() async -> Bool {
        guard !isSaving else { return false }
        errorMessage = nil
        saveSuccessMessage = nil
        reindexExercises()
        isSaving = true
        defer { isSaving = false }
        do {
            let folder = FolderRepository.folderForScheda(schedaId: draftScheda.idScheda, state: schedeStore.folderState)
            let saved = try await schedeStore.saveEditedScheda(
                draftScheda,
                folderId: folder,
                userId: userId,
                syncManager: syncManager
            )
            draftScheda = saved.scheda
            hasUnsavedChanges = false
            saveSuccessMessage = saved.syncedOnline ? "Modifiche salvate." : "Salvate sul dispositivo (sync in attesa)."
            homeStore.updateRecommendations(
                schede: schedeStore.schede,
                folderState: schedeStore.folderState
            )
            return true
        } catch {
            Haptics.error()
            errorMessage = "Errore durante il salvataggio: \(error.localizedDescription)"
            return false
        }
    }

    private func startOrResumeWorkout() async {
        guard !isStartingWorkout else { return }
        Haptics.medium()
        isStartingWorkout = true
        defer { isStartingWorkout = false }

        if hasUnsavedChanges {
            let isPersistedScheda = draftScheda.idScheda > 0
                && schedeStore.schede.contains { $0.idScheda == draftScheda.idScheda }
            if isPersistedScheda {
                let ok = await saveChanges()
                guard ok else { return }
            }
            activeLaunchPayload = .scheda(draftScheda)
            return
        }

        if isActiveCheckpoint,
            let checkpoint = WorkoutCheckpointStore.loadCheckpoint(userId: userId),
            checkpoint.scheda.idScheda == draftScheda.idScheda
        {
            activeLaunchPayload = .checkpoint(checkpoint)
        } else {
            activeLaunchPayload = .scheda(draftScheda)
        }
    }
}

private enum PreviewLaunchPayload: Identifiable {
    case scheda(Scheda)
    case checkpoint(ActiveWorkoutCheckpoint)

    var id: String {
        switch self {
        case .scheda(let s): return "scheda-\(s.idScheda)"
        case .checkpoint(let c): return "checkpoint-\(c.scheda.idScheda)"
        }
    }
}
