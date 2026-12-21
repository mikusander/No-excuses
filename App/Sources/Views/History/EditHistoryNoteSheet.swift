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

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 14) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.subtleText)

                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(.white)
                        .padding(12)
                        .frame(minHeight: 180)
                        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                        )

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.red)
                    }

                    Spacer()
                }
                .padding(16)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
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
            }
        }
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
