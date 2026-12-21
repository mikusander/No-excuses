import SwiftUI

/// Riga input numerico puro da tastiera (ZERO Stepper, ZERO pulsanti +/-).
struct NumericInputRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String? = nil

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            TextField("\(range.lowerBound)", text: $text)
                .keyboardType(.numberPad)
                .focused($isFocused)
                .accessibilityLabel(title)
                .multilineTextAlignment(.center)
                .font(.body.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 78)
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                .onChange(of: isFocused) { _, focused in
                    if !focused {
                        let clamped = min(range.upperBound, max(range.lowerBound, Int(text) ?? value))
                        value = clamped
                        text = "\(clamped)"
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
    @FocusState private var focusedField: Field?

    private enum Field {
        case minutes
        case seconds
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            HStack(spacing: 6) {
                TextField("0", text: $minText)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .minutes)
                    .accessibilityLabel("\(title), minuti")
                    .multilineTextAlignment(.center)
                    .font(.body.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 50)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("m")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Text(":")
                    .font(.subheadline.weight(.black))
                    .foregroundStyle(AppTheme.subtleText)
                TextField("00", text: $secText)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: .seconds)
                    .accessibilityLabel("\(title), secondi")
                    .multilineTextAlignment(.center)
                    .font(.body.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 50)
                    .padding(.vertical, 6)
                    .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        .onChange(of: focusedField) { _, field in
            if field == nil {
                applyTypedValues(clampFields: true)
            }
        }
        .onChange(of: seconds) { _, newValue in
            if focusedField == nil {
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
