import SwiftUI

struct SchedeListView: View {
    let userId: String

    @Environment(SchedeStore.self) private var schedeStore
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
    @State private var newFolderName = ""
    @State private var renamingFolder: WorkoutFolder?
    @State private var renameFolderDraft = ""
    @State private var schedaToDelete: Scheda?
    @State private var folderToDelete: WorkoutFolder?

    var body: some View {
        @Bindable var store = schedeStore

        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                List {
                    if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                        Section {
                            Button {
                                Task {
                                    await syncManager.syncAll(
                                        userId: userId,
                                        schedeStore: schedeStore,
                                        homeStore: homeStore
                                    )
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: networkMonitor.isOnline ? "arrow.triangle.2.circlepath.circle.fill" : "icloud.slash.fill")
                                        .foregroundStyle(networkMonitor.isOnline ? AppTheme.accent : .orange)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(networkMonitor.isOnline ? "Modifiche in attesa di sync" : "Modalità Offline")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text(syncManager.totalPendingCount > 0
                                             ? "\(syncManager.totalPendingCount) elementi da sincronizzare"
                                             : "Le modifiche verranno inviate al ritorno online.")
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.subtleText)
                                    }
                                    Spacer()
                                    if syncManager.isSyncing {
                                        ProgressView().controlSize(.small).tint(AppTheme.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.orange.opacity(0.12))
                        }
                    }

                    // Filtro Cartelle
                    if !schedeStore.folders.isEmpty || schedeStore.selectedFolderId != nil {
                        Section("Cartelle") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    folderChip(
                                        id: nil,
                                        title: "Tutte",
                                        count: schedeStore.schede.count,
                                        color: AppTheme.accent
                                    )
                                    ForEach(schedeStore.folders) { folder in
                                        folderChip(
                                            id: folder.id,
                                            title: folder.name,
                                            count: schedeStore.schedaCount(in: folder.id),
                                            color: Color(hexString: folder.color)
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
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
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
                                        : "Non ci sono schede in questa vista."
                                )
                            )
                            .listRowBackground(Color.clear)
                        } else {
                            ForEach(schedeStore.filteredSchede) { scheda in
                                Button {
                                    Haptics.light()
                                    previewScheda = scheda
                                } label: {
                                    schedaRow(scheda)
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(AppTheme.card)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        schedaToDelete = scheda
                                    } label: {
                                        Label("Elimina", systemImage: "trash")
                                    }
                                    Button {
                                        Task {
                                            await schedeStore.duplicateScheda(scheda, userId: userId)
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
                                            await schedeStore.duplicateScheda(scheda, userId: userId)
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
                        }
                    } header: {
                        HStack {
                            Text(selectedSectionTitle)
                            Spacer()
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
                .scrollContentBackground(.hidden)
                .refreshable {
                    await syncManager.syncAll(
                        userId: userId,
                        schedeStore: schedeStore,
                        homeStore: homeStore
                    )
                }
            }
            .navigationTitle("Schede")
            .searchable(text: $store.searchText, prompt: "Cerca scheda o esercizio")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        newFolderName = ""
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
            .sheet(isPresented: $isCreateSchedaPresented, onDismiss: {
                importedNameForEditor = nil
                importedExercisesForEditor = nil
            }) {
                WorkoutEditorView(
                    userId: userId,
                    initialFolderId: schedeStore.selectedFolderId,
                    initialImportedName: importedNameForEditor,
                    initialImportedExercises: importedExercisesForEditor
                )
            }
            .sheet(isPresented: $isSmartImportPresented) {
                SmartImportSheet(hasExistingExercises: false) { suggestedTitle, imported, _ in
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
            .alert("Nuova Cartella", isPresented: $isCreateFolderPresented) {
                TextField("Nome cartella", text: $newFolderName)
                Button("Annulla", role: .cancel) {}
                Button("Crea") {
                    Task {
                        await schedeStore.createFolder(name: newFolderName, userId: userId)
                        homeStore.updateRecommendations(
                            schede: schedeStore.schede,
                            folderState: schedeStore.folderState
                        )
                    }
                }
            } message: {
                Text("Organizza le tue schede in cartelle sincronizzate su tutti i dispositivi.")
            }
            .alert("Rinomina Cartella", isPresented: Binding(
                get: { renamingFolder != nil },
                set: { if !$0 { renamingFolder = nil } }
            )) {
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

    private var selectedSectionTitle: String {
        if let id = schedeStore.selectedFolderId,
           let folder = schedeStore.folders.first(where: { $0.id == id }) {
            return folder.name
        }
        return "Tutte le schede (\(schedeStore.filteredSchede.count))"
    }

    private func folderChip(id: String?, title: String, count: Int, color: Color) -> some View {
        let isSelected = schedeStore.selectedFolderId == id
        return Button {
            Haptics.light()
            schedeStore.selectedFolderId = id
        } label: {
            HStack(spacing: 6) {
                if id != nil {
                    Image(systemName: "folder.fill")
                        .font(.caption)
                        .foregroundStyle(isSelected ? .black : color)
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text("\(count)")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.black.opacity(0.2) : Color.white.opacity(0.1), in: Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(isSelected ? AppTheme.accent : AppTheme.card)
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : AppTheme.cardBorder, lineWidth: 1)
            )
            .foregroundStyle(isSelected ? .black : .white)
        }
        .buttonStyle(.plain)
    }

    private func schedaRow(_ scheda: Scheda) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.accent.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "dumbbell.fill")
                    .foregroundStyle(AppTheme.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(scheda.nome)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(scheda.exercises.count) esercizi")
                    if let folderName = schedeStore.folderName(for: scheda.idScheda) {
                        Text("·")
                        Label(folderName, systemImage: "folder.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(AppTheme.accentLight)
                    }
                }
                .font(.caption)
                .foregroundStyle(AppTheme.subtleText)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.subtleText)
        }
        .padding(.vertical, 4)
    }
}
