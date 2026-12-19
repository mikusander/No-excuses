import SwiftUI

struct SchedaPreviewSheet: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(\.dismiss) private var dismiss

    @State private var draftScheda: Scheda
    @State private var hasUnsavedChanges = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var editingIndex: Int?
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
                                }
                                .buttonStyle(.plain)

                                if index < draftScheda.exercises.count - 1 && exercise.transitionRestSeconds > 0 {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock")
                                            .foregroundStyle(AppTheme.accent)
                                        Text("Pausa tra esercizi: \(formatDuration(exercise.transitionRestSeconds))")
                                            .font(.caption.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(AppTheme.subtleText)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(AppTheme.card, in: Capsule())
                                    .overlay(Capsule().strokeBorder(AppTheme.cardBorder, lineWidth: 1))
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
                HStack(spacing: 12) {
                    if hasUnsavedChanges {
                        Button {
                            Task { await saveChanges() }
                        } label: {
                            Text(isSaving ? "Salvataggio..." : "Salva")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .foregroundStyle(.white)
                        }
                        .disabled(isSaving)
                    }

                    Button {
                        Haptics.medium()
                        isWorkoutPlaceholderPresented = true
                    } label: {
                        Label("Inizia Allenamento", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .foregroundStyle(.black)
                    }
                    .disabled(draftScheda.exercises.isEmpty)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
            .sheet(isPresented: Binding(
                get: { editingIndex != nil },
                set: { if !$0 { editingIndex = nil } }
            )) {
                if let idx = editingIndex, draftScheda.exercises.indices.contains(idx) {
                    QuickEditExerciseSheet(exercise: draftScheda.exercises[idx]) { updated in
                        draftScheda.exercises[idx] = updated
                        hasUnsavedChanges = true
                    }
                }
            }
            .fullScreenCover(isPresented: $isWorkoutPlaceholderPresented) {
                ActiveWorkoutPlaceholderView(scheda: draftScheda)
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

                Text(exercise.type.badgeName)
                    .font(.caption2.weight(.black))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.secondarySurface, in: Capsule())
                    .foregroundStyle(.white.opacity(0.85))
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

private struct ActiveWorkoutPlaceholderView: View {
    let scheda: Scheda
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                VStack(spacing: 18) {
                    Image(systemName: "flame.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(AppTheme.accent)
                    Text(scheda.nome)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Il motore completo di allenamento attivo (timer in background, Live Activity, Dynamic Island, Landscape e tutti i tipi di esercizio) sarà implementato nella Milestone 2.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)

                    Button("Torna alla Scheda") {
                        dismiss()
                    }
                    .font(.headline.weight(.bold))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(AppTheme.accent, in: Capsule())
                    .foregroundStyle(.black)
                    .padding(.top, 8)
                }
            }
            .navigationTitle("Allenamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
        }
    }
}
