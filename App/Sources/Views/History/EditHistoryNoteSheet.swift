import SwiftUI

// MARK: - Editor Note Post-Sessione

enum NoteEditorTarget: Identifiable {
    case general(initialText: String)
    case exercise(index: Int, exerciseName: String, initialText: String)

    var id: String {
        switch self {
        case .general: return "general"
        case .exercise(let index, _, _): return "exercise-\(index)"
        }
    }

    var title: String {
        switch self {
        case .general: return "Note Scheda"
        case .exercise: return "Nota Esercizio"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "Aggiungi sensazioni, fatica o dettagli generali sulla sessione."
        case .exercise(let index, let name, _): return "\(index + 1). \(name)"
        }
    }

    var initialText: String {
        switch self {
        case .general(let initialText): return initialText
        case .exercise(_, _, let initialText): return initialText
        }
    }
}

struct EditHistoryNoteSheet: View {
    let title: String
    let subtitle: String
    let onSave: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isEditorFocused: Bool
    @State private var text: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        title: String,
        subtitle: String,
        initialText: String,
        onSave: @escaping (String) async throws -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self._text = State(initialValue: initialText)
        self.onSave = onSave
    }

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 10) {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.subtleText)
                        Spacer(minLength: 8)
                        if hasText {
                            Button("Svuota") {
                                Haptics.light()
                                text = ""
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text)
                            .scrollContentBackground(.hidden)
                            .foregroundStyle(.white)
                            .focused($isEditorFocused)
                            .padding(12)

                        if text.isEmpty {
                            Text("Scrivi una nota...")
                                .font(.body)
                                .foregroundStyle(AppTheme.subtleText.opacity(0.65))
                                .padding(.horizontal, 17)
                                .padding(.vertical, 20)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(minHeight: 160, maxHeight: .infinity)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isEditorFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isEditorFocused ? 1.5 : 1)
                    )

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.red)
                    }
                }
                .padding(16)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    isEditorFocused = true
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await submit() }
                    } label: {
                        if isSaving {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Salva").bold()
                        }
                    }
                    .disabled(isSaving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        isEditorFocused = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func submit() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await onSave(text)
            dismiss()
        } catch {
            Haptics.error()
            errorMessage = "Salvataggio fallito: \(error.localizedDescription)"
        }
    }
}
