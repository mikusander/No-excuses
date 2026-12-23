import SwiftUI

/// Sheet per spostare più schede esistenti in una cartella in un'unica operazione, con ricerca live.
struct MoveSchedeToFolderSheet: View {
    let userId: String
    let targetFolder: WorkoutFolder
    let candidateSchede: [Scheda]
    let onMoved: () -> Void

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIds: Set<Int> = []
    @State private var searchText: String = ""
    @State private var isMoving = false

    private var filteredCandidates: [Scheda] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return candidateSchede }
        return candidateSchede.filter { scheda in
            if scheda.nome.lowercased().contains(query) { return true }
            return scheda.exercises.contains { ex in
                if ex.name.lowercased().contains(query) { return true }
                return ex.subExercises?.contains { $0.name.lowercased().contains(query) } ?? false
            }
        }
    }

    private var allVisibleSelected: Bool {
        !filteredCandidates.isEmpty && filteredCandidates.allSatisfy { selectedIds.contains($0.idScheda) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                if candidateSchede.isEmpty {
                    ContentUnavailableView(
                        "Nessuna scheda disponibile",
                        systemImage: "folder.badge.minus",
                        description: Text("Tutte le tue schede sono già in \"\(targetFolder.name)\".")
                    )
                } else if filteredCandidates.isEmpty {
                    ContentUnavailableView(
                        "Nessun risultato",
                        systemImage: "magnifyingglass",
                        description: Text("Nessuna scheda corrisponde a \"\(searchText)\".")
                    )
                } else {
                    List {
                        Section {
                            ForEach(filteredCandidates) { scheda in
                                let isSelected = selectedIds.contains(scheda.idScheda)
                                let currentFolder = schedeStore.folderName(for: scheda.idScheda)

                                Button {
                                    Haptics.light()
                                    if isSelected {
                                        selectedIds.remove(scheda.idScheda)
                                    } else {
                                        selectedIds.insert(scheda.idScheda)
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(isSelected ? AppTheme.accent : AppTheme.subtleText)

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(scheda.nome)
                                                .font(.headline)
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            HStack(spacing: 6) {
                                                Text("\(scheda.exercises.count) esercizi")
                                                if let currentFolder {
                                                    Text("·")
                                                    Label(currentFolder, systemImage: "folder.fill")
                                                        .foregroundStyle(AppTheme.accentLight)
                                                }
                                            }
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.subtleText)
                                        }

                                        Spacer()
                                    }
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(isSelected ? AppTheme.accent.opacity(0.12) : AppTheme.card)
                            }
                        } header: {
                            Text("Seleziona le schede da spostare in \"\(targetFolder.name)\"")
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Sposta in Cartella")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Cerca scheda o esercizio")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(isMoving)
                }
                if !filteredCandidates.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(allVisibleSelected ? "Deseleziona" : "Seleziona tutte") {
                            Haptics.light()
                            let visibleIds = Set(filteredCandidates.map(\.idScheda))
                            if allVisibleSelected {
                                selectedIds.subtract(visibleIds)
                            } else {
                                selectedIds.formUnion(visibleIds)
                            }
                        }
                        .foregroundStyle(AppTheme.accent)
                        .disabled(isMoving)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !candidateSchede.isEmpty {
                    Button {
                        Task { await confirmMove() }
                    } label: {
                        HStack(spacing: 8) {
                            if isMoving {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "folder.fill.badge.plus")
                            }
                            Text(
                                selectedIds.isEmpty
                                    ? "Seleziona almeno una scheda"
                                    : "Sposta \(selectedIds.count) \(selectedIds.count == 1 ? "scheda" : "schede")"
                            )
                            .font(.headline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                    }
                    .applePrimaryButtonStyle(tint: selectedIds.isEmpty ? AppTheme.secondarySurface : AppTheme.accent)
                    .disabled(selectedIds.isEmpty || isMoving)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func confirmMove() async {
        guard !selectedIds.isEmpty, !isMoving else { return }
        isMoving = true
        defer { isMoving = false }
        await schedeStore.moveSchede(
            schedaIds: Array(selectedIds),
            to: targetFolder.id,
            userId: userId
        )
        homeStore.updateRecommendations(
            schede: schedeStore.schede,
            folderState: schedeStore.folderState
        )
        onMoved()
        dismiss()
    }
}

/// Alias retrocompatibile per i call-site esistenti.
typealias CreateFolderSheet = FolderEditorSheet

/// Sheet riutilizzabile per creare o modificare (nome e colore) una cartella.
struct FolderEditorSheet: View {
    let existingFolder: WorkoutFolder?
    let onSave: (_ name: String, _ colorHex: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var selectedColorHex: String

    init(
        existingFolder: WorkoutFolder? = nil,
        onSave: @escaping (_ name: String, _ colorHex: String) -> Void
    ) {
        self.existingFolder = existingFolder
        self.onSave = onSave
        self._name = State(initialValue: existingFolder?.name ?? "")
        self._selectedColorHex = State(initialValue: existingFolder?.color ?? AppTheme.folderColorPalette[0].hex)
    }

    init(onCreate: @escaping (_ name: String, _ colorHex: String) -> Void) {
        self.init(existingFolder: nil, onSave: onCreate)
    }

    private var isEditMode: Bool { existingFolder != nil }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Nome cartella")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.subtleText)
                            TextField("Es. Push Pull Legs", text: $name)
                                .textInputAutocapitalization(.words)
                                .foregroundStyle(.white)
                                .padding(14)
                                .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                                )
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Colore")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.subtleText)

                            LazyVGrid(
                                columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6),
                                spacing: 12
                            ) {
                                ForEach(AppTheme.folderColorPalette, id: \.hex) { item in
                                    let isSelected = selectedColorHex.caseInsensitiveCompare(item.hex) == .orderedSame
                                    Button {
                                        Haptics.selection()
                                        selectedColorHex = item.hex
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(Color(hexString: item.hex))
                                                .frame(width: 40, height: 40)
                                            if isSelected {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.weight(.black))
                                                    .foregroundStyle(.black)
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: 2.5)
                                                    .frame(width: 46, height: 46)
                                            }
                                        }
                                        .frame(width: 48, height: 48)
                                    }
                                    .pressScaleButtonStyle()
                                    .accessibilityLabel(item.name)
                                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                                }
                            }
                        }

                        Text("Le cartelle vengono sincronizzate automaticamente su tutti i tuoi dispositivi.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(isEditMode ? "Modifica Cartella" : "Nuova Cartella")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditMode ? "Salva" : "Crea") {
                        guard !trimmedName.isEmpty else { return }
                        onSave(trimmedName, selectedColorHex)
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(trimmedName.isEmpty ? AppTheme.subtleText : AppTheme.accent)
                    .disabled(trimmedName.isEmpty)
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
        .presentationDetents([.medium])
    }
}
