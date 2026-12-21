import SwiftUI

/// Sheet per spostare più schede esistenti in una cartella in un'unica operazione.
struct MoveSchedeToFolderSheet: View {
    let userId: String
    let targetFolder: WorkoutFolder
    let candidateSchede: [Scheda]
    let onMoved: () -> Void

    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIds: Set<Int> = []
    @State private var isMoving = false

    private var allSelected: Bool {
        !candidateSchede.isEmpty && selectedIds.count == candidateSchede.count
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
                } else {
                    List {
                        Section {
                            ForEach(candidateSchede) { scheda in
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(isMoving)
                }
                if !candidateSchede.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(allSelected ? "Deseleziona" : "Seleziona tutte") {
                            Haptics.light()
                            if allSelected {
                                selectedIds.removeAll()
                            } else {
                                selectedIds = Set(candidateSchede.map(\.idScheda))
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
                        .frame(height: 36)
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

/// Sheet riutilizzabile per creare una cartella con selezione del colore.
struct CreateFolderSheet: View {
    let onCreate: (_ name: String, _ colorHex: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var selectedColorHex: String = AppTheme.folderColorPalette[0].hex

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
                                    let isSelected = selectedColorHex == item.hex
                                    Button {
                                        Haptics.light()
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
                                    .buttonStyle(.plain)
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
            .navigationTitle("Nuova Cartella")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crea") {
                        guard !trimmedName.isEmpty else { return }
                        onCreate(trimmedName, selectedColorHex)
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
