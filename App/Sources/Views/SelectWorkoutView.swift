import SwiftUI

/// Schermata dedicata "Scegli Scheda" (card uniformi con `SchedeListView`, nessun Play ridondante).
struct SelectWorkoutView: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager

    @State private var folderFilter: SchedeStore.FolderFilter = .all
    @State private var sortOrder: SchedeStore.SortOrder = .recent
    @State private var searchText: String = ""
    @State private var previewScheda: Scheda?
    @State private var isNewSchedaEditorPresented = false

    private var lastExecutionByScheda: [Int: Date] {
        var map: [Int: Date] = [:]
        for run in historyStore.runs {
            guard let id = run.idScheda, let date = run.executionDate else { continue }
            if let existing = map[id] {
                if date > existing { map[id] = date }
            } else {
                map[id] = date
            }
        }
        return map
    }

    private var isFilteringSpecificFolder: Bool {
        if case .folder = folderFilter { return true }
        return false
    }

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
        let searched: [Scheda]
        if query.isEmpty {
            searched = base
        } else {
            searched = base.filter { scheda in
                if scheda.nome.lowercased().contains(query) { return true }
                return scheda.exercises.contains { ex in
                    if ex.name.lowercased().contains(query) { return true }
                    return ex.subExercises?.contains { $0.name.lowercased().contains(query) } ?? false
                }
            }
        }

        if isFilteringSpecificFolder && query.isEmpty {
            return searched
        }
        return schedeStore.sortedSchede(from: searched, lastExecutionDates: lastExecutionByScheda, sortOrder: sortOrder)
    }

    private var initialFolderForEditor: String? {
        if case .folder(let id) = folderFilter { return id }
        return nil
    }

    var body: some View {
        let lastDates = lastExecutionByScheda
        let workouts = filteredWorkouts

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

                        if workouts.isEmpty {
                            ContentUnavailableView(
                                "Nessuna scheda trovata",
                                systemImage: "folder",
                                description: Text("Prova a cambiare filtro cartella o termine di ricerca.")
                            )
                            .padding(.top, 32)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(Array(workouts.enumerated()), id: \.element.id) { index, scheda in
                                    SchedaRowCard(
                                        scheda: scheda,
                                        orderBadgeNumber: (isFilteringSpecificFolder
                                            && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                            ? index + 1 : nil,
                                        isActive: homeStore.activeCheckpoint?.schedaId == scheda.idScheda,
                                        folderName: isFilteringSpecificFolder ? nil : schedeStore.folderName(for: scheda.idScheda),
                                        lastExecutionDate: lastDates[scheda.idScheda],
                                        onTap: { previewScheda = scheda }
                                    ) {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(AppTheme.subtleText.opacity(0.6))
                                    }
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
        .toolbar {
            if !isFilteringSpecificFolder {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(SchedeStore.SortOrder.allCases) { order in
                            Button {
                                Haptics.selection()
                                sortOrder = order
                            } label: {
                                if sortOrder == order {
                                    Label(order.title, systemImage: "checkmark")
                                } else {
                                    Text(order.title)
                                }
                            }
                        }
                    } label: {
                        Label("Ordina", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
        }
        .sheet(item: $previewScheda) { scheda in
            SchedaPreviewSheet(userId: userId, initialScheda: scheda)
        }
        .sheet(isPresented: $isNewSchedaEditorPresented) {
            WorkoutEditorView(userId: userId, initialFolderId: initialFolderForEditor)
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
                    .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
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
            Haptics.selection()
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
        .pressScaleButtonStyle()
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
