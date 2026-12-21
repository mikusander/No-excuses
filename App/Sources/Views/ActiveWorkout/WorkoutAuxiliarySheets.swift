import SwiftUI

struct ExerciseNoteSheet: View {
    let exerciseName: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var noteText: String

    init(exerciseName: String, initialNote: String, onSave: @escaping (String) -> Void) {
        self.exerciseName = exerciseName
        self.onSave = onSave
        self._noteText = State(initialValue: initialNote)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 14) {
                    Text(exerciseName)
                        .font(.headline)
                        .foregroundStyle(AppTheme.accent)
                    TextEditor(text: $noteText)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)
                        .frame(minHeight: 160)
                    Spacer()
                }
                .padding(16)
            }
            .navigationTitle("Nota Esercizio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        onSave(noteText)
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(AppTheme.accent)
                }
            }
        }
    }
}

struct MaxPerformanceSheet: View {
    let request: MaxRecordRequest
    let onConfirm: (Double?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var valueText: String

    init(request: MaxRecordRequest, onConfirm: @escaping (Double?) -> Void) {
        self.request = request
        self.onConfirm = onConfirm
        if let suggested = request.suggestedValue, suggested > 0 {
            self._valueText = State(initialValue: "\(suggested)")
        } else {
            self._valueText = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 18) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(AppTheme.accent)
                        VStack(spacing: 4) {
                            Text(request.exerciseName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Text("\(request.setLabel) · Sfinimento (MAX)")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.subtleText)
                        }
                        TextField(
                            request.metric == .reps ? "Ripetizioni eseguite" : "Secondi mantenuti",
                            text: $valueText
                        )
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.title2.monospacedDigit().weight(.black))
                        .padding(16)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)

                        Button {
                            guard let parsed = WorkoutLimits.record(valueText) else { return }
                            onConfirm(parsed)
                            dismiss()
                        } label: {
                            Text("Registra e Continua")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                        }
                        .applePrimaryButtonStyle()
                        .disabled(WorkoutLimits.record(valueText) == nil)

                        Button("Salta senza registrare") {
                            onConfirm(nil)
                            dismiss()
                        }
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                    }
                    .padding(24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Risultato MAX")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct WorkoutCelebrationView: View {
    let store: ActiveWorkoutStore
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseExpanded = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                if !reduceMotion {
                    Circle()
                        .stroke(AppTheme.accent.opacity(pulseExpanded ? 0.0 : 0.35), lineWidth: 2)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulseExpanded ? 1.85 : 1.0)
                    Circle()
                        .stroke(AppTheme.accent.opacity(pulseExpanded ? 0.0 : 0.25), lineWidth: 1.5)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulseExpanded ? 1.45 : 1.0)
                }

                Circle()
                    .fill(AppTheme.accent.opacity(0.2))
                    .frame(width: 120, height: 120)
                Image(systemName: "trophy.fill")
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(AppTheme.accent)
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                    pulseExpanded = true
                }
            }

            VStack(spacing: 8) {
                Text("Allenamento Completato!")
                    .font(.largeTitle.weight(.black))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(store.scheda.nome)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.accentLight)
            }

            HStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(formatDurationCompact(store.workoutElapsedSeconds))
                        .font(.title2.monospacedDigit().weight(.black))
                        .foregroundStyle(.white)
                    Text("Durata")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .fitnessCard(cornerRadius: 18)

                VStack(spacing: 4) {
                    Text("\(store.scheda.exercises.count)")
                        .font(.title2.monospacedDigit().weight(.black))
                        .foregroundStyle(.white)
                    Text("Esercizi")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .fitnessCard(cornerRadius: 18)
            }
            .padding(.horizontal, 24)

            if case .queuedOffline = store.saveResult {
                Label("Sessione salvata sul dispositivo. Sincronizzazione in attesa.", systemImage: "icloud.slash.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            } else {
                Label("Sessione sincronizzata", systemImage: "checkmark.icloud.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.green)
            }

            Spacer()

            Button(action: onDone) {
                Text("Torna alla Home")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
            }
            .applePrimaryButtonStyle()
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }
}
