import SwiftUI

struct SchedeListView: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor

    @State private var previewScheda: Scheda?
    @State private var isCreateSchedaPresented = false
    @State private var isSmartImportPresented = false
    @State private var importedNameForEditor: String?
    @State private var importedExercisesForEditor: [Exercise]?
    @State private var editingScheda: Scheda?
    @State private var isCreateFolderPresented = false
    @State private var isMoveSchedePresented = false
    @State private var renamingFolder: WorkoutFolder?
    @State private var renameFolderDraft = ""
    @State private var schedaToDelete: Scheda?
    @State private var folderToDelete: WorkoutFolder?

    private var currentFolder: WorkoutFolder? {
        guard let id = schedeStore.selectedFolderId else { return nil }
        return schedeStore.folders.first(where: { $0.id == id })
    }

    private var candidateSchedeToMove: [Scheda] {
        guard let currentFolder else { return [] }
        return schedeStore.schede.filter {
            FolderRepository.folderForScheda(schedaId: $0.idScheda, state: schedeStore.folderState) != currentFolder.id
        }
    }

    private var isShowingFolderOrder: Bool {
        currentFolder != nil && schedeStore.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        @Bindable var store = schedeStore

        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                List {
                    if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                        Section {
                            SyncStatusBanner(userId: userId)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets())
                        }
                    }

                    // Filtro Cartelle
                    if !schedeStore.folders.isEmpty || schedeStore.folderFilter != .all {
                        Section("Cartelle") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                LiquidGlassContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        folderChip(
                                            filter: .all,
                                            title: "Tutte",
                                            count: schedeStore.schede.count,
                                            color: AppTheme.accent,
                                            showFolderIcon: false
                                        )
                                        ForEach(schedeStore.folders) { folder in
                                            folderChip(
                                                filter: .folder(folder.id),
                                                title: folder.name,
                                                count: schedeStore.schedaCount(in: folder.id),
                                                color: Color(hexString: folder.color),
                                                showFolderIcon: true
                                            )
                                            .contextMenu {
                                                Button {
                                                    renameFolderDraft = folder.name
                                                    renamingFolder = folder
                                                } label: {
                                                    Label("Rinomina cartella", systemImage: "pencil")
                                                }
                                                Button(role: .destructive) {
                                                    folderToDelete = folder
                                                } label: {
                                                    Label("Elimina cartella", systemImage: "trash")
                                                }
                                            }
                                        }
                                        let uncategorizedCount = schedeStore.uncategorizedSchede.count
                                        if uncategorizedCount > 0 || schedeStore.folderFilter == .uncategorized {
                                            folderChip(
                                                filter: .uncategorized,
                                                title: "Senza cartella",
                                                count: uncategorizedCount,
                                                color: AppTheme.subtleText,
                                                showFolderIcon: false
                                            )
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                        }
                    }

                    // Header Cartella + Azioni Rapide (fedele a GymCardPage.tsx)
                    if let currentFolder {
                        Section {
                            folderHeaderCard(currentFolder)
                                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                .listRowBackground(Color.clear)
                        }
                    }

                    // Elenco Schede
                    Section {
                        if schedeStore.filteredSchede.isEmpty {
                            ContentUnavailableView(
                                schedeStore.searchText.isEmpty ? "Nessuna Scheda" : "Nessun Risultato",
                                systemImage: "dumbbell",
                                description: Text(
                                    schedeStore.isLoading
                                        ? "Sincronizzazione in corso..."
                                        : (currentFolder != nil
                                            ? "Questa cartella è vuota. Crea una scheda qui o sposta schede esistenti."
                                            : "Non ci sono schede in questa vista.")
                                )
                            )
                            .listRowBackground(Color.clear)
                        } else {
                            ForEach(Array(schedeStore.filteredSchede.enumerated()), id: \.element.id) { index, scheda in
                                schedaRow(index: index, scheda: scheda)
                                    .listRowBackground(AppTheme.card)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            schedaToDelete = scheda
                                        } label: {
                                            Label("Elimina", systemImage: "trash")
                                        }
                                        Button {
                                            Task {
                                                await schedeStore.duplicateScheda(scheda, userId: userId, syncManager: syncManager)
                                                homeStore.updateRecommendations(
                                                    schede: schedeStore.schede,
                                                    folderState: schedeStore.folderState
                                                )
                                            }
                                        } label: {
                                            Label("Duplica", systemImage: "plus.square.on.square")
                                        }
                                        .tint(.blue)
                                    }
                                    .contextMenu {
                                        schedaMenuItems(scheda)
                                    }
                            }
                            .onMove { offsets, destination in
                                schedeStore.reorderFolder(from: offsets, to: destination, userId: userId)
                                homeStore.updateRecommendations(schede: schedeStore.schede, folderState: schedeStore.folderState)
                            }
                            .moveDisabled(!isShowingFolderOrder)
                        }
                    } header: {
                        HStack {
                            Text(selectedSectionTitle)
                            Spacer()
                            if isShowingFolderOrder && schedeStore.filteredSchede.count > 1 {
                                EditButton()
                            }
                            if schedeStore.isSyncing {
                                ProgressView().controlSize(.mini).tint(AppTheme.accent)
                            }
                        }
                    }

                    if let error = schedeStore.errorMessage {
                        Section {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .listRowBackground(Color.red.opacity(0.12))
                        }
                    }
                }
                .modifier(PhoneBarScroll())
                .scrollContentBackground(.hidden)
                .refreshable {
                    await syncManager.syncAll(
                        userId: userId,
                        schedeStore: schedeStore,
                        homeStore: homeStore,
                        historyStore: historyStore
                    )
                }
            }
            .navigationTitle("Schede")
            .searchable(text: $store.searchText, prompt: "Cerca scheda o esercizio")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        isCreateFolderPresented = true
                    } label: {
                        Label("Nuova cartella", systemImage: "folder.badge.plus")
                    }
                    Menu {
                        Button {
                            importedNameForEditor = nil
                            importedExercisesForEditor = nil
                            isCreateSchedaPresented = true
                        } label: {
                            Label("Nuova scheda manuale", systemImage: "plus.circle")
                        }
                        Button {
                            isSmartImportPresented = true
                        } label: {
                            Label("Importa da Testo / Foto (OCR)", systemImage: "doc.text.viewfinder")
                        }
                    } label: {
                        Label("Nuova scheda", systemImage: "plus")
                    }
                }
            }
            .sheet(item: $previewScheda) { scheda in
                SchedaPreviewSheet(userId: userId, initialScheda: scheda)
            }
            .sheet(
                isPresented: $isCreateSchedaPresented,
                onDismiss: {
                    importedNameForEditor = nil
                    importedExercisesForEditor = nil
                }
            ) {
                WorkoutEditorView(
                    userId: userId,
                    initialFolderId: schedeStore.selectedFolderId,
                    initialImportedName: importedNameForEditor,
                    initialImportedExercises: importedExercisesForEditor
                )
            }
            .sheet(isPresented: $isSmartImportPresented) {
                SmartImportSheet(userId: userId, hasExistingExercises: false) { suggestedTitle, imported, _ in
                    importedNameForEditor = suggestedTitle
                    importedExercisesForEditor = imported
                    isCreateSchedaPresented = true
                }
            }
            .sheet(item: $editingScheda) { scheda in
                WorkoutEditorView(
                    userId: userId,
                    existingScheda: scheda,
                    initialFolderId: FolderRepository.folderForScheda(
                        schedaId: scheda.idScheda,
                        state: schedeStore.folderState
                    )
                )
            }
            .sheet(isPresented: $isCreateFolderPresented) {
                CreateFolderSheet { name, colorHex in
                    Task {
                        await schedeStore.createFolder(name: name, color: colorHex, userId: userId)
                        homeStore.updateRecommendations(
                            schede: schedeStore.schede,
                            folderState: schedeStore.folderState
                        )
                    }
                }
            }
            .sheet(isPresented: $isMoveSchedePresented) {
                if let currentFolder {
                    MoveSchedeToFolderSheet(
                        userId: userId,
                        targetFolder: currentFolder,
                        candidateSchede: candidateSchedeToMove
                    ) {}
                }
            }
            .alert(
                "Rinomina Cartella",
                isPresented: Binding(
                    get: { renamingFolder != nil },
                    set: { if !$0 { renamingFolder = nil } }
                )
            ) {
                TextField("Nuovo nome", text: $renameFolderDraft)
                Button("Annulla", role: .cancel) { renamingFolder = nil }
                Button("Salva") {
                    if let folder = renamingFolder {
                        Task {
                            await schedeStore.renameFolder(folderId: folder.id, newName: renameFolderDraft, userId: userId)
                        }
                    }
                    renamingFolder = nil
                }
            }
            .confirmationDialog(
                "Eliminare questa scheda?",
                isPresented: Binding(
                    get: { schedaToDelete != nil },
                    set: { if !$0 { schedaToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Elimina Scheda", role: .destructive) {
                    if let target = schedaToDelete {
                        Task {
                            await schedeStore.deleteScheda(target, userId: userId, syncManager: syncManager)
                            syncManager.refreshCounts(userId: userId)
                            homeStore.updateRecommendations(
                                schede: schedeStore.schede,
                                folderState: schedeStore.folderState
                            )
                        }
                    }
                    schedaToDelete = nil
                }
                Button("Annulla", role: .cancel) { schedaToDelete = nil }
            } message: {
                Text("L'operazione rimuoverà definitivamente \"\(schedaToDelete?.nome ?? "")\".")
            }
            .confirmationDialog(
                "Eliminare questa cartella?",
                isPresented: Binding(
                    get: { folderToDelete != nil },
                    set: { if !$0 { folderToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Elimina Cartella", role: .destructive) {
                    if let target = folderToDelete {
                        Task {
                            await schedeStore.deleteFolder(folderId: target.id, userId: userId)
                            homeStore.updateRecommendations(
                                schede: schedeStore.schede,
                                folderState: schedeStore.folderState
                            )
                        }
                    }
                    folderToDelete = nil
                }
                Button("Annulla", role: .cancel) { folderToDelete = nil }
            } message: {
                Text("Le schede al suo interno non verranno eliminate.")
            }
        }
    }

    // MARK: - Componenti Cartella

    private func folderHeaderCard(_ folder: WorkoutFolder) -> some View {
        let count = schedeStore.schedaCount(in: folder.id)
        let folderColor = Color(hexString: folder.color)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle()
                    .fill(folderColor)
                    .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(folder.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("\(count) \(count == 1 ? "scheda" : "schede")")
                        .font(.caption)
                        .foregroundStyle(AppTheme.subtleText)
                }

                Spacer()

                Button {
                    renameFolderDraft = folder.name
                    renamingFolder = folder
                } label: {
                    Image(systemName: "pencil")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .liquidGlassCircle()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rinomina cartella")

                Button {
                    folderToDelete = folder
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(width: 34, height: 34)
                        .liquidGlassCircle(tint: .red)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Elimina cartella")
            }

            HStack(spacing: 10) {
                Button {
                    Haptics.light()
                    importedNameForEditor = nil
                    importedExercisesForEditor = nil
                    isCreateSchedaPresented = true
                } label: {
                    Label("Crea Scheda Qui", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                }
                .applePrimaryButtonStyle()

                Button {
                    Haptics.light()
                    isMoveSchedePresented = true
                } label: {
                    Label("Sposta (\(candidateSchedeToMove.count))", systemImage: "folder.badge.plus")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                }
                .appleSecondaryButtonStyle()
                .disabled(candidateSchedeToMove.isEmpty)
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 20, borderColor: folderColor.opacity(0.32))
    }

    private var selectedSectionTitle: String {
        switch schedeStore.folderFilter {
        case .all:
            return "Tutte le schede (\(schedeStore.filteredSchede.count))"
        case .folder(let id):
            let name = schedeStore.folders.first(where: { $0.id == id })?.name ?? "Cartella"
            return name
        case .uncategorized:
            return "Senza cartella (\(schedeStore.filteredSchede.count))"
        }
    }

    private func folderChip(
        filter: SchedeStore.FolderFilter,
        title: String,
        count: Int,
        color: Color,
        showFolderIcon: Bool
    ) -> some View {
        let isSelected = schedeStore.folderFilter == filter
        return Button {
            Haptics.light()
            schedeStore.folderFilter = filter
        } label: {
            HStack(spacing: 6) {
                if showFolderIcon {
                    Image(systemName: "folder.fill")
                        .font(.caption2)
                        .foregroundStyle(isSelected ? .black : color)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text("\(count)")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.black.opacity(0.18) : Color.white.opacity(0.1), in: Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? .black : .white)
            .background {
                if isSelected {
                    Capsule().fill(AppTheme.accent)
                }
            }
            .modifier(SchedeChipGlassModifier(isSelected: isSelected))
        }
        .buttonStyle(.plain)
    }

    private func schedaRow(index: Int, scheda: Scheda) -> some View {
        let isActive = homeStore.activeCheckpoint?.schedaId == scheda.idScheda
        let showFolderTag = schedeStore.folderFilter == .all
        let folderName = showFolderTag ? schedeStore.folderName(for: scheda.idScheda) : nil

        return HStack(spacing: 12) {
            Button {
                Haptics.light()
                previewScheda = scheda
            } label: {
                HStack(spacing: 12) {
                    if isShowingFolderOrder {
                        Text("#\(index + 1)")
                            .font(.caption.monospacedDigit().weight(.black))
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: 36, height: 36)
                            .background(AppTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.accent.opacity(0.15))
                                .frame(width: 44, height: 44)
                            Image(systemName: "dumbbell.fill")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(scheda.nome)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .lineLimit(1)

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
                                .padding(.vertical, 2)
                                .background(AppTheme.accent.opacity(0.15), in: Capsule())
                            }
                        }

                        HStack(spacing: 6) {
                            Text("\(scheda.exercises.count) esercizi")
                            if let folderName {
                                Text("·")
                                Label(folderName, systemImage: "folder.fill")
                                    .labelStyle(.titleAndIcon)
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

            Menu {
                schedaMenuItems(scheda)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AppTheme.subtleText)
                    .frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.06), in: Circle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Azioni per \(scheda.nome)")
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func schedaMenuItems(_ scheda: Scheda) -> some View {
        Button {
            previewScheda = scheda
        } label: {
            Label("Apri anteprima", systemImage: "eye")
        }

        Button {
            editingScheda = scheda
        } label: {
            Label("Modifica scheda", systemImage: "pencil")
        }

        Menu {
            Button {
                Task {
                    await schedeStore.moveScheda(schedaId: scheda.idScheda, to: nil, userId: userId)
                    homeStore.updateRecommendations(
                        schede: schedeStore.schede,
                        folderState: schedeStore.folderState
                    )
                }
            } label: {
                Label("Nessuna cartella", systemImage: "tray")
            }

            ForEach(schedeStore.folders) { folder in
                Button {
                    Task {
                        await schedeStore.moveScheda(schedaId: scheda.idScheda, to: folder.id, userId: userId)
                        homeStore.updateRecommendations(
                            schede: schedeStore.schede,
                            folderState: schedeStore.folderState
                        )
                    }
                } label: {
                    Label(folder.name, systemImage: "folder")
                }
            }
        } label: {
            Label("Sposta in cartella", systemImage: "folder")
        }

        Button {
            Task {
                await schedeStore.duplicateScheda(scheda, userId: userId, syncManager: syncManager)
                homeStore.updateRecommendations(
                    schede: schedeStore.schede,
                    folderState: schedeStore.folderState
                )
            }
        } label: {
            Label("Duplica scheda", systemImage: "plus.square.on.square")
        }

        Divider()

        Button(role: .destructive) {
            schedaToDelete = scheda
        } label: {
            Label("Elimina scheda", systemImage: "trash")
        }
    }
}

private struct SchedeChipGlassModifier: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content
        } else {
            content.liquidGlassPill(interactive: false)
        }
    }
}
