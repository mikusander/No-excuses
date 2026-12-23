import SwiftUI

struct WorkoutHistoryDetailView: View {
    let userId: String
    let runId: String

    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(HistoryStore.self) private var historyStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(\.dismiss) private var dismiss

    @State private var noteEditorTarget: NoteEditorTarget?
    @State private var repeatScheda: Scheda?
    @State private var isDeleteAlertPresented = false
    @State private var actionError: String?

    private var run: WorkoutRunDetail? {
        historyStore.run(withId: runId)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            if let run {
                let parsed = run.parsedNotes
                let stats = PeriodicReportEngine.estimateSetsAndVolume(for: run.exercisesSnapshot)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        headerCard(run: run, stats: stats)

                        if let actionError {
                            Label(actionError, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        generalNoteSection(run: run, generalNote: parsed.generalNote)

                        exercisesSection(run: run, parsed: parsed)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 100)
                }
                .safeAreaInset(edge: .bottom) {
                    Button {
                        Haptics.medium()
                        let existing = run.idScheda.flatMap { id in
                            schedeStore.schede.first { $0.idScheda == id }
                        }
                        repeatScheda = run.toSchedaForRepeat(existingScheda: existing)
                    } label: {
                        Label("Ripeti Allenamento", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                    }
                    .applePrimaryButtonStyle()
                    .disabled(
                        run.exercisesSnapshot.isEmpty
                            && !schedeStore.schede.contains {
                                $0.idScheda == run.idScheda && !$0.exercises.isEmpty
                            }
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .navigationTitle("Dettaglio Sessione")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                noteEditorTarget = .general(initialText: parsed.generalNote)
                            } label: {
                                Label(
                                    parsed.generalNote.isEmpty ? "Aggiungi note scheda" : "Modifica note scheda",
                                    systemImage: "note.text"
                                )
                            }

                            ShareLink(item: Self.shareableSessionSummary(run: run, stats: stats, parsed: parsed)) {
                                Label("Condividi riepilogo", systemImage: "square.and.arrow.up")
                            }

                            Button(role: .destructive) {
                                isDeleteAlertPresented = true
                            } label: {
                                Label("Elimina sessione", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
                .sheet(item: $noteEditorTarget) { target in
                    EditHistoryNoteSheet(
                        title: target.title,
                        subtitle: target.subtitle,
                        initialText: target.initialText
                    ) { updatedText in
                        try await saveNote(run: run, parsed: parsed, target: target, text: updatedText)
                    }
                }
                .sheet(item: $repeatScheda) { scheda in
                    SchedaPreviewSheet(userId: userId, initialScheda: scheda)
                }
                .alert("Elimina sessione?", isPresented: $isDeleteAlertPresented) {
                    Button("Annulla", role: .cancel) {}
                    Button("Elimina", role: .destructive) {
                        Task { await deleteCurrentRun(run) }
                    }
                } message: {
                    Text("Questa sessione e tutte le note collegate verranno rimosse dallo storico.")
                }
            } else {
                ContentUnavailableView(
                    "Sessione non trovata",
                    systemImage: "calendar.badge.exclamationmark",
                    description: Text("Questa sessione potrebbe essere stata eliminata.")
                )
            }
        }
    }

    // MARK: - Header KPI

    private func headerCard(run: WorkoutRunDetail, stats: (sets: Int, volumeKg: Double)) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(run.displayName)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    if let date = run.executionDate {
                        Text(
                            date.formatted(
                                .dateTime.weekday(.wide).day().month(.wide).year().hour().minute().locale(Locale(identifier: "it_IT"))
                            ).capitalized
                        )
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)
                    }
                }
                Spacer()
                if run.isPendingOfflineSync {
                    Label("In coda", systemImage: "icloud.and.arrow.up")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.orange, in: Capsule())
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                kpiTile(
                    icon: "clock.fill",
                    label: "Durata",
                    value: (run.durataTotaleSecondi ?? 0) > 0 ? formatDurationCompact(run.durataTotaleSecondi ?? 0) : "—"
                )
                kpiTile(
                    icon: "list.bullet",
                    label: "Esercizi",
                    value: "\(run.exercisesSnapshot.count)"
                )
                kpiTile(
                    icon: "square.stack.3d.up.fill",
                    label: "Serie Totali",
                    value: "\(stats.sets)"
                )
                kpiTile(
                    icon: "scalemass.fill",
                    label: "Volume Stimato",
                    value: stats.volumeKg > 0 ? PeriodicReportEngine.formatVolumeKg(stats.volumeKg) : "—"
                )
            }
        }
        .padding(18)
        .fitnessCard(cornerRadius: 24, borderColor: AppTheme.accent.opacity(0.25))
    }

    private func kpiTile(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppTheme.accent)
                .frame(width: 28, height: 28)
                .background(AppTheme.accent.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Text(value)
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(AppTheme.secondarySurface.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Note Generali Scheda

    private func generalNoteSection(run: WorkoutRunDetail, generalNote: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Note Generali Scheda", systemImage: "note.text")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if !generalNote.isEmpty {
                    Button("Modifica") {
                        Haptics.light()
                        noteEditorTarget = .general(initialText: generalNote)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                }
            }

            if generalNote.isEmpty {
                Button {
                    Haptics.light()
                    noteEditorTarget = .general(initialText: "")
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(AppTheme.accent)
                        Text("Aggiungi note alla scheda")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(14)
                    .fitnessCard(cornerRadius: 18)
                }
                .buttonStyle(.plain)
            } else {
                Text(generalNote)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .fitnessCard(cornerRadius: 18)
            }
        }
    }

    // MARK: - Esercizi Eseguiti

    private func exercisesSection(run: WorkoutRunDetail, parsed: ParsedWorkoutNotes) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Esercizi Eseguiti")
                .font(.headline)
                .foregroundStyle(.white)

            if run.exercisesSnapshot.isEmpty {
                Text("Nessuno snapshot esercizi disponibile per questa sessione.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fitnessCard(cornerRadius: 18)
            } else {
                ForEach(Array(run.exercisesSnapshot.enumerated()), id: \.offset) { index, ex in
                    let exNote = parsed.exerciseNotesByIndex[index] ?? ""
                    exerciseDetailCard(index: index, exercise: ex, exerciseNote: exNote)
                }
            }
        }
    }

    private func exerciseDetailCard(index: Int, exercise: Exercise, exerciseNote: String) -> some View {
        let trendSeries = historyStore.trendSeries(forExerciseName: exercise.name)

        return VStack(alignment: .leading, spacing: 10) {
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

                if exercise.type != .reps {
                    Text(exercise.type.badgeName)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.secondarySurface, in: Capsule())
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            // Carico e istruzioni
            if !exercise.type.isComplex {
                HStack(spacing: 12) {
                    Label(formatWeight(exercise.weightKg), systemImage: "scalemass.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }
                .padding(.leading, 34)
            }

            // Risultati registrati sui set MAX / completati
            if let records = exercise.completedSetsRecords, records.contains(where: { ($0 ?? 0) > 0 }) {
                let items = records.enumerated().compactMap { idx, value -> String? in
                    guard let v = value, WorkoutLimits.validRecord(v) else { return nil }
                    if exercise.type == .pyramid {
                        guard let steps = exercise.pyramidSteps, steps.indices.contains(idx) else { return nil }
                        let metric = steps[idx].type.isDurationBased ? formatDuration(Int(v.rounded())) : "\(Int(v.rounded())) reps"
                        return "Step \(idx + 1): \(metric)"
                    }
                    if exercise.type == .isometry || exercise.type == .cardio {
                        return "Set \(idx + 1): \(formatDuration(Int(v.rounded())))"
                    }
                    return "Set \(idx + 1): \(Int(v.rounded())) reps"
                }
                if !items.isEmpty {
                    Text(items.joined(separator: " · "))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.leading, 34)
                }
            }

            // Step Piramide
            if let steps = exercise.pyramidSteps, !steps.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { sIdx, step in
                        HStack {
                            Text("Step \(sIdx + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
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

            // Sub-esercizi (EMOM / Superset / Circuito)
            if let subs = exercise.subExercises, !subs.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(subs.enumerated()), id: \.element.id) { subIdx, sub in
                        HStack {
                            Text("\(subIdx + 1). \(sub.name)")
                                .font(.caption.weight(.semibold))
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

            // Tempi giro circuito cronometro
            if let laps = exercise.lapDurationsSeconds, !laps.isEmpty {
                let lapStrings = laps.enumerated().map { "Giro \($0.offset + 1): \($0.element > 0 ? formatDuration($0.element) : "—")" }
                VStack(alignment: .leading, spacing: 2) {
                    Text(lapStrings.joined(separator: " · "))
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.cyan)
                    if let total = exercise.totalCircuitDurationSeconds, total > 0 {
                        Text("Totale circuito: \(formatDuration(total))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppTheme.subtleText)
                    }
                }
                .padding(.leading, 34)
            }

            // Nota istruzioni della scheda
            if let instruction = exercise.instructionNote, !instruction.isEmpty {
                Label(instruction, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(AppTheme.subtleText)
                    .padding(.leading, 34)
            }

            // Nota sessione dell'esercizio (senza tag)
            if !exerciseNote.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("NOTA SESSIONE")
                        .font(.caption2.weight(.black))
                        .tracking(0.6)
                        .foregroundStyle(AppTheme.accentLight)
                    Text(exerciseNote)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.secondarySurface.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.leading, 34)
            }

            // Barra azioni esercizio (Modifica nota + Trend)
            HStack(spacing: 12) {
                Button {
                    Haptics.light()
                    noteEditorTarget = .exercise(
                        index: index,
                        exerciseName: exercise.name.isEmpty ? "Esercizio \(index + 1)" : exercise.name,
                        initialText: exerciseNote
                    )
                } label: {
                    Label(
                        exerciseNote.isEmpty ? "Aggiungi nota" : "Modifica nota",
                        systemImage: "pencil.line"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                }
                .buttonStyle(.plain)

                if let trendSeries {
                    Spacer()
                    NavigationLink {
                        ExerciseTrendDetailView(series: trendSeries)
                    } label: {
                        Label("Trend", systemImage: "chart.xyaxis.line")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.leading, 34)
            .padding(.top, 2)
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

    // MARK: - Azioni

    private func saveNote(
        run: WorkoutRunDetail,
        parsed: ParsedWorkoutNotes,
        target: NoteEditorTarget,
        text: String
    ) async throws {
        var newGeneral = parsed.generalNote
        var newExercises = parsed.exerciseNotesByIndex

        switch target {
        case .general:
            newGeneral = text
        case .exercise(let index, _, _):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                newExercises.removeValue(forKey: index)
            } else {
                newExercises[index] = trimmed
            }
        }

        _ = try await historyStore.saveNotes(
            for: run,
            generalNote: newGeneral,
            exerciseNotesByIndex: newExercises,
            userId: userId
        )
        Haptics.success()
        syncHistoryChanges()
    }

    private func syncHistoryChanges() {
        syncManager.refreshCounts(userId: userId)
        guard NetworkMonitor.shared.isOnline else { return }
        Task {
            await syncManager.syncAll(userId: userId, schedeStore: schedeStore, homeStore: homeStore, historyStore: historyStore)
        }
    }

    private func deleteCurrentRun(_ run: WorkoutRunDetail) async {
        actionError = nil
        do {
            try await historyStore.deleteRun(run, userId: userId)
            syncHistoryChanges()
            Haptics.success()
            homeStore.updateDashboard(
                userId: userId, history: historyStore.runs,
                schede: schedeStore.schede, folderState: schedeStore.folderState)
            dismiss()
        } catch {
            Haptics.error()
            actionError = "Errore eliminazione: \(error.localizedDescription)"
        }
    }

    static func shareableSessionSummary(
        run: WorkoutRunDetail,
        stats: (sets: Int, volumeKg: Double),
        parsed: ParsedWorkoutNotes
    ) -> String {
        var lines: [String] = []
        lines.append("No-Excuses — \(run.displayName)")
        if let date = run.executionDate {
            let formattedDate = date.formatted(
                .dateTime.weekday(.wide).day().month(.wide).year().hour().minute().locale(Locale(identifier: "it_IT"))
            ).capitalized
            lines.append(formattedDate)
        }
        var meta: [String] = []
        if let dur = run.durataTotaleSecondi, dur > 0 {
            meta.append("Durata: \(formatDurationCompact(dur))")
        }
        meta.append("Esercizi: \(run.exercisesSnapshot.count)")
        meta.append("Serie: \(stats.sets)")
        if stats.volumeKg > 0 {
            meta.append("Volume: \(PeriodicReportEngine.formatVolumeKg(stats.volumeKg))")
        }
        lines.append("• " + meta.joined(separator: " · "))

        if !run.exercisesSnapshot.isEmpty {
            lines.append("")
            for (idx, ex) in run.exercisesSnapshot.enumerated() {
                let name = ex.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "Esercizio \(idx + 1)" : ex.name
                lines.append("\(idx + 1). \(name) — \(ex.summaryLine)")
            }
        }

        let trimmedNote = parsed.generalNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNote.isEmpty {
            lines.append("")
            lines.append("Note: \(trimmedNote)")
        }

        return lines.joined(separator: "\n")
    }
}
