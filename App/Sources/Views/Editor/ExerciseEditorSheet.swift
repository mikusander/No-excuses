import SwiftUI

struct ExerciseEditorSheet: View {
    private enum Structure: String, CaseIterable {
        case single, emom, pyramid, superset, circuit

        init(_ type: ExerciseType) {
            switch type {
            case .reps, .isometry, .cardio: self = .single
            case .emom: self = .emom
            case .pyramid: self = .pyramid
            case .superset: self = .superset
            case .circuit: self = .circuit
            }
        }

        var label: String {
            switch self {
            case .single: return "Normale"
            case .emom: return "EMOM"
            case .pyramid: return "Piramidale"
            case .superset: return "Superset"
            case .circuit: return "Circuito"
            }
        }

        func exerciseType(singleMode: SubExerciseType) -> ExerciseType {
            switch self {
            case .single: return singleMode.singleExerciseType
            case .emom: return .emom
            case .pyramid: return .pyramid
            case .superset: return .superset
            case .circuit: return .circuit
            }
        }
    }

    let liveTemplate: Binding<Bool>?
    let minimumSets: Int
    let minimumRounds: Int
    let isNew: Bool
    let suggestionsProvider: (String) -> [Exercise]
    let onSave: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var draft: Exercise
    @State private var weightText: String
    @State private var subWeightTexts: [String: String]
    @State private var pyramidWeightTexts: [String: String]
    @State private var suggestions: [Exercise] = []
    @State private var validationError: String?

    init(
        exercise: Exercise,
        isNew: Bool,
        liveTemplate: Binding<Bool>? = nil,
        minimumSets: Int = 1,
        minimumRounds: Int = 1,
        suggestionsProvider: @escaping (String) -> [Exercise],
        onSave: @escaping (Exercise) -> Void
    ) {
        self.liveTemplate = liveTemplate
        self.minimumSets = minimumSets
        self.minimumRounds = minimumRounds
        self.isNew = isNew
        self.suggestionsProvider = suggestionsProvider
        self.onSave = onSave
        self._draft = State(initialValue: exercise)
        self._weightText = State(initialValue: QuickWeightEditSheet.formatWeightInput(exercise.weightKg))

        var subMap: [String: String] = [:]
        for sub in exercise.subExercises ?? [] {
            subMap[sub.id] = QuickWeightEditSheet.formatWeightInput(sub.weightKg)
        }
        self._subWeightTexts = State(initialValue: subMap)

        var pyrMap: [String: String] = [:]
        for step in exercise.pyramidSteps ?? [] {
            pyrMap[step.id] = QuickWeightEditSheet.formatWeightInput(step.weightKg)
        }
        self._pyramidWeightTexts = State(initialValue: pyrMap)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let liveTemplate {
                    Section {
                        Toggle("Aggiorna anche la scheda salvata", isOn: liveTemplate)
                        DurationInputRow(title: "Pausa dopo l’esercizio", seconds: $draft.transitionRestSeconds)
                    } footer: {
                        Text("Durante il workout la struttura e le modalità restano fisse per conservare i risultati.")
                    }
                    .listRowBackground(AppTheme.card)
                } else {
                    Section("Struttura dell’esercizio") {
                        Picker(
                            "Struttura",
                            selection: Binding(
                                get: { Structure(draft.type) },
                                set: { convertExercise(to: $0.exerciseType(singleMode: currentMode)) }
                            )
                        ) {
                            ForEach(Structure.allCases, id: \.self) { structure in
                                Text(structure.label).tag(structure)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .listRowBackground(AppTheme.card)
                }

                // Sezioni specifiche per tipologia
                switch draft.type {
                case .emom:
                    emomSections
                case .superset, .circuit:
                    groupSections
                case .pyramid:
                    pyramidSections
                case .reps, .isometry, .cardio:
                    singleExerciseSections
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) {
                if let validationError {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundStyle(AppTheme.Semantic.danger)
                        Text(validationError)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.Semantic.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            self.validationError = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.Semantic.danger)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Chiudi avviso")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(AppTheme.Semantic.danger.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(AppTheme.Semantic.danger.opacity(0.5), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .background(AppTheme.background.opacity(0.95))
                }
            }
            .navigationTitle(isNew ? "Nuovo Esercizio" : "Modifica Esercizio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        commitAndDismiss()
                    }
                    .bold()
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
        }
    }

    // MARK: - Esercizio Singolo (Reps / Isometria / Cardio)

    @ViewBuilder
    private var singleExerciseSections: some View {
        Section("Dettagli") {
            modeSelector(
                selection: Binding(
                    get: { currentMode },
                    set: { convertExercise(to: $0.singleExerciseType) }
                )
            )
            TextField("Nome esercizio (es. Panca Piana)", text: $draft.name)
                .onChange(of: draft.name) { _, newValue in
                    suggestions = suggestionsProvider(newValue).filter { $0.type == draft.type }
                    validationError = nil
                }

            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Dalle tue schede")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                    ForEach(suggestions) { item in
                        Button {
                            draft.name = item.name
                            draft.sets = item.sets
                            draft.reps = item.reps
                            draft.durationSeconds = item.durationSeconds
                            draft.restSeconds = item.restSeconds
                            draft.weightKg = item.weightKg
                            weightText = QuickWeightEditSheet.formatWeightInput(item.weightKg)
                            suggestions = []
                            Haptics.light()
                        } label: {
                            HStack {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(item.summaryLine)
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.accentLight)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            TextField(
                "Note tecniche (opzionale)",
                text: Binding(
                    get: { draft.instructionNote ?? "" },
                    set: { draft.instructionNote = $0.isEmpty ? nil : $0 }
                ),
                axis: .vertical
            )
            .lineLimit(2...4)
        }
        .listRowBackground(AppTheme.card)

        Section("Parametri") {
            NumericInputRow(title: "Set", value: $draft.sets, range: WorkoutLimits.liveRange(minimum: minimumSets, maximum: 50))

            targetFields(mode: currentMode, reps: $draft.reps, duration: $draft.durationSeconds)

            HStack {
                Text("Carico (kg)")
                Spacer()
                TextField("Corpo libero", text: $weightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }

            DurationInputRow(title: "Recupero tra Set", seconds: $draft.restSeconds, minSeconds: 0)
        }
        .listRowBackground(AppTheme.card)

        if draft.type == .reps {
            Section("Conteggio Automatico") {
                Picker("Profilo", selection: $draft.autoCountType) {
                    Text("Disattivato").tag(nil as String?)
                    Text("Push-up").tag(Optional("pushups"))
                    Text("Trazioni").tag(Optional("pullups"))
                    Text("Squat").tag(Optional("squats"))
                }
                .pickerStyle(.menu)
            }
            .listRowBackground(AppTheme.card)
        }
    }

    // MARK: - EMOM

    @ViewBuilder
    private var emomSections: some View {
        Section {
            TextField("Nome blocco (opzionale)", text: $draft.name)
            NumericInputRow(title: "Set", value: $draft.sets, range: WorkoutLimits.liveRange(minimum: minimumSets, maximum: 50))
            NumericInputRow(
                title: "Round per Set",
                value: Binding(
                    get: { draft.effectiveEmomRounds },
                    set: { draft.emomRounds = max(1, $0) }
                ),
                range: WorkoutLimits.liveRange(minimum: minimumRounds, maximum: 120)
            )
            DurationInputRow(
                title: "Tempo Singolo Round",
                seconds: Binding(
                    get: { draft.effectiveEmomRoundDuration },
                    set: {
                        let safe = max(1, $0)
                        draft.emomRoundDuration = safe
                        draft.durationSeconds = safe
                    }
                ),
                minSeconds: 1
            )
            DurationInputRow(title: "Recupero tra Set", seconds: $draft.restSeconds, minSeconds: 0)
        } header: {
            HStack {
                Text("EMOM")
                Spacer()
                Text(emomTotalSummary)
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accentLight)
            }
        }
        .listRowBackground(AppTheme.card)

        subExercisesSection(title: "Esercizi nel round", minCount: 1)
    }

    // MARK: - Superset / Circuito

    @ViewBuilder
    private var groupSections: some View {
        let isCircuit = draft.type == .circuit
        Section(isCircuit ? "Circuito" : "Superset") {
            TextField("Nome blocco (opzionale)", text: $draft.name)
            NumericInputRow(
                title: isCircuit ? "Giri" : "Round", value: $draft.sets, range: WorkoutLimits.liveRange(minimum: minimumSets, maximum: 50))
            DurationInputRow(title: isCircuit ? "Rest fine giro" : "Recupero round", seconds: $draft.restSeconds, minSeconds: 0)
            TextField(
                "Note blocco (opzionale)",
                text: Binding(
                    get: { draft.instructionNote ?? "" },
                    set: { draft.instructionNote = $0.isEmpty ? nil : $0 }
                ),
                axis: .vertical
            )
            .lineLimit(2...4)
        }
        .listRowBackground(AppTheme.card)

        subExercisesSection(title: isCircuit ? "Stazioni del circuito" : "Esercizi del superset", minCount: 2)
    }

    private func subExercisesSection(title: String, minCount: Int) -> some View {
        Section(title) {
            let subs = draft.subExercises ?? []
            ForEach(Array(subs.enumerated()), id: \.element.id) { idx, sub in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        TextField("Nome esercizio \(idx + 1)", text: subNameBinding(idx))
                            .font(.subheadline.weight(.semibold))
                        if liveTemplate == nil && subs.count > minCount {
                            Button(role: .destructive) {
                                subWeightTexts.removeValue(forKey: sub.id)
                                draft.subExercises?.remove(at: idx)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(AppTheme.Semantic.danger)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    modeSelector(selection: subTypeBinding(idx))

                    if let currentSub = draft.subExercises?[safeIndex: idx] {
                        targetFields(
                            mode: currentSub.type, reps: subRepsBinding(idx), duration: subDurationBinding(idx)
                        )
                    }

                    HStack {
                        Text("Carico (kg)")
                        Spacer()
                        TextField("Corpo libero", text: subWeightBinding(idx))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                    }

                    TextField("Note esecuzione (opzionale)", text: subNoteBinding(idx))
                        .font(.caption)
                }
                .padding(.vertical, 6)
            }

            Button {
                var list = draft.subExercises ?? []
                let created = SubExercise(name: "", type: .reps, reps: 10, durationSeconds: 0, weightKg: nil)
                subWeightTexts[created.id] = ""
                list.append(created)
                draft.subExercises = list
                Haptics.light()
            } label: {
                Label("Aggiungi esercizio", systemImage: "plus.circle.fill")
                    .foregroundStyle(AppTheme.accent)
            }
        }
        .listRowBackground(AppTheme.card)
    }

    // MARK: - Piramide

    @ViewBuilder
    private var pyramidSections: some View {
        Section("Piramidale") {
            TextField("Nome esercizio (es. Squat)", text: $draft.name)
            TextField(
                "Note tecniche (opzionale)",
                text: Binding(
                    get: { draft.instructionNote ?? "" },
                    set: { draft.instructionNote = $0.isEmpty ? nil : $0 }
                ),
                axis: .vertical
            )
            .lineLimit(2...4)
        }
        .listRowBackground(AppTheme.card)

        Section("Step Piramidali") {
            let steps = draft.pyramidSteps ?? []
            ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Step \(idx + 1)")
                            .font(.caption.weight(.black))
                            .foregroundStyle(AppTheme.accent)
                        Spacer()
                        if liveTemplate == nil && steps.count > 1 {
                            Button(role: .destructive) {
                                pyramidWeightTexts.removeValue(forKey: step.id)
                                draft.pyramidSteps?.remove(at: idx)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(AppTheme.Semantic.danger)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    modeSelector(selection: pyramidTypeBinding(idx))

                    if let currentStep = draft.pyramidSteps?[safeIndex: idx] {
                        targetFields(
                            mode: currentStep.type,
                            reps: pyramidStepBinding(idx, \.reps, fallback: 10),
                            duration: pyramidStepBinding(idx, \.durationSeconds, fallback: 30)
                        )
                    }

                    HStack {
                        Text("Carico (kg)")
                        Spacer()
                        TextField("Corpo libero", text: pyramidWeightBinding(idx))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                    }

                    DurationInputRow(title: "Recupero", seconds: pyramidRestBinding(idx), minSeconds: 0)
                }
                .padding(.vertical, 6)
            }

            Button {
                var list = draft.pyramidSteps ?? []
                let last = list.last
                let nextReps = last.map { $0.reps > 0 ? min($0.reps, 295) + 5 : 10 } ?? 10
                let created = PyramidStep(
                    type: last?.type ?? .reps,
                    reps: nextReps,
                    durationSeconds: last?.durationSeconds ?? 30,
                    restSeconds: last?.restSeconds ?? 60,
                    weightKg: last?.weightKg
                )
                pyramidWeightTexts[created.id] = QuickWeightEditSheet.formatWeightInput(created.weightKg)
                list.append(created)
                draft.pyramidSteps = list
                Haptics.light()
            } label: {
                Label("Aggiungi step", systemImage: "plus.circle.fill")
                    .foregroundStyle(AppTheme.accent)
            }
        }
        .listRowBackground(AppTheme.card)
    }

    private var currentMode: SubExerciseType {
        switch draft.type {
        case .reps: return .reps
        case .isometry: return .isometry
        case .cardio: return .cardio
        case .pyramid: return draft.pyramidSteps?.first?.type ?? .reps
        case .superset, .circuit, .emom: return draft.subExercises?.first?.type ?? .reps
        }
    }

    /// Scelta diretta a 3 pillole con icona (Ripetizioni / Isometria / Cardio).
    private func modeSelector(selection: Binding<SubExerciseType>) -> some View {
        let disabled = liveTemplate != nil
        return HStack(spacing: 6) {
            ForEach(SubExerciseType.allCases, id: \.self) { mode in
                let isSelected = selection.wrappedValue == mode
                Button {
                    guard !disabled else { return }
                    Haptics.selection()
                    selection.wrappedValue = mode
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: icon(for: mode))
                            .font(.caption2.weight(.bold))
                        Text(shortLabel(for: mode))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .foregroundStyle(isSelected ? .black : .white.opacity(disabled ? 0.45 : 0.88))
                    .background(
                        isSelected ? AppTheme.accent : AppTheme.secondarySurface,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 2)
    }

    private func icon(for mode: SubExerciseType) -> String {
        switch mode {
        case .reps: return "dumbbell.fill"
        case .isometry: return "timer"
        case .cardio: return "heart.fill"
        }
    }

    private func shortLabel(for mode: SubExerciseType) -> String {
        switch mode {
        case .reps: return "Reps"
        case .isometry: return "Isometria"
        case .cardio: return "Cardio"
        }
    }

    @ViewBuilder
    private func targetFields(mode: SubExerciseType, reps: Binding<Int>, duration: Binding<Int>) -> some View {
        let target = mode.isDurationBased ? duration : reps
        Toggle(
            "A sfinimento (MAX)",
            isOn: Binding(
                get: { isMaxTarget(target.wrappedValue) },
                set: { target.wrappedValue = $0 ? 0 : (mode.isDurationBased ? 30 : 10) }
            ))
        if !isMaxTarget(target.wrappedValue) {
            if mode.isDurationBased {
                DurationInputRow(title: "Durata", seconds: duration, minSeconds: 1)
            } else {
                NumericInputRow(title: "Ripetizioni", value: reps, range: 1...300)
            }
        }
    }

    // MARK: - Helpers Conversione & Validazione

    private var emomTotalSummary: String {
        let totalSeconds = max(1, draft.sets) * draft.effectiveEmomRounds * draft.effectiveEmomRoundDuration
        let dur = formatDurationCompact(totalSeconds)
        return draft.sets > 1 ? "\(draft.sets) set · \(dur)" : dur
    }

    private func convertExercise(to newType: ExerciseType) {
        guard draft.type != newType else { return }
        Haptics.light()
        validationError = nil
        suggestions = []

        let sourceType = draft.type
        let firstStep = draft.pyramidSteps?.first
        let firstSub = draft.subExercises?.first
        let target =
            firstSub
            ?? SubExercise(
                name: draft.name,
                type: currentMode,
                reps: firstStep?.reps ?? draft.reps,
                durationSeconds: firstStep?.durationSeconds ?? draft.durationSeconds,
                weightKg: firstStep?.weightKg ?? QuickWeightEditSheet.parseWeight(weightText),
                instructionNote: firstStep?.instructionNote ?? draft.instructionNote
            )

        draft.type = newType
        if newType != .reps { draft.autoCountType = nil }
        if newType != .emom {
            draft.emomRounds = nil
            draft.emomRoundDuration = nil
        }
        if newType != .superset && newType != .circuit {
            draft.groupCategory = nil
            draft.trackingMode = nil
        }

        switch newType {
        case .emom, .superset, .circuit:
            var subs = draft.subExercises ?? [target]
            let minCount = newType == .emom ? 1 : 2
            while subs.count < minCount { subs.append(SubExercise(name: "")) }
            draft.subExercises = subs
            draft.pyramidSteps = nil
            subWeightTexts = Dictionary(
                uniqueKeysWithValues: subs.map { ($0.id, QuickWeightEditSheet.formatWeightInput($0.weightKg)) }
            )
            pyramidWeightTexts = [:]
            if newType == .emom {
                draft.sets = 1
                draft.emomRounds = 10
                draft.emomRoundDuration = 60
                draft.durationSeconds = 60
            } else {
                draft.groupCategory = newType == .circuit ? .circuit : .superset
                draft.trackingMode = newType == .circuit ? .stopwatch : .repsLoad
                if newType == .circuit && draft.restSeconds == 0 { draft.restSeconds = 60 }
            }
        case .pyramid:
            draft.sets = 1
            let steps = [
                PyramidStep(
                    type: target.type, reps: target.reps, durationSeconds: target.durationSeconds,
                    restSeconds: draft.restSeconds, weightKg: target.weightKg),
                PyramidStep(
                    type: target.type, reps: min(target.reps, 295) + 5,
                    durationSeconds: target.durationSeconds, restSeconds: draft.restSeconds, weightKg: target.weightKg),
            ]
            draft.pyramidSteps = steps
            pyramidWeightTexts = Dictionary(
                uniqueKeysWithValues: steps.map { ($0.id, QuickWeightEditSheet.formatWeightInput($0.weightKg)) }
            )
            subWeightTexts = [:]
            draft.restSeconds = 0
            draft.subExercises = nil
        case .reps, .isometry, .cardio:
            if sourceType.isComplex {
                if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { draft.name = target.name }
                draft.reps = target.reps
                draft.durationSeconds = target.durationSeconds
                weightText = QuickWeightEditSheet.formatWeightInput(target.weightKg)
            } else if sourceType == .reps && draft.durationSeconds == 0 {
                draft.durationSeconds = 30
            } else if newType == .reps && draft.reps == 0 {
                draft.reps = 10
            }
            draft.subExercises = nil
            draft.pyramidSteps = nil
            subWeightTexts = [:]
            pyramidWeightTexts = [:]
        }
    }

    private func commitAndDismiss() {
        switch draft.type {
        case .reps, .isometry, .cardio:
            if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                validationError = "Inserisci il nome dell'esercizio."
                Haptics.error()
                return
            }
            draft.weightKg = QuickWeightEditSheet.parseWeight(weightText)
        case .emom:
            if (draft.subExercises ?? []).isEmpty {
                validationError = "Aggiungi almeno 1 esercizio nell'EMOM."
                Haptics.error()
                return
            }
            if (draft.subExercises ?? []).contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                validationError = "Inserisci il nome di tutti gli esercizi nel round EMOM."
                Haptics.error()
                return
            }
        case .superset, .circuit:
            if (draft.subExercises ?? []).count < 2 {
                validationError = "Aggiungi almeno 2 esercizi."
                Haptics.error()
                return
            }
            if (draft.subExercises ?? []).contains(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                validationError = "Inserisci il nome di tutte le stazioni."
                Haptics.error()
                return
            }
        case .pyramid:
            if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                validationError = "Inserisci il nome dell'esercizio piramidale."
                Haptics.error()
                return
            }
            if (draft.pyramidSteps ?? []).isEmpty {
                validationError = "Aggiungi almeno 1 step piramidale."
                Haptics.error()
                return
            }
        }

        onSave(draft)
        dismiss()
    }

    // MARK: - Bindings Sicuri

    private func subNameBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.name ?? "" },
            set: { if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].name = $0 } }
        )
    }

    private func subTypeBinding(_ idx: Int) -> Binding<SubExerciseType> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.type ?? .reps },
            set: { newType in
                guard let previous = draft.subExercises?[safeIndex: idx]?.type, previous != newType else { return }
                draft.subExercises?[idx].type = newType
                if newType.isDurationBased, !previous.isDurationBased, draft.subExercises?[idx].durationSeconds == 0 {
                    draft.subExercises?[idx].durationSeconds = 30
                }
            }
        )
    }

    private func subRepsBinding(_ idx: Int) -> Binding<Int> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.reps ?? 10 },
            set: { if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].reps = max(0, $0) } }
        )
    }

    private func subDurationBinding(_ idx: Int) -> Binding<Int> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.durationSeconds ?? 30 },
            set: { if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].durationSeconds = max(0, $0) } }
        )
    }

    private func subWeightBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: {
                guard let sub = draft.subExercises?[safeIndex: idx] else { return "" }
                return subWeightTexts[sub.id] ?? QuickWeightEditSheet.formatWeightInput(sub.weightKg)
            },
            set: { newValue in
                guard let sub = draft.subExercises?[safeIndex: idx] else { return }
                subWeightTexts[sub.id] = newValue
                draft.subExercises?[idx].weightKg = QuickWeightEditSheet.parseWeight(newValue)
            }
        )
    }

    private func subNoteBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.instructionNote ?? "" },
            set: {
                if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].instructionNote = $0.isEmpty ? nil : $0 }
            }
        )
    }

    private func pyramidTypeBinding(_ idx: Int) -> Binding<SubExerciseType> {
        Binding(
            get: { draft.pyramidSteps?[safeIndex: idx]?.type ?? .reps },
            set: { mode in
                guard let previous = draft.pyramidSteps?[safeIndex: idx]?.type, previous != mode else { return }
                draft.pyramidSteps?[idx].type = mode
                if mode.isDurationBased, !previous.isDurationBased, draft.pyramidSteps?[idx].durationSeconds == 0 {
                    draft.pyramidSteps?[idx].durationSeconds = 30
                }
            }
        )
    }

    private func pyramidStepBinding<Value>(
        _ idx: Int, _ keyPath: WritableKeyPath<PyramidStep, Value>, fallback: Value
    ) -> Binding<Value> {
        Binding(
            get: { draft.pyramidSteps?[safeIndex: idx]?[keyPath: keyPath] ?? fallback },
            set: { value in
                if draft.pyramidSteps?.indices.contains(idx) == true {
                    draft.pyramidSteps?[idx][keyPath: keyPath] = value
                }
            }
        )
    }

    private func pyramidRestBinding(_ idx: Int) -> Binding<Int> {
        Binding(
            get: { draft.pyramidSteps?[safeIndex: idx]?.restSeconds ?? 60 },
            set: { if draft.pyramidSteps?.indices.contains(idx) == true { draft.pyramidSteps?[idx].restSeconds = max(0, $0) } }
        )
    }

    private func pyramidWeightBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: {
                guard let step = draft.pyramidSteps?[safeIndex: idx] else { return "" }
                return pyramidWeightTexts[step.id] ?? QuickWeightEditSheet.formatWeightInput(step.weightKg)
            },
            set: { newValue in
                guard let step = draft.pyramidSteps?[safeIndex: idx] else { return }
                pyramidWeightTexts[step.id] = newValue
                draft.pyramidSteps?[idx].weightKg = QuickWeightEditSheet.parseWeight(newValue)
            }
        )
    }
}

extension Array {
    fileprivate subscript(safeIndex index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
