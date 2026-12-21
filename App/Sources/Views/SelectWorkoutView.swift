import SwiftUI

/// Schermata dedicata "Scegli Scheda" (equivalente nativo iOS di `SelectWorkoutPage.tsx`).
struct SelectWorkoutView: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager

    @State private var folderFilter: SchedeStore.FolderFilter = .all
    @State private var searchText: String = ""
    @State private var previewScheda: Scheda?
    @State private var resumedCheckpoint: ActiveWorkoutCheckpoint?
    @State private var isNewSchedaEditorPresented = false
    @State private var resumeError = false

    private var filteredWorkouts: [Scheda] {
        let base: [Scheda]
        switch folderFilter {
        case .all:
            base = schedeStore.schede
        case .folder(let id):
            base = FolderRepository.orderedSchede(folderId: id, schede: schedeStore.schede, state: schedeStore.folderState)
        case .uncategorized:
            base = schedeStore.uncategorizedSchede
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.filter { scheda in
            if scheda.nome.lowercased().contains(query) { return true }
            return scheda.exercises.contains { ex in
                if ex.name.lowercased().contains(query) { return true }
                return ex.subExercises?.contains { $0.name.lowercased().contains(query) } ?? false
            }
        }
    }

    private var isFilteringSpecificFolder: Bool {
        if case .folder = folderFilter { return true }
        return false
    }

    private var initialFolderForEditor: String? {
        if case .folder(let id) = folderFilter { return id }
        return nil
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if schedeStore.isLoading && schedeStore.schede.isEmpty {
                        ProgressView("Caricamento schede…")
                            .tint(AppTheme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    } else if schedeStore.schede.isEmpty {
                        emptyLibraryView
                    } else {
                        if !schedeStore.folders.isEmpty {
                            folderFilterBar
                        }

                        if filteredWorkouts.isEmpty {
                            ContentUnavailableView(
                                "Nessuna scheda trovata",
                                systemImage: "folder",
                                description: Text("Prova a cambiare filtro cartella o termine di ricerca.")
                            )
                            .padding(.top, 32)
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(filteredWorkouts.enumerated()), id: \.element.id) { index, scheda in
                                    workoutRowCard(index: index, scheda: scheda)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .modifier(PhoneBarScroll())
            .refreshable {
                await syncManager.syncAll(
                    userId: userId,
                    schedeStore: schedeStore,
                    homeStore: homeStore,
                    historyStore: historyStore
                )
            }
        }
        .navigationTitle("Seleziona Scheda")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: "Cerca scheda o esercizio")
        .sheet(item: $previewScheda) { scheda in
            SchedaPreviewSheet(userId: userId, initialScheda: scheda)
        }
        .sheet(isPresented: $isNewSchedaEditorPresented) {
            WorkoutEditorView(userId: userId, initialFolderId: initialFolderForEditor)
        }
        .fullScreenCover(
            item: Binding(
                get: { resumedCheckpoint.map { SelectCheckpointBox(value: $0) } },
                set: { if $0 == nil { resumedCheckpoint = nil } }
            )
        ) { box in
            ActiveWorkoutView(userId: userId, checkpoint: box.value) {
                resumedCheckpoint = nil
                Task {
                    await historyStore.loadAndSync(userId: userId)
                    homeStore.updateDashboard(
                        userId: userId,
                        history: historyStore.runs,
                        schede: schedeStore.schede,
                        folderState: schedeStore.folderState
                    )
                }
            }
            .environment(schedeStore)
        }
        .alert("Sessione non disponibile", isPresented: $resumeError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Il salvataggio locale non è leggibile.")
        }
    }

    private var emptyLibraryView: some View {
        VStack(spacing: 16) {
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 44))
                .foregroundStyle(AppTheme.subtleText.opacity(0.6))
            Text("Nessuna scheda trovata")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text("Non hai ancora creato nessuna scheda di allenamento.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.subtleText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
            Button {
                Haptics.light()
                isNewSchedaEditorPresented = true
            } label: {
                Label("Crea una scheda ora", systemImage: "plus")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
            }
            .applePrimaryButtonStyle()
            .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .fitnessCard(cornerRadius: 26)
        .padding(.top, 24)
    }

    private var folderFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    filterChip(
                        filter: .all,
                        title: "Tutte",
                        count: schedeStore.schede.count,
                        color: AppTheme.accent,
                        showFolderIcon: false
                    )

                    ForEach(schedeStore.folders) { folder in
                        filterChip(
                            filter: .folder(folder.id),
                            title: folder.name,
                            count: schedeStore.schedaCount(in: folder.id),
                            color: Color(hexString: folder.color),
                            showFolderIcon: true
                        )
                    }

                    let uncategorizedCount = schedeStore.uncategorizedSchede.count
                    if uncategorizedCount > 0 || folderFilter == .uncategorized {
                        filterChip(
                            filter: .uncategorized,
                            title: "Senza cartella",
                            count: uncategorizedCount,
                            color: AppTheme.subtleText,
                            showFolderIcon: false
                        )
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func filterChip(
        filter: SchedeStore.FolderFilter,
        title: String,
        count: Int,
        color: Color,
        showFolderIcon: Bool
    ) -> some View {
        let isSelected = folderFilter == filter
        return Button {
            Haptics.light()
            folderFilter = filter
        } label: {
            HStack(spacing: 6) {
                if showFolderIcon {
                    Image(systemName: "folder.fill")
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .black : color)
                }
                Text(title)
                    .font(.caption.weight(.bold))
                Text("\(count)")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .opacity(0.75)
            }
            .foregroundStyle(isSelected ? .black : .white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule().fill(AppTheme.accent)
                }
            }
            .modifier(UnselectedGlassPill(isSelected: isSelected))
        }
        .buttonStyle(.plain)
    }

    private func workoutRowCard(index: Int, scheda: Scheda) -> some View {
        let isActive = homeStore.activeCheckpoint?.schedaId == scheda.idScheda
        let folderName = isFilteringSpecificFolder ? nil : schedeStore.folderName(for: scheda.idScheda)

        return HStack(spacing: 12) {
            Button {
                Haptics.light()
                previewScheda = scheda
            } label: {
                HStack(spacing: 12) {
                    if isFilteringSpecificFolder && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("#\(index + 1)")
                            .font(.caption.monospacedDigit().weight(.black))
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    } else {
                        Image(systemName: "dumbbell.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(scheda.nome)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            if isActive {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(AppTheme.accent)
                                        .frame(width: 6, height: 6)
                                    Text("In corso")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(AppTheme.accent.opacity(0.15), in: Capsule())
                            }
                        }

                        HStack(spacing: 6) {
                            Text("\(scheda.exercises.count) esercizi")
                            if let formattedDate = formattedCreationDate(scheda.dataCreazione) {
                                Text("· \(formattedDate)")
                            }
                            if let folderName {
                                Text("·")
                                Label(folderName, systemImage: "folder.fill")
                                    .foregroundStyle(AppTheme.accentLight)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                        .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                if isActive {
                    Haptics.medium()
                    if let checkpoint = WorkoutCheckpointStore.loadCheckpoint(userId: userId),
                        checkpoint.scheda.idScheda == scheda.idScheda
                    {
                        resumedCheckpoint = checkpoint
                    } else {
                        previewScheda = scheda
                    }
                } else {
                    Haptics.light()
                    previewScheda = scheda
                }
            } label: {
                Image(systemName: isActive ? "flame.fill" : "play.circle.fill")
                    .font(.system(size: isActive ? 22 : 30, weight: .semibold))
                    .foregroundStyle(isActive ? .black : AppTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(
                        isActive ? AppTheme.accent : AppTheme.accent.opacity(0.12),
                        in: Circle()
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isActive ? "Riprendi \(scheda.nome)" : "Apri anteprima \(scheda.nome)")
        }
        .padding(14)
        .fitnessCard(
            cornerRadius: 22,
            borderColor: isActive ? AppTheme.accent.opacity(0.45) : AppTheme.cardBorder
        )
    }

    private func formattedCreationDate(_ iso: String) -> String? {
        guard let date = SupabaseDateParser.parse(iso) else { return nil }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT")))
    }
}

private struct UnselectedGlassPill: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content
        } else {
            content.liquidGlassPill(interactive: false)
        }
    }
}

private struct SelectCheckpointBox: Identifiable {
    let id = "select-active-checkpoint"
    let value: ActiveWorkoutCheckpoint
}
