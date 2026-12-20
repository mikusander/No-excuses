import SwiftUI

struct ExerciseEditorSheet: View {
    let isNew: Bool
    let suggestionsProvider: (String) -> [Exercise]
    let onSave: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var draft: Exercise
    @State private var weightText: String
    @State private var suggestions: [Exercise] = []
    @State private var validationError: String?

    init(
        exercise: Exercise,
        isNew: Bool,
        suggestionsProvider: @escaping (String) -> [Exercise],
        onSave: @escaping (Exercise) -> Void
    ) {
        self.isNew = isNew
        self.suggestionsProvider = suggestionsProvider
        self.onSave = onSave
        self._draft = State(initialValue: exercise)
        self._weightText = State(initialValue: Self.formatWeightInput(exercise.weightKg))
    }

    var body: some View {
        NavigationStack {
            Form {
                // Tipo Esercizio
                Section("Tipo di Esercizio") {
                    Picker("Modalità", selection: Binding(
                        get: { draft.type },
                        set: { convertExercise(to: $0) }
                    )) {
                        ForEach(ExerciseType.allCases, id: \.self) { type in
                            Label(type.displayName, systemImage: type.systemImage).tag(type)
                        }
                    }
                    .pickerStyle(.menu)
                }
                .listRowBackground(AppTheme.card)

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

                if let validationError {
                    Section {
                        Label(validationError, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.red)
                            .listRowBackground(Color.red.opacity(0.14))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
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
            TextField("Nome esercizio (es. Panca Piana)", text: $draft.name)
                .onChange(of: draft.name) { _, newValue in
                    suggestions = suggestionsProvider(newValue)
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
                            draft.type = item.type
                            draft.sets = item.sets
                            draft.reps = item.reps
                            draft.durationSeconds = item.durationSeconds
                            draft.restSeconds = item.restSeconds
                            draft.weightKg = item.weightKg
                            weightText = Self.formatWeightInput(item.weightKg)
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

            if draft.type == .reps || draft.type == .isometry {
                Picker("Modalità", selection: $draft.type) {
                    Text("REPS").tag(ExerciseType.reps)
                    Text("ISOMETRIA").tag(ExerciseType.isometry)
                }
                .pickerStyle(.segmented)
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
            NumericInputRow(title: "Set", value: $draft.sets, range: 1...50)

            if draft.type == .reps {
                Toggle(
                    "A sfinimento (MAX)",
                    isOn: Binding(
                        get: { isMaxTarget(draft.reps) },
                        set: { draft.reps = $0 ? 0 : 10 }
                    )
                )
                if !isMaxTarget(draft.reps) {
                    NumericInputRow(title: "Ripetizioni", value: $draft.reps, range: 1...300)
                }
            } else {
                Toggle(
                    "A sfinimento (MAX)",
                    isOn: Binding(
                        get: { isMaxTarget(draft.durationSeconds) },
                        set: { draft.durationSeconds = $0 ? 0 : 30 }
                    )
                )
                if !isMaxTarget(draft.durationSeconds) {
                    DurationInputRow(title: "Durata", seconds: $draft.durationSeconds, minSeconds: 1)
                }
            }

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
                Picker(
                    "Autocount",
                    selection: Binding(
                        get: { draft.autoCountType ?? "" },
                        set: { draft.autoCountType = $0.isEmpty ? nil : $0 }
                    )
                ) {
                    Text("Spento").tag("")
                    Text("Push-Up").tag("pushups")
                    Text("Pull-Up").tag("pullups")
                    Text("Squat").tag("squats")
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(AppTheme.card)
        }
    }

    // MARK: - EMOM (Set e Round rigorosamente separati, NO preset rapidi, NO badge ripetuti)

    @ViewBuilder
    private var emomSections: some View {
        Section {
            TextField("Nome blocco (opzionale)", text: $draft.name)
            NumericInputRow(title: "Set", value: $draft.sets, range: 1...50)
            NumericInputRow(
                title: "Round per Set",
                value: Binding(
                    get: { draft.effectiveEmomRounds },
                    set: { draft.emomRounds = max(1, $0) }
                ),
                range: 1...120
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
            NumericInputRow(title: isCircuit ? "Giri" : "Round", value: $draft.sets, range: 1...50)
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
            ForEach(Array(subs.enumerated()), id: \.element.id) { idx, _ in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        TextField("Nome esercizio \(idx + 1)", text: subNameBinding(idx))
                            .font(.subheadline.weight(.semibold))
                        if subs.count > minCount {
                            Button(role: .destructive) {
                                draft.subExercises?.remove(at: idx)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Picker("Tipo", selection: subTypeBinding(idx)) {
                        Text("REPS").tag(SubExerciseType.reps)
                        Text("ISOMETRIA").tag(SubExerciseType.isometry)
                        Text("CARDIO").tag(SubExerciseType.cardio)
                    }
                    .pickerStyle(.segmented)

                    if let sub = draft.subExercises?[safeIndex: idx] {
                        if sub.type.isDurationBased {
                            Toggle(
                                "A sfinimento (MAX)",
                                isOn: Binding(
                                    get: { isMaxTarget(sub.durationSeconds) },
                                    set: { draft.subExercises?[idx].durationSeconds = $0 ? 0 : 30 }
                                )
                            )
                            if !isMaxTarget(sub.durationSeconds) {
                                DurationInputRow(title: "Durata", seconds: subDurationBinding(idx), minSeconds: 1)
                            }
                        } else {
                            Toggle(
                                "A sfinimento (MAX)",
                                isOn: Binding(
                                    get: { isMaxTarget(sub.reps) },
                                    set: { draft.subExercises?[idx].reps = $0 ? 0 : 10 }
                                )
                            )
                            if !isMaxTarget(sub.reps) {
                                NumericInputRow(title: "Ripetizioni", value: subRepsBinding(idx), range: 1...300)
                            }
                        }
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
                list.append(SubExercise(name: "", type: .reps, reps: 10, durationSeconds: 0, weightKg: nil))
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
            ForEach(Array(steps.enumerated()), id: \.element.id) { idx, _ in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Step \(idx + 1)")
                            .font(.caption.weight(.black))
                            .foregroundStyle(AppTheme.accent)
                        Spacer()
                        if steps.count > 1 {
                            Button(role: .destructive) {
                                draft.pyramidSteps?.remove(at: idx)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let step = draft.pyramidSteps?[safeIndex: idx] {
                        Toggle(
                            "A sfinimento (MAX)",
                            isOn: Binding(
                                get: { isMaxTarget(step.reps) },
                                set: { draft.pyramidSteps?[idx].reps = $0 ? 0 : 10 }
                            )
                        )
                        if !isMaxTarget(step.reps) {
                            NumericInputRow(title: "Ripetizioni", value: pyramidRepsBinding(idx), range: 1...300)
                        }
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
                let nextReps = last.map { $0.reps > 0 ? $0.reps + 5 : 10 } ?? 10
                list.append(PyramidStep(reps: nextReps, restSeconds: last?.restSeconds ?? 60, weightKg: last?.weightKg))
                draft.pyramidSteps = list
                Haptics.light()
            } label: {
                Label("Aggiungi step", systemImage: "plus.circle.fill")
                    .foregroundStyle(AppTheme.accent)
            }
        }
        .listRowBackground(AppTheme.card)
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

        switch newType {
        case .emom:
            let existingSubs = draft.subExercises ?? [
                SubExercise(
                    name: draft.name,
                    type: draft.type == .cardio ? .cardio : (draft.type == .isometry ? .isometry : .reps),
                    reps: draft.reps,
                    durationSeconds: draft.durationSeconds,
                    weightKg: Self.parseWeight(weightText),
                    instructionNote: draft.instructionNote
                )
            ]
            draft.type = .emom
            draft.sets = 1
            draft.emomRounds = max(1, draft.emomRounds ?? 10)
            draft.emomRoundDuration = max(1, draft.emomRoundDuration ?? 60)
            draft.durationSeconds = draft.emomRoundDuration ?? 60
            draft.pyramidSteps = nil
            draft.subExercises = existingSubs.isEmpty ? [SubExercise(name: "")] : existingSubs

        case .superset, .circuit:
            var existingSubs = draft.subExercises ?? [
                SubExercise(
                    name: draft.name,
                    type: draft.type == .cardio ? .cardio : (draft.type == .isometry ? .isometry : .reps),
                    reps: draft.reps,
                    durationSeconds: draft.durationSeconds,
                    weightKg: Self.parseWeight(weightText),
                    instructionNote: draft.instructionNote
                )
            ]
            while existingSubs.count < 2 {
                existingSubs.append(SubExercise(name: "", type: .reps, reps: 10, durationSeconds: 0))
            }
            draft.type = newType
            draft.groupCategory = newType == .circuit ? .circuit : .superset
            draft.trackingMode = newType == .circuit ? .stopwatch : .repsLoad
            draft.sets = max(1, draft.sets)
            if newType == .circuit && draft.restSeconds == 0 {
                draft.restSeconds = 60
            }
            draft.pyramidSteps = nil
            draft.emomRounds = nil
            draft.emomRoundDuration = nil
            draft.subExercises = existingSubs

        case .pyramid:
            let baseReps = draft.reps > 0 ? draft.reps : 10
            let baseRest = draft.restSeconds
            let baseWeight = Self.parseWeight(weightText)
            draft.type = .pyramid
            draft.sets = 1
            draft.restSeconds = 0
            draft.subExercises = nil
            draft.emomRounds = nil
            draft.emomRoundDuration = nil
            draft.pyramidSteps = draft.pyramidSteps ?? [
                PyramidStep(reps: baseReps, restSeconds: baseRest, weightKg: baseWeight),
                PyramidStep(reps: baseReps + 5, restSeconds: baseRest, weightKg: baseWeight),
            ]

        case .reps, .isometry, .cardio:
            let firstSub = draft.subExercises?.first
            draft.type = newType
            if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let subName = firstSub?.name {
                draft.name = subName
            }
            if newType == .reps {
                draft.reps = max(0, firstSub?.reps ?? (draft.reps > 0 ? draft.reps : 10))
            } else {
                draft.durationSeconds = max(0, firstSub?.durationSeconds ?? (draft.durationSeconds > 0 ? draft.durationSeconds : 30))
            }
            draft.subExercises = nil
            draft.pyramidSteps = nil
            draft.emomRounds = nil
            draft.emomRoundDuration = nil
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
            draft.weightKg = Self.parseWeight(weightText)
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
                guard draft.subExercises?.indices.contains(idx) == true else { return }
                draft.subExercises?[idx].type = newType
                if newType.isDurationBased && (draft.subExercises?[idx].durationSeconds ?? 0) == 0 {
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
            get: { Self.formatWeightInput(draft.subExercises?[safeIndex: idx]?.weightKg) },
            set: { if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].weightKg = Self.parseWeight($0) } }
        )
    }

    private func subNoteBinding(_ idx: Int) -> Binding<String> {
        Binding(
            get: { draft.subExercises?[safeIndex: idx]?.instructionNote ?? "" },
            set: { if draft.subExercises?.indices.contains(idx) == true { draft.subExercises?[idx].instructionNote = $0.isEmpty ? nil : $0 } }
        )
    }

    private func pyramidRepsBinding(_ idx: Int) -> Binding<Int> {
        Binding(
            get: { draft.pyramidSteps?[safeIndex: idx]?.reps ?? 10 },
            set: { if draft.pyramidSteps?.indices.contains(idx) == true { draft.pyramidSteps?[idx].reps = max(0, $0) } }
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
            get: { Self.formatWeightInput(draft.pyramidSteps?[safeIndex: idx]?.weightKg) },
            set: { if draft.pyramidSteps?.indices.contains(idx) == true { draft.pyramidSteps?[idx].weightKg = Self.parseWeight($0) } }
        )
    }

    private static func formatWeightInput(_ weight: Double?) -> String {
        guard let weight, weight > 0 else { return "" }
        return String(format: "%g", weight).replacingOccurrences(of: ".", with: ",")
    }

    private static func parseWeight(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite, value > 0 else {
            return nil
        }
        return (value * 100).rounded() / 100
    }
}

/// Riga input numerico puro da tastiera (ZERO Stepper, ZERO pulsanti +/-).
struct NumericInputRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String? = nil

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            TextField("\(range.lowerBound)", text: $text)
                .keyboardType(.numberPad)
                .focused($isFocused)
                .multilineTextAlignment(.center)
                .font(.body.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 78)
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onAppear {
                    text = "\(value)"
                }
                .onChange(of: text) { _, newValue in
                    let digits = newValue.filter(\.isNumber)
                    if digits != newValue {
                        text = digits
                        return
                    }
                    if let parsed = Int(digits) {
                        value = min(range.upperBound, max(range.lowerBound, parsed))
                    }
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused {
                        let clamped = min(range.upperBound, max(range.lowerBound, Int(text) ?? value))
                        value = clamped
                        text = "\(clamped)"
                    }
                }
                .onChange(of: value) { _, newValue in
                    if !isFocused && text != "\(newValue)" {
                        text = "\(newValue)"
                    }
                }

            if let unit, !unit.isEmpty {
                Text(unit)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Riga input durata pulita (`Min : Sec`) solo da tastiera numerica (ZERO Stepper, ZERO pulsanti +/-).
struct DurationInputRow: View {
    let title: String
    @Binding var seconds: Int
    var minSeconds: Int = 0

    @State private var minText: String = ""
    @State private var secText: String = ""
    @FocusState private var focusedField: Field?

    private enum Field {
        case minutes
        case seconds
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            HStack(spacing: 6) {
                TextField("0", text: $minText)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .minutes)
                    .multilineTextAlignment(.center)
                    .font(.body.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 50)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("m")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Text(":")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(AppTheme.subtleText)
                TextField("00", text: $secText)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .seconds)
                    .multilineTextAlignment(.center)
                    .font(.body.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 50)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("s")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
        .padding(.vertical, 2)
        .onAppear {
            syncFromSeconds(seconds)
        }
        .onChange(of: minText) { _, newValue in
            let digits = newValue.filter(\.isNumber)
            if digits != newValue { minText = digits; return }
            applyTypedValues()
        }
        .onChange(of: secText) { _, newValue in
            let digits = newValue.filter(\.isNumber)
            if digits != newValue { secText = digits; return }
            applyTypedValues()
        }
        .onChange(of: focusedField) { _, field in
            if field == nil {
                applyTypedValues(clampFields: true)
            }
        }
        .onChange(of: seconds) { _, newValue in
            if focusedField == nil {
                syncFromSeconds(newValue)
            }
        }
    }

    private func syncFromSeconds(_ total: Int) {
        let safe = max(minSeconds, total)
        minText = "\(safe / 60)"
        secText = String(format: "%02d", safe % 60)
    }

    private func applyTypedValues(clampFields: Bool = false) {
        let mins = max(0, min(180, Int(minText) ?? 0))
        let secsRaw = max(0, Int(secText) ?? 0)
        let secs = clampFields ? min(59, secsRaw) : secsRaw
        let total = max(minSeconds, mins * 60 + secs)
        seconds = total
        if clampFields {
            syncFromSeconds(total)
        }
    }
}

/// Sheet compatto per impostare la pausa tra due esercizi consecutivi (solo tastiera numerica).
struct TransitionRestSheet: View {
    let fromExerciseName: String
    let toExerciseName: String
    let onSave: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftSeconds: Int

    init(
        fromExerciseName: String,
        toExerciseName: String,
        initialSeconds: Int,
        onSave: @escaping (Int) -> Void
    ) {
        self.fromExerciseName = fromExerciseName
        self.toExerciseName = toExerciseName
        self._draftSeconds = State(initialValue: max(0, initialSeconds))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DurationInputRow(title: "Durata pausa", seconds: $draftSeconds, minSeconds: 0)
                } header: {
                    Text("Tra \"\(fromExerciseName.isEmpty ? "Esercizio" : fromExerciseName)\" e \"\(toExerciseName.isEmpty ? "Successivo" : toExerciseName)\"")
                } footer: {
                    Text("Inserisci minuti e secondi da tastiera. Imposta 0m : 00s per nessuna pausa.")
                }
                .listRowBackground(AppTheme.card)

                if draftSeconds > 0 {
                    Section {
                        Button(role: .destructive) {
                            onSave(0)
                            dismiss()
                        } label: {
                            Label("Rimuovi pausa", systemImage: "trash")
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .listRowBackground(AppTheme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Pausa tra esercizi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Applica") {
                        onSave(max(0, draftSeconds))
                        dismiss()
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
        .presentationDetents([.medium])
    }
}

private extension Array {
    subscript(safeIndex index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
