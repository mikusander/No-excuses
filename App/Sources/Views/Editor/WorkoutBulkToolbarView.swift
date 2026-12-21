import SwiftUI

/// Toolbar rapida collassabile per uniformare recupero o serie su tutti gli esercizi della scheda
/// (equivalente nativo iOS di `WorkoutBulkToolbar.tsx`). Nessun pulsante `-`/`+`: solo preset e tastiera.
struct WorkoutBulkToolbarView: View {
    let exercises: [Exercise]
    let onApplyGlobalRest: (Int) -> Void
    let onApplyGlobalSets: (Int) -> Void

    @State private var isExpanded = false
    @State private var customRestInput = ""
    @State private var customSetsInput = ""
    @State private var feedbackMessage: String?
    @State private var feedbackTask: Task<Void, Never>?

    private let restPresets = [45, 60, 90, 120, 180]
    private let setsPresets = [3, 4, 5]

    private var commonRestSeconds: Int? {
        guard let first = exercises.first else { return nil }
        return exercises.allSatisfy { $0.restSeconds == first.restSeconds } ? first.restSeconds : nil
    }

    private var commonSetsCount: Int? {
        let applicable = exercises.filter { $0.type != .pyramid }
        guard let first = applicable.first else { return nil }
        return applicable.allSatisfy { $0.sets == first.sets } ? first.sets : nil
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 14) {
                if let feedbackMessage {
                    Label(feedbackMessage, systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Sezione Recupero Globale
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Recupero globale", systemImage: "clock")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                        Spacer()
                        if let commonRestSeconds {
                            Text("Attuale: \(formatDuration(commonRestSeconds))")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(restPresets, id: \.self) { seconds in
                                let isActive = commonRestSeconds == seconds
                                Button {
                                    applyRest(seconds)
                                } label: {
                                    Text("\(seconds)s")
                                        .font(.caption.monospacedDigit().weight(.bold))
                                        .foregroundStyle(isActive ? .black : .white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(
                                            isActive ? AppTheme.accent : AppTheme.secondarySurface,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        TextField("Altro (sec)", text: $customRestInput)
                            .keyboardType(.numberPad)
                            .foregroundStyle(.white)
                            .font(.caption.monospacedDigit())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                            )

                        Button {
                            guard let secs = Int(customRestInput.trimmingCharacters(in: .whitespaces)), secs >= 0 else {
                                return
                            }
                            applyRest(min(3600, secs))
                            customRestInput = ""
                        } label: {
                            Text("Applica")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(Int(customRestInput.trimmingCharacters(in: .whitespaces)) == nil)
                    }
                }

                Divider().overlay(AppTheme.cardBorder)

                // Sezione Uniforma Serie
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Uniforma serie", systemImage: "square.stack.3d.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                        Spacer()
                        if let commonSetsCount {
                            Text("Attuale: \(commonSetsCount) serie")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(setsPresets, id: \.self) { sets in
                            let isActive = commonSetsCount == sets
                            Button {
                                applySets(sets)
                            } label: {
                                Text("\(sets) serie")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(isActive ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        isActive ? AppTheme.accent : AppTheme.secondarySurface,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 8) {
                        TextField("Altro (serie)", text: $customSetsInput)
                            .keyboardType(.numberPad)
                            .foregroundStyle(.white)
                            .font(.caption.monospacedDigit())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                            )

                        Button {
                            guard let s = Int(customSetsInput.trimmingCharacters(in: .whitespaces)), s >= 1 else {
                                return
                            }
                            applySets(min(50, s))
                            customSetsInput = ""
                        } label: {
                            Text("Applica")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled((Int(customSetsInput.trimmingCharacters(in: .whitespaces)) ?? 0) < 1)
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Label("Azioni rapide su tutta la scheda", systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accentLight)
        }
        .tint(AppTheme.accent)
        .onDisappear {
            feedbackTask?.cancel()
        }
    }

    private func applyRest(_ seconds: Int) {
        Haptics.light()
        onApplyGlobalRest(seconds)
        showFeedback("Recupero impostato a \(formatDuration(seconds)) su \(exercises.count) esercizi.")
    }

    private func applySets(_ sets: Int) {
        Haptics.light()
        onApplyGlobalSets(sets)
        showFeedback("\(sets) serie applicate agli esercizi.")
    }

    private func showFeedback(_ message: String) {
        feedbackTask?.cancel()
        feedbackMessage = message
        feedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled {
                feedbackMessage = nil
            }
        }
    }
}
