import SwiftUI

struct WorkoutEditorView: View {
    let userId: String
    let existingScheda: Scheda?
    let initialFolderIdSnapshot: String?
    let onSaved: ((Scheda, Bool) -> Void)?

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(\.dismiss) private var dismiss

    @State private var workoutName: String
    @State private var selectedFolderId: String?
    @State private var exercises: [Exercise]
    @State private var editMode: EditMode = .inactive
    @State private var editingExerciseIndex: Int?
    @State private var insertExerciseAtIndex: Int?
    @State private var transitionRestEditingIndex: Int?
    @State private var isAddingNewExercise = false
    @State private var isSmartImportPresented = false
    @State private var isCreateFolderSheetPresented = false
    @State private var isExitAlertPresented = false
    @State private var validationError: String?
    @State private var isSaving = false
    @State private var didRestoreDraft = false

    private var isCreateMode: Bool { existingScheda == nil }

    private var hasUnsavedChanges: Bool {
        if isCreateMode {
            return !workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !exercises.isEmpty
        }
        guard let existing = existingScheda else { return false }
        return workoutName != existing.nome || exercises != existing.exercises || selectedFolderId != initialFolderIdSnapshot
    }

    init(
        userId: String,
        existingScheda: Scheda? = nil,
        initialFolderId: String? = nil,
        initialImportedName: String? = nil,
        initialImportedExercises: [Exercise]? = nil,
        onSaved: ((Scheda, Bool) -> Void)? = nil
    ) {
        self.userId = userId
        self.existingScheda = existingScheda
        self.initialFolderIdSnapshot = initialFolderId
        self.onSaved = onSaved

        if let existingScheda {
            self._workoutName = State(initialValue: existingScheda.nome)
            self._selectedFolderId = State(initialValue: initialFolderId)
            self._exercises = State(initialValue: existingScheda.exercises)
        } else if let importedExercises = initialImportedExercises, !importedExercises.isEmpty {
            self._workoutName = State(initialValue: initialImportedName ?? "")
            self._selectedFolderId = State(initialValue: initialFolderId)
            self._exercises = State(initialValue: importedExercises)
        } else if let draft = WorkoutDraftStore.load(userId: userId) {
            self._workoutName = State(initialValue: draft.workoutName)
            self._selectedFolderId = State(initialValue: initialFolderId ?? draft.selectedFolderId)
            self._exercises = State(initialValue: draft.exercises)
            self._didRestoreDraft = State(initialValue: true)
        } else {
            self._workoutName = State(initialValue: initialImportedName ?? "")
            self._selectedFolderId = State(initialValue: initialFolderId)
            self._exercises = State(initialValue: [])
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                List {
                    if didRestoreDraft {
                        Section {
                            HStack {
                                Label("Bozza ripristinata", systemImage: "doc.text.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.accentLight)
                                Spacer()
                                Button("Svuota") {
                                    workoutName = ""
                                    exercises = []
                                    didRestoreDraft = false
                                    WorkoutDraftStore.clear(userId: userId)
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.red)
                            }
                            .listRowBackground(AppTheme.accent.opacity(0.12))
                        }
                    }

                    // Dettagli Scheda
                    Section("Scheda") {
                        TextField("Nome scheda (es. Petto e Tricipiti)", text: $workoutName)
                            .foregroundStyle(.white)
                            .onChange(of: workoutName) { _, _ in
                                validationError = nil
                                persistDraftIfNeeded()
                            }

                        HStack {
                            Picker("Cartella", selection: $selectedFolderId) {
                                Text("Nessuna cartella").tag(String?.none)
                                ForEach(schedeStore.folders) { folder in
                                    Text(folder.name).tag(Optional(folder.id))
                                }
                            }
                            .onChange(of: selectedFolderId) { _, _ in
                                persistDraftIfNeeded()
                            }

                            Button {
                                isCreateFolderSheetPresented = true
                            } label: {
                                Image(systemName: "folder.badge.plus")
                                    .foregroundStyle(AppTheme.accent)
                                    .frame(width: 44, height: 44)
                                    .accessibilityLabel("Nuova cartella")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(AppTheme.card)

                    // Toolbar Azioni Rapide su tutta la scheda
                    if exercises.count >= 2 && editMode == .inactive {
                        Section {
                            WorkoutBulkToolbarView(
                                exercises: exercises,
                                onApplyGlobalRest: { seconds in
                                    applyGlobalRest(seconds)
                                },
                                onApplyGlobalSets: { sets in
                                    applyGlobalSets(sets)
                                }
                            )
                        }
                        .listRowBackground(AppTheme.card)
                    }

                    // Esercizi (riordinabili via Drag & Drop)
                    Section {
                        if exercises.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "dumbbell")
                                    .font(.title2)
                                    .foregroundStyle(AppTheme.subtleText)
                                Text("Nessun esercizio ancora aggiunto")
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .listRowBackground(AppTheme.card)
                        } else {
                            ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                                VStack(alignment: .leading, spacing: 8) {
                                    Button {
                                        if editMode == .inactive {
                                            Haptics.light()
                                            editingExerciseIndex = index
                                        }
                                    } label: {
                                        editorExerciseRow(index: index, exercise: exercise)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if index < exercises.count - 1 && editMode == .inactive && exercise.transitionRestSeconds > 0 {
                                        Button {
                                            Haptics.light()
                                            transitionRestEditingIndex = index
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: "clock.fill")
                                                    .foregroundStyle(AppTheme.accent)
                                                Text("Pausa: \(formatDuration(exercise.transitionRestSeconds))")
                                                    .font(.caption.monospacedDigit().weight(.semibold))
                                                    .foregroundStyle(AppTheme.accentLight)
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                AppTheme.accent.opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .padding(.leading, 34)
                                    }
                                }
                                .listRowBackground(AppTheme.card)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        exercises.remove(at: index)
                                        validationError = nil
                                        persistDraftIfNeeded()
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    Button {
                                        duplicateExercise(at: index)
                                    } label: {
                                        Label("Duplica", systemImage: "plus.square.on.square")
                                    }
                                    .tint(.blue)
                                }
                                .contextMenu {
                                    Button {
                                        editingExerciseIndex = index
                                    } label: {
                                        Label("Modifica", systemImage: "pencil")
                                    }
                                    if index < exercises.count - 1 {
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
                                        duplicateExercise(at: index)
                                    } label: {
                                        Label("Duplica", systemImage: "plus.square.on.square")
                                    }
                                    Divider()
                                    Button(role: .destructive) {
                                        exercises.remove(at: index)
                                        validationError = nil
                                        persistDraftIfNeeded()
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                }
                            }
                            .onMove { from, to in
                                exercises.move(fromOffsets: from, toOffset: to)
                                persistDraftIfNeeded()
                            }
                        }

                        Button {
                            Haptics.light()
                            isAddingNewExercise = true
                        } label: {
                            Label("Aggiungi Esercizio", systemImage: "plus.circle.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 6)
                        }
                        .listRowBackground(AppTheme.accent.opacity(0.10))

                        Button {
                            Haptics.light()
                            isSmartImportPresented = true
                        } label: {
                            Label("Importa da Testo / Foto (OCR)", systemImage: "doc.text.viewfinder")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.accentLight)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 4)
                        }
                        .listRowBackground(AppTheme.card)
                    } header: {
                        HStack {
                            Text("Esercizi (\(exercises.count))")
                            Spacer()
                            if exercises.count > 1 && editMode == .active {
                                Text("Trascina per riordinare")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.accent)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .environment(\.editMode, $editMode)
            }
            .navigationTitle(isCreateMode ? "Nuova Scheda" : "Modifica Scheda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        if hasUnsavedChanges {
                            isExitAlertPresented = true
                        } else {
                            dismiss()
                        }
                    }
                }
                if exercises.count > 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(editMode == .active ? "Fine" : "Riordina") {
                            withAnimation {
                                editMode = editMode == .active ? .inactive : .active
                            }
                        }
                        .foregroundStyle(AppTheme.accent)
                    }
                }
            }
            // Errore di validazione SEMPRE posizionato immediatamente sopra il pulsante Salva
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if let validationError {
                        Label(validationError, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.red.opacity(0.5), lineWidth: 1)
                            )
                    }

                    Button {
                        Task { await saveScheda() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSaving {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                            }
                            Text(isSaving ? "Salvataggio..." : (isCreateMode ? "Salva Scheda" : "Aggiorna Scheda"))
                                .font(.headline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                    }
                    .applePrimaryButtonStyle()
                    .disabled(isSaving)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .sheet(isPresented: $isAddingNewExercise) {
                ExerciseEditorSheet(
                    exercise: makeInheritedDefaultExercise(),
                    isNew: true,
                    suggestionsProvider: { query in
                        schedeStore.exerciseHistorySuggestions(matching: query)
                    }
                ) { newExercise in
                    exercises.append(newExercise)
                    validationError = nil
                    persistDraftIfNeeded()
                }
            }
            .sheet(isPresented: $isSmartImportPresented) {
                SmartImportSheet(userId: userId, hasExistingExercises: !exercises.isEmpty) { suggestedTitle, imported, replace in
                    if workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        let title = suggestedTitle, !title.isEmpty
                    {
                        workoutName = title
                    }
                    if replace {
                        exercises = imported
                    } else {
                        exercises.append(contentsOf: imported)
                    }
                    for idx in exercises.indices {
                        exercises[idx].orderIndex = idx
                    }
                    validationError = nil
                    persistDraftIfNeeded()
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { editingExerciseIndex != nil },
                    set: { if !$0 { editingExerciseIndex = nil } }
                )
            ) {
                if let idx = editingExerciseIndex, exercises.indices.contains(idx) {
                    ExerciseEditorSheet(
                        exercise: exercises[idx],
                        isNew: false,
                        suggestionsProvider: { query in
                            schedeStore.exerciseHistorySuggestions(matching: query)
                        }
                    ) { updated in
                        exercises[idx] = updated
                        validationError = nil
                        persistDraftIfNeeded()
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
                    exercises.indices.contains(idx),
                    exercises.indices.contains(idx + 1)
                {
                    TransitionRestSheet(
                        fromExerciseName: exercises[idx].name,
                        toExerciseName: exercises[idx + 1].name,
                        initialSeconds: exercises[idx].transitionRestSeconds
                    ) { seconds in
                        exercises[idx].transitionRestSeconds = seconds
                        persistDraftIfNeeded()
                    }
                }
            }
            .sheet(
                isPresented: Binding(
                    get: { insertExerciseAtIndex != nil },
                    set: { if !$0 { insertExerciseAtIndex = nil } }
                )
            ) {
                let targetIdx = insertExerciseAtIndex ?? exercises.count
                ExerciseEditorSheet(
                    exercise: makeInheritedDefaultExercise(),
                    isNew: true,
                    suggestionsProvider: { query in
                        schedeStore.exerciseHistorySuggestions(matching: query)
                    }
                ) { newExercise in
                    let clamped = min(max(0, targetIdx), exercises.count)
                    exercises.insert(newExercise, at: clamped)
                    for idx in exercises.indices { exercises[idx].orderIndex = idx }
                    validationError = nil
                    persistDraftIfNeeded()
                }
            }
            .sheet(isPresented: $isCreateFolderSheetPresented) {
                CreateFolderSheet { name, colorHex in
                    Task {
                        let prevIds = Set(schedeStore.folders.map(\.id))
                        await schedeStore.createFolder(name: name, color: colorHex, userId: userId)
                        if let created = schedeStore.folders.first(where: { !prevIds.contains($0.id) }) {
                            selectedFolderId = created.id
                        }
                        persistDraftIfNeeded()
                    }
                }
            }
            .confirmationDialog(
                isCreateMode ? "Hai una scheda non ancora salvata" : "Hai modifiche non salvate",
                isPresented: $isExitAlertPresented,
                titleVisibility: .visible
            ) {
                if isCreateMode {
                    Button("Salva bozza ed esci") {
                        if persistDraftIfNeeded() { dismiss() }
                    }
                    Button("Scarta bozza", role: .destructive) {
                        WorkoutDraftStore.clear(userId: userId)
                        dismiss()
                    }
                } else {
                    Button("Scarta modifiche", role: .destructive) {
                        dismiss()
                    }
                }
                Button("Continua a modificare", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(isSaving || hasUnsavedChanges)
        .disabled(isSaving)
        .onAppear {
            if let existingScheda, selectedFolderId == nil {
                selectedFolderId = FolderRepository.folderForScheda(
                    schedaId: existingScheda.idScheda,
                    state: schedeStore.folderState
                )
            }
        }
    }

    private func editorExerciseRow(index: Int, exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Text("\(index + 1)")
                    .font(.caption.monospacedDigit().weight(.black))
                    .foregroundStyle(AppTheme.accent)
                    .frame(width: 24, height: 24)
                    .background(AppTheme.accent.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Senza nome" : exercise.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(exercise.summaryLine)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppTheme.accentLight)
                    if let subs = exercise.subExercises, !subs.isEmpty {
                        let preview = subs.map { sub in
                            let cleanName = sub.name.trimmingCharacters(in: .whitespacesAndNewlines)
                            let label = cleanName.isEmpty ? "Esercizio" : cleanName
                            let metric =
                                sub.type.isDurationBased
                                ? (isMaxTarget(sub.durationSeconds) ? "MAX" : formatDuration(sub.durationSeconds))
                                : (isMaxTarget(sub.reps) ? "MAX" : "\(sub.reps)")
                            return "\(label) (\(metric))"
                        }.joined(separator: " · ")
                        Text(preview)
                            .font(.caption2)
                            .foregroundStyle(AppTheme.subtleText)
                            .lineLimit(2)
                    } else if let steps = exercise.pyramidSteps, !steps.isEmpty {
                        let preview = steps.map { step in
                            step.type.isDurationBased
                                ? (isMaxTarget(step.durationSeconds) ? "MAX" : formatDuration(step.durationSeconds))
                                : (isMaxTarget(step.reps) ? "MAX" : "\(step.reps)")
                        }.joined(separator: " → ")
                        Text(preview)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppTheme.subtleText)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if exercise.type != .reps {
                    Text(exercise.type.badgeName)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                }

                if editMode == .inactive {
                    Menu {
                        Button {
                            editingExerciseIndex = index
                        } label: {
                            Label("Modifica", systemImage: "pencil")
                        }
                        if index < exercises.count - 1 {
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
                        .disabled(index >= exercises.count - 1)
                        Button {
                            duplicateExercise(at: index)
                        } label: {
                            Label("Duplica", systemImage: "plus.square.on.square")
                        }
                        Divider()
                        Button(role: .destructive) {
                            exercises.remove(at: index)
                            validationError = nil
                            persistDraftIfNeeded()
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Azioni per \(exercise.name)")
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// Carry-Over Pattern: eredita set/reps/recupero dall'ultimo esercizio standard.
    private func makeInheritedDefaultExercise() -> Exercise {
        if let last = exercises.last, !last.type.isComplex {
            return Exercise(
                id: UUID().uuidString,
                type: .reps,
                name: "",
                sets: max(1, last.sets),
                reps: last.reps > 0 ? last.reps : 10,
                durationSeconds: last.durationSeconds > 0 ? last.durationSeconds : 30,
                restSeconds: last.restSeconds,
                transitionRestSeconds: 0,
                weightKg: nil,
                orderIndex: exercises.count
            )
        }
        return Exercise(
            id: UUID().uuidString,
            type: .reps,
            name: "",
            sets: 3,
            reps: 10,
            durationSeconds: 30,
            restSeconds: 60,
            transitionRestSeconds: 0,
            weightKg: nil,
            orderIndex: exercises.count
        )
    }

    private func duplicateExercise(at index: Int) {
        guard exercises.indices.contains(index) else { return }
        var clone = exercises[index]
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
        exercises.insert(clone, at: index + 1)
        Haptics.light()
        persistDraftIfNeeded()
    }

    private func moveExercise(at index: Int, offset: Int) {
        let target = index + offset
        guard exercises.indices.contains(index), exercises.indices.contains(target) else { return }
        withAnimation(.snappy(duration: 0.25)) {
            exercises.swapAt(index, target)
            for i in exercises.indices { exercises[i].orderIndex = i }
        }
        Haptics.light()
        persistDraftIfNeeded()
    }

    private func applyGlobalRest(_ seconds: Int) {
        let safe = max(0, seconds)
        for i in exercises.indices {
            exercises[i].restSeconds = safe
            if var steps = exercises[i].pyramidSteps {
                for j in steps.indices {
                    steps[j].restSeconds = safe
                }
                exercises[i].pyramidSteps = steps
            }
        }
        persistDraftIfNeeded()
    }

    private func applyGlobalSets(_ sets: Int) {
        let safe = max(1, sets)
        for i in exercises.indices where exercises[i].type != .pyramid {
            exercises[i].sets = safe
        }
        persistDraftIfNeeded()
    }

    @discardableResult
    private func persistDraftIfNeeded() -> Bool {
        guard isCreateMode else { return true }
        let trimmedName = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty && exercises.isEmpty {
            WorkoutDraftStore.clear(userId: userId)
            return true
        }
        let draft = WorkoutDraft(
            workoutName: workoutName,
            selectedFolderId: selectedFolderId,
            exercises: exercises,
            savedAt: Date()
        )
        guard WorkoutDraftStore.save(draft, userId: userId) else {
            validationError = "Bozza non salvata. Controlla lo spazio disponibile e riprova."
            return false
        }
        return true
    }

    private func validate() -> String? {
        if workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Inserisci un nome per la scheda."
        }
        if exercises.isEmpty {
            return "Aggiungi almeno un esercizio alla scheda."
        }
        for (idx, ex) in exercises.enumerated() {
            switch ex.type {
            case .superset, .circuit:
                let label = ex.type == .circuit ? "Circuito" : "Superset"
                guard let subs = ex.subExercises, subs.count >= 2 else {
                    return "Il \(label) #\(idx + 1) deve contenere almeno 2 esercizi."
                }
                if subs.contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    return "Inserisci il nome per tutti gli esercizi nel \(label) #\(idx + 1)."
                }
            case .emom:
                guard let subs = ex.subExercises, !subs.isEmpty else {
                    return "L'EMOM #\(idx + 1) deve contenere almeno 1 esercizio."
                }
                if subs.contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    return "Inserisci il nome per tutti gli esercizi nell'EMOM #\(idx + 1)."
                }
            case .pyramid:
                if ex.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "Inserisci un nome per la Piramide #\(idx + 1)."
                }
                guard let steps = ex.pyramidSteps, !steps.isEmpty else {
                    return "La Piramide #\(idx + 1) deve contenere almeno 1 step."
                }
            case .reps, .isometry, .cardio:
                if ex.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "Inserisci un nome per l'esercizio #\(idx + 1)."
                }
            }
        }
        return nil
    }

    private func saveScheda() async {
        guard !isSaving else { return }
        if let err = validate() {
            validationError = err
            Haptics.error()
            return
        }

        validationError = nil
        isSaving = true
        defer { isSaving = false }

        if !exercises.isEmpty {
            exercises[exercises.count - 1].transitionRestSeconds = 0
        }

        do {
            if var existing = existingScheda {
                existing.nome = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
                existing.exercises = exercises
                let result = try await schedeStore.saveEditedScheda(
                    existing,
                    folderId: selectedFolderId,
                    userId: userId,
                    syncManager: syncManager
                )
                syncManager.refreshCounts(userId: userId)
                homeStore.updateRecommendations(schede: schedeStore.schede, folderState: schedeStore.folderState)
                onSaved?(result.scheda, result.syncedOnline)
                dismiss()
            } else {
                let result = try await schedeStore.createScheda(
                    name: workoutName,
                    exercises: exercises,
                    folderId: selectedFolderId,
                    userId: userId,
                    syncManager: syncManager
                )
                WorkoutDraftStore.clear(userId: userId)
                syncManager.refreshCounts(userId: userId)
                homeStore.updateRecommendations(schede: schedeStore.schede, folderState: schedeStore.folderState)
                onSaved?(result.scheda, result.syncedOnline)
                dismiss()
            }
        } catch {
            validationError = error.localizedDescription
            Haptics.error()
        }
    }
}
