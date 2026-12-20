import SwiftUI

struct QuickEditExerciseSheet: View {
    let onSave: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Exercise
    @State private var weightText: String

    init(exercise: Exercise, onSave: @escaping (Exercise) -> Void) {
        self.onSave = onSave
        self._draft = State(initialValue: exercise)
        if let w = exercise.weightKg, w > 0 {
            self._weightText = State(initialValue: String(format: "%g", w).replacingOccurrences(of: ".", with: ","))
        } else {
            self._weightText = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Dettagli Esercizio") {
                    TextField("Nome esercizio", text: $draft.name)
                    TextField(
                        "Note esecuzione (opzionale)",
                        text: Binding(
                            get: { draft.instructionNote ?? "" },
                            set: { draft.instructionNote = $0.isEmpty ? nil : $0 }
                        ),
                        axis: .vertical
                    )
                    .lineLimit(2...4)
                }
                .listRowBackground(AppTheme.card)

                switch draft.type {
                case .emom:
                    Section("Configurazione EMOM") {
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
                            title: "Durata Singolo Round",
                            seconds: Binding(
                                get: { draft.effectiveEmomRoundDuration },
                                set: {
                                    let safe = max(5, $0)
                                    draft.emomRoundDuration = safe
                                    draft.durationSeconds = safe
                                }
                            ),
                            minSeconds: 1
                        )
                        DurationInputRow(title: "Recupero tra Set", seconds: $draft.restSeconds, minSeconds: 0)
                    }
                    .listRowBackground(AppTheme.card)

                case .pyramid:
                    Section("Step Piramidali") {
                        ForEach(Array((draft.pyramidSteps ?? []).enumerated()), id: \.element.id) { idx, _ in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Step \(idx + 1)")
                                    .font(.caption.weight(.black))
                                    .foregroundStyle(AppTheme.accent)
                                NumericInputRow(
                                    title: "Ripetizioni",
                                    value: Binding(
                                        get: { draft.pyramidSteps?[idx].reps ?? 0 },
                                        set: { draft.pyramidSteps?[idx].reps = max(0, $0) }
                                    ),
                                    range: 0...200
                                )
                                DurationInputRow(
                                    title: "Recupero",
                                    seconds: Binding(
                                        get: { draft.pyramidSteps?[idx].restSeconds ?? 0 },
                                        set: { draft.pyramidSteps?[idx].restSeconds = max(0, $0) }
                                    ),
                                    minSeconds: 0
                                )
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listRowBackground(AppTheme.card)

                case .superset, .circuit:
                    Section(draft.type == .circuit ? "Configurazione Circuito" : "Configurazione Superset") {
                        NumericInputRow(
                            title: draft.type == .circuit ? "Giri" : "Round",
                            value: $draft.sets,
                            range: 1...30
                        )
                        DurationInputRow(title: "Recupero fine giro", seconds: $draft.restSeconds, minSeconds: 0)
                    }
                    .listRowBackground(AppTheme.card)

                case .reps, .isometry, .cardio:
                    Section("Parametri") {
                        NumericInputRow(title: "Set", value: $draft.sets, range: 1...30)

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
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Modifica Esercizio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Applica") {
                        if !draft.type.isComplex {
                            draft.weightKg = parseWeight(weightText)
                        }
                        onSave(draft)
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
    }

    private func parseWeight(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite, value > 0 else {
            return nil
        }
        return (value * 100).rounded() / 100
    }
}
