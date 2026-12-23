import SwiftUI

/// Sheet compatto riutilizzabile per modificare rapidamente il carico (kg) al volo.
struct QuickWeightEditSheet: View {
    let exerciseName: String
    let showTemplateToggle: Binding<Bool>?
    let onSave: (Double?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var weightText: String
    @State private var isFieldFocused: Bool = false

    init(
        exerciseName: String,
        initialWeightKg: Double?,
        showTemplateToggle: Binding<Bool>? = nil,
        onSave: @escaping (Double?) -> Void
    ) {
        self.exerciseName = exerciseName
        self.showTemplateToggle = showTemplateToggle
        self.onSave = onSave
        self._weightText = State(initialValue: Self.formatWeightInput(initialWeightKg))
    }

    static func formatWeightInput(_ weight: Double?) -> String {
        guard let weight, weight.isFinite, weight > 0 else { return "" }
        return String(format: "%g", weight).replacingOccurrences(of: ".", with: ",")
    }

    static func parseWeight(_ raw: String) -> Double? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty,
            let value = Double(normalized),
            value.isFinite,
            value > 0,
            value < 1_000_000
        else {
            return nil
        }
        return (value * 100).rounded() / 100
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(spacing: 16) {
                    Text(exerciseName.isEmpty ? "Carico esercizio" : exerciseName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    HStack(spacing: 10) {
                        AutoSelectTextField(
                            placeholder: "Corpo libero",
                            text: $weightText,
                            keyboardType: .decimalPad,
                            textAlignment: .center,
                            font: .monospacedDigitSystemFont(ofSize: 28, weight: .black),
                            accessibilityLabelText: "Carico in chilogrammi",
                            autoFocus: true,
                            onFocusChange: { isFieldFocused = $0 }
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)

                        Text("kg")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                            .padding(.trailing, 8)
                    }
                    .padding(.horizontal, 12)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isFieldFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isFieldFocused ? 1.5 : 0.75)
                    )

                    if let showTemplateToggle {
                        Toggle("Aggiorna anche la scheda salvata", isOn: showTemplateToggle)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white)
                            .tint(AppTheme.accent)
                            .padding(.horizontal, 4)
                    }

                    HStack(spacing: 10) {
                        Button {
                            Haptics.light()
                            onSave(nil)
                            dismiss()
                        } label: {
                            Text("Corpo libero")
                                .font(.subheadline.weight(.semibold))
                                .frame(minHeight: 36)
                                .padding(.horizontal, 6)
                        }
                        .appleSecondaryButtonStyle()

                        Button {
                            Haptics.success()
                            onSave(Self.parseWeight(weightText))
                            dismiss()
                        } label: {
                            Text("Applica")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 36)
                        }
                        .applePrimaryButtonStyle()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .navigationTitle("Modifica Carico")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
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
        .presentationDetents([.height(showTemplateToggle != nil ? 330 : 290), .medium])
    }
}
