import SwiftUI
import UIKit

/// Wrapper UIKit leggero che seleziona automaticamente tutto il contenuto al focus per sovrascrivere subito da tastiera.
struct AutoSelectTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .numberPad
    var textAlignment: NSTextAlignment = .center
    var font: UIFont = .monospacedDigitSystemFont(ofSize: 17, weight: .bold)
    var textColor: UIColor = .white
    var accessibilityLabelText: String? = nil
    var autoFocus: Bool = false
    var onFocusChange: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = keyboardType
        field.textAlignment = textAlignment
        field.font = font
        field.textColor = textColor
        field.tintColor = UIColor(AppTheme.accent)
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor(AppTheme.subtleText)]
        )
        field.text = text
        field.accessibilityLabel = accessibilityLabelText
        field.borderStyle = .none
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        if uiView.text != text {
            uiView.text = text
        }
        if uiView.keyboardType != keyboardType {
            uiView.keyboardType = keyboardType
        }
        if uiView.textAlignment != textAlignment {
            uiView.textAlignment = textAlignment
        }
        if uiView.accessibilityLabel != accessibilityLabelText {
            uiView.accessibilityLabel = accessibilityLabelText
        }
        if autoFocus && !context.coordinator.didAutoFocus {
            context.coordinator.didAutoFocus = true
            DispatchQueue.main.async {
                uiView.becomeFirstResponder()
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AutoSelectTextField
        var didAutoFocus = false

        init(_ parent: AutoSelectTextField) {
            self.parent = parent
        }

        @objc func editingChanged(_ textField: UITextField) {
            parent.text = textField.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            parent.onFocusChange(true)
            DispatchQueue.main.async {
                textField.selectAll(nil)
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            parent.onFocusChange(false)
        }
    }
}

/// Riga input numerico puro da tastiera (ZERO Stepper, ZERO pulsanti +/-), con bordo arancione al focus e selezione automatica.
struct NumericInputRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String? = nil

    @State private var text: String = ""
    @State private var isFocused: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            AutoSelectTextField(
                placeholder: "\(range.lowerBound)",
                text: $text,
                keyboardType: .numberPad,
                textAlignment: .center,
                font: .monospacedDigitSystemFont(ofSize: 17, weight: .bold),
                accessibilityLabelText: title,
                onFocusChange: { focused in
                    isFocused = focused
                    if !focused {
                        let clamped = min(range.upperBound, max(range.lowerBound, Int(text) ?? value))
                        value = clamped
                        text = "\(clamped)"
                    }
                }
            )
            .frame(width: 78, height: 34)
            .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isFocused ? AppTheme.accent : Color.clear, lineWidth: 1.5)
            )
            .onAppear {
                text = "\(value)"
            }
            .onChange(of: text) { _, newValue in
                let digits = newValue.filter(\.isNumber)
                if digits != newValue {
                    text = digits
                    return
                }
                if let parsed = Int(digits) {
                    value = min(range.upperBound, max(range.lowerBound, parsed))
                }
            }
            .onChange(of: value) { _, newValue in
                if !isFocused && text != "\(newValue)" {
                    text = "\(newValue)"
                }
            }

            if let unit, !unit.isEmpty {
                Text(unit)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Riga input durata pulita (`Min : Sec`) solo da tastiera numerica (ZERO Stepper, ZERO pulsanti +/-).
struct DurationInputRow: View {
    let title: String
    @Binding var seconds: Int
    var minSeconds: Int = 0

    @State private var minText: String = ""
    @State private var secText: String = ""
    @State private var isMinutesFocused: Bool = false
    @State private var isSecondsFocused: Bool = false

    private var isAnyFocused: Bool { isMinutesFocused || isSecondsFocused }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            HStack(spacing: 6) {
                AutoSelectTextField(
                    placeholder: "0",
                    text: $minText,
                    keyboardType: .numberPad,
                    textAlignment: .center,
                    font: .monospacedDigitSystemFont(ofSize: 17, weight: .bold),
                    accessibilityLabelText: "\(title), minuti",
                    onFocusChange: { focused in
                        isMinutesFocused = focused
                        if !focused && !isSecondsFocused {
                            applyTypedValues(clampFields: true)
                        }
                    }
                )
                .frame(width: 50, height: 34)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isMinutesFocused ? AppTheme.accent : Color.clear, lineWidth: 1.5)
                )

                Text("m")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Text(":")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(AppTheme.subtleText)

                AutoSelectTextField(
                    placeholder: "00",
                    text: $secText,
                    keyboardType: .numberPad,
                    textAlignment: .center,
                    font: .monospacedDigitSystemFont(ofSize: 17, weight: .bold),
                    accessibilityLabelText: "\(title), secondi",
                    onFocusChange: { focused in
                        isSecondsFocused = focused
                        if !focused && !isMinutesFocused {
                            applyTypedValues(clampFields: true)
                        }
                    }
                )
                .frame(width: 50, height: 34)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSecondsFocused ? AppTheme.accent : Color.clear, lineWidth: 1.5)
                )

                Text("s")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
        .padding(.vertical, 2)
        .onAppear {
            syncFromSeconds(seconds)
        }
        .onChange(of: minText) { _, newValue in
            let digits = newValue.filter(\.isNumber)
            if digits != newValue {
                minText = digits
                return
            }
            applyTypedValues()
        }
        .onChange(of: secText) { _, newValue in
            let digits = newValue.filter(\.isNumber)
            if digits != newValue {
                secText = digits
                return
            }
            applyTypedValues()
        }
        .onChange(of: seconds) { _, newValue in
            if !isAnyFocused {
                syncFromSeconds(newValue)
            }
        }
    }

    private func syncFromSeconds(_ total: Int) {
        let safe = max(minSeconds, total)
        minText = "\(safe / 60)"
        secText = String(format: "%02d", safe % 60)
    }

    private func applyTypedValues(clampFields: Bool = false) {
        let mins = max(0, min(180, Int(minText) ?? 0))
        let secs = min(59, max(0, Int(secText) ?? 0))
        let total = max(minSeconds, mins * 60 + secs)
        seconds = total
        if clampFields {
            syncFromSeconds(total)
        }
    }
}

/// Sheet compatto per impostare la pausa tra due esercizi consecutivi (solo tastiera numerica).
struct TransitionRestSheet: View {
    let fromExerciseName: String
    let toExerciseName: String
    let onSave: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftSeconds: Int

    init(
        fromExerciseName: String,
        toExerciseName: String,
        initialSeconds: Int,
        onSave: @escaping (Int) -> Void
    ) {
        self.fromExerciseName = fromExerciseName
        self.toExerciseName = toExerciseName
        self._draftSeconds = State(initialValue: max(0, initialSeconds))
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DurationInputRow(title: "Durata pausa", seconds: $draftSeconds, minSeconds: 0)
                } header: {
                    Text(
                        "Tra \"\(fromExerciseName.isEmpty ? "Esercizio" : fromExerciseName)\" e \"\(toExerciseName.isEmpty ? "Successivo" : toExerciseName)\""
                    )
                } footer: {
                    Text("Inserisci minuti e secondi da tastiera. Imposta 0m : 00s per nessuna pausa.")
                }
                .listRowBackground(AppTheme.card)

                if draftSeconds > 0 {
                    Section {
                        Button(role: .destructive) {
                            onSave(0)
                            dismiss()
                        } label: {
                            Label("Rimuovi pausa", systemImage: "trash")
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .listRowBackground(AppTheme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Pausa tra esercizi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Applica") {
                        onSave(max(0, draftSeconds))
                        dismiss()
                    }
                    .bold()
                    .foregroundStyle(AppTheme.accent)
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
