import SwiftUI

struct ExerciseNoteSheet: View {
    let exerciseName: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var noteText: String
    @FocusState private var isEditorFocused: Bool

    init(exerciseName: String, initialNote: String, onSave: @escaping (String) -> Void) {
        self.exerciseName = exerciseName
        self.onSave = onSave
        self._noteText = State(initialValue: initialNote)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(exerciseName.isEmpty ? "Esercizio" : exerciseName)
                            .font(.headline)
                            .foregroundStyle(AppTheme.accent)
                        Spacer()
                        if !noteText.isEmpty {
                            Button("Svuota") {
                                Haptics.light()
                                noteText = ""
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $noteText)
                            .focused($isEditorFocused)
                            .scrollContentBackground(.hidden)
                            .padding(12)
                            .foregroundStyle(.white)
                        if noteText.isEmpty {
                            Text("Es. presa più stretta, ultima rep pulita, aumenta carico prossima volta...")
                                .font(.body)
                                .foregroundStyle(AppTheme.subtleText.opacity(0.6))
                                .padding(.horizontal, 17)
                                .padding(.vertical, 20)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isEditorFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isEditorFocused ? 1.5 : 0.75)
                    )
                    .frame(minHeight: 150)

                    Spacer(minLength: 0)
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
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { isEditorFocused = false }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                isEditorFocused = true
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct MaxPerformanceSheet: View {
    let request: MaxRecordRequest
    var previousRecordLabel: String? = nil
    let onConfirm: (Double?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var valueText: String
    @State private var isFieldFocused: Bool = false

    init(
        request: MaxRecordRequest,
        previousRecordLabel: String? = nil,
        onConfirm: @escaping (Double?) -> Void
    ) {
        self.request = request
        self.previousRecordLabel = previousRecordLabel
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
                    VStack(spacing: 16) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(AppTheme.accent)
                        VStack(spacing: 4) {
                            Text(request.exerciseName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                            Text("\(request.setLabel) · Sfinimento (MAX)")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.subtleText)
                            if let previousRecordLabel, !previousRecordLabel.isEmpty {
                                Label("Ultima volta: \(previousRecordLabel)", systemImage: "clock.arrow.circlepath")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.accentLight)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(AppTheme.accent.opacity(0.14), in: Capsule())
                                    .padding(.top, 4)
                            }
                        }

                        AutoSelectTextField(
                            placeholder: request.metric == .reps ? "Ripetizioni eseguite" : "Secondi mantenuti",
                            text: $valueText,
                            keyboardType: .decimalPad,
                            textAlignment: .center,
                            font: .monospacedDigitSystemFont(ofSize: 24, weight: .black),
                            accessibilityLabelText: request.metric == .reps ? "Ripetizioni eseguite" : "Secondi mantenuti",
                            autoFocus: true,
                            onFocusChange: { isFieldFocused = $0 }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .padding(.horizontal, 12)
                        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isFieldFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isFieldFocused ? 1.5 : 0.75)
                        )

                        Button {
                            guard let parsed = WorkoutLimits.record(valueText) else { return }
                            onConfirm(parsed)
                            dismiss()
                        } label: {
                            Text("Registra e Continua")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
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

    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseExpanded = false
    @State private var finalNoteDraft: String
    @State private var isSavingNote = false
    @FocusState private var isNoteFocused: Bool

    init(store: ActiveWorkoutStore, onDone: @escaping () -> Void) {
        self.store = store
        self.onDone = onDone
        self._finalNoteDraft = State(initialValue: store.generalNote)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ZStack {
                    if !reduceMotion {
                        Circle()
                            .stroke(AppTheme.accent.opacity(pulseExpanded ? 0.0 : 0.35), lineWidth: 2)
                            .frame(width: 112, height: 112)
                            .scaleEffect(pulseExpanded ? 1.85 : 1.0)
                        Circle()
                            .stroke(AppTheme.accent.opacity(pulseExpanded ? 0.0 : 0.25), lineWidth: 1.5)
                            .frame(width: 112, height: 112)
                            .scaleEffect(pulseExpanded ? 1.45 : 1.0)
                    }

                    Circle()
                        .fill(AppTheme.accent.opacity(0.2))
                        .frame(width: 112, height: 112)
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(AppTheme.accent)
                }
                .padding(.top, 36)
                .onAppear {
                    guard !reduceMotion else { return }
                    withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                        pulseExpanded = true
                    }
                }

                VStack(spacing: 6) {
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

                // Nota finale sessione (salvata come nota generale [Scheda])
                VStack(alignment: .leading, spacing: 8) {
                    Label("Nota finale sessione", systemImage: "note.text")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accentLight)
                    TextField(
                        "Aggiungi una nota per l'intera scheda (opzionale)...",
                        text: $finalNoteDraft,
                        axis: .vertical
                    )
                    .focused($isNoteFocused)
                    .lineLimit(3...6)
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isNoteFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isNoteFocused ? 1.5 : 0.75)
                    )
                }
                .padding(14)
                .fitnessCard(cornerRadius: 18)

                if case .queuedOffline = store.saveResult {
                    Label("Sessione salvata sul dispositivo. Sincronizzazione in attesa.", systemImage: "icloud.slash.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppTheme.Semantic.warning)
                        .multilineTextAlignment(.center)
                } else {
                    Label("Sessione sincronizzata", systemImage: "checkmark.icloud.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppTheme.Semantic.success)
                }

                Button {
                    Task { await saveAndClose() }
                } label: {
                    HStack(spacing: 8) {
                        if isSavingNote {
                            ProgressView().tint(.black)
                        }
                        Text(isSavingNote ? "Salvataggio nota..." : "Torna alla Home")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                }
                .applePrimaryButtonStyle()
                .disabled(isSavingNote)
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fine") { isNoteFocused = false }
                    .fontWeight(.semibold)
            }
        }
    }

    private func saveAndClose() async {
        isNoteFocused = false
        let trimmed = finalNoteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != store.generalNote {
            isSavingNote = true
            await store.saveFinalGeneralNote(
                trimmed,
                historyStore: historyStore,
                syncManager: syncManager
            )
            isSavingNote = false
        }
        onDone()
    }
}
