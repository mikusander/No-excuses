import SwiftUI

struct LiveExerciseEditSheet: View {
    let isCurrentExercise: Bool
    let minSets: Int
    let minEmomRounds: Int
    let onSave: (Exercise, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Exercise
    @State private var weightText: String
    @State private var persistToTemplate: Bool = true

    init(
        exercise: Exercise,
        isCurrentExercise: Bool,
        minSets: Int,
        minEmomRounds: Int,
        onSave: @escaping (Exercise, Bool) -> Void
    ) {
        self.isCurrentExercise = isCurrentExercise
        self.minSets = max(1, minSets)
        self.minEmomRounds = max(1, minEmomRounds)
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
                Section("Esercizio") {
                    TextField("Nome esercizio", text: $draft.name)
                }
                .listRowBackground(AppTheme.card)

                if draft.type == .emom {
                    Section("EMOM") {
                        Stepper("Set: \(draft.sets)", value: $draft.sets, in: minSets...50)
                        Stepper(
                            "Round per Set: \(draft.effectiveEmomRounds)",
                            value: Binding(
                                get: { draft.effectiveEmomRounds },
                                set: { draft.emomRounds = max(minEmomRounds, $0) }
                            ),
                            in: minEmomRounds...120
                        )
                        durationRow(
                            title: "Durata Round",
                            seconds: Binding(
                                get: { draft.effectiveEmomRoundDuration },
                                set: {
                                    let safe = max(5, $0)
                                    draft.emomRoundDuration = safe
                                    draft.durationSeconds = safe
                                }
                            )
                        )
                        durationRow(title: "Recupero tra Set", seconds: $draft.restSeconds)
                    }
                    .listRowBackground(AppTheme.card)
                } else if draft.type != .pyramid {
                    Section("Parametri") {
                        Stepper("Set: \(draft.sets)", value: $draft.sets, in: minSets...30)
                        if draft.type == .reps {
                            Toggle(
                                "A sfinimento (MAX)",
                                isOn: Binding(
                                    get: { isMaxTarget(draft.reps) },
                                    set: { draft.reps = $0 ? 0 : 10 }
                                )
                            )
                            if !isMaxTarget(draft.reps) {
                                Stepper("Ripetizioni: \(draft.reps)", value: $draft.reps, in: 1...300)
                            }
                        } else if draft.type == .isometry || draft.type == .cardio {
                            Toggle(
                                "A sfinimento (MAX)",
                                isOn: Binding(
                                    get: { isMaxTarget(draft.durationSeconds) },
                                    set: { draft.durationSeconds = $0 ? 0 : 30 }
                                )
                            )
                            if !isMaxTarget(draft.durationSeconds) {
                                durationRow(title: "Durata", seconds: $draft.durationSeconds)
                            }
                        }

                        if !draft.type.isComplex {
                            HStack {
                                Text("Carico (kg)")
                                Spacer()
                                TextField("Corpo libero", text: $weightText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 120)
                            }
                        }

                        durationRow(title: "Recupero", seconds: $draft.restSeconds)
                    }
                    .listRowBackground(AppTheme.card)
                }

                Section {
                    Toggle("Aggiorna anche la scheda salvata", isOn: $persistToTemplate)
                } footer: {
                    Text(isCurrentExercise ? "I valori minimi tengono conto dei set/round già in esecuzione." : "Puoi applicare le modifiche solo a questa sessione o anche alla scheda salvata.")
                }
                .listRowBackground(AppTheme.card)
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Modifica Parametri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        if !draft.type.isComplex {
                            draft.weightKg = parseWeight(weightText)
                        }
                        onSave(draft, persistToTemplate)
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(AppTheme.accent)
                }
            }
        }
    }

    private func durationRow(title: String, seconds: Binding<Int>) -> some View {
        let minBinding = Binding<Int>(
            get: { max(0, seconds.wrappedValue) / 60 },
            set: { seconds.wrappedValue = max(0, $0) * 60 + (max(0, seconds.wrappedValue) % 60) }
        )
        let secBinding = Binding<Int>(
            get: { max(0, seconds.wrappedValue) % 60 },
            set: { seconds.wrappedValue = (max(0, seconds.wrappedValue) / 60) * 60 + min(59, max(0, $0)) }
        )
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(formatDuration(seconds.wrappedValue))
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accentLight)
            }
            HStack {
                Stepper("Min: \(minBinding.wrappedValue)", value: minBinding, in: 0...120)
                Stepper("Sec: \(secBinding.wrappedValue)", value: secBinding, in: 0...59)
            }
            .font(.caption)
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
