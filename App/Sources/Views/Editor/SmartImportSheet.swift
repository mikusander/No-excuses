import PhotosUI
import SwiftUI
import UIKit
import VisionKit

struct SmartImportSheet: View {
    let userId: String
    @State private var dictation = WorkoutVoiceCommandManager()
    @State private var editing: Exercise?
    @State private var changedIDs: Set<String> = []
    @State private var remember = false
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let hasExistingExercises: Bool
    let onImport: (_ suggestedTitle: String?, _ exercises: [Exercise], _ replaceExisting: Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var inputText: String = ""
    @State private var customTitle: String = ""
    @State private var didEditTitleManually = false
    @FocusState private var isTitleFocused: Bool
    @State private var excludedIds: Set<String> = []
    @State private var recoveredUnparsedLines: Set<String> = []
    @State private var recoveringLine: UnparsedLineItem?
    @State private var replaceExisting: Bool = false
    @State private var isProcessingOCR: Bool = false
    @State private var ocrProgressText: String = "Lettura testo con Vision AI..."
    @State private var ocrError: String?
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var isDocumentScannerPresented: Bool = false
    @State private var isCameraPresented: Bool = false
    @State private var showUnparsedDetails: Bool = false

    @State private var parsedResult = SmartParseResult(exercises: [], unparsedLines: [])
    @State private var parsedText = ""

    private var selectedExercises: [Exercise] {
        guard parsedText == inputText else { return [] }
        return parsedResult.selected(excluding: excludedIds)
    }

    private var remainingUnparsedLines: [String] {
        guard parsedText == inputText else { return [] }
        return parsedResult.unparsedLines.filter { !recoveredUnparsedLines.contains($0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        sourceActionsBar

                        if let error = dictation.errorMessage {
                            Label(error, systemImage: "mic.slash.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppTheme.Semantic.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    AppTheme.Semantic.warning.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }

                        if isProcessingOCR {
                            HStack(spacing: 12) {
                                ProgressView()
                                    .tint(AppTheme.accent)
                                Text(ocrProgressText)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .fitnessCard(cornerRadius: 16, borderColor: AppTheme.accent.opacity(0.4))
                        }

                        if let ocrError {
                            Label(ocrError, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(AppTheme.Semantic.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    AppTheme.Semantic.warning.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }

                        textInputSection

                        livePreviewSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 128)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Importa Scheda")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Esempio") {
                        Haptics.light()
                        inputText = SmartWorkoutParser.exampleText
                        didEditTitleManually = false
                        excludedIds.removeAll()
                        recoveredUnparsedLines.removeAll()
                        ocrError = nil
                    }
                    .foregroundStyle(AppTheme.accentLight)
                    .disabled(isProcessingOCR || dictation.isListening)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        isTitleFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if !changedIDs.isEmpty {
                        Toggle("Ricorda correzioni su questo dispositivo", isOn: $remember).font(.footnote)
                    }
                    if hasExistingExercises && !selectedExercises.isEmpty {
                        Picker("Modalità", selection: $replaceExisting) {
                            Text("Aggiungi in coda").tag(false)
                            Text("Sostituisci esercizi").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }

                    Button {
                        let toImport = selectedExercises
                        guard !toImport.isEmpty else { return }
                        Haptics.success()
                        if remember && !changedIDs.isEmpty {
                            var rules = ImportCorrections.load(userId)
                            for exercise in toImport where changedIDs.contains(exercise.id) {
                                if let key = parsedResult.sources[exercise.id] { rules[key] = exercise }
                            }
                            ImportCorrections.save(rules, userId)
                        }
                        let trimmedCustomTitle = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalTitle = trimmedCustomTitle.isEmpty ? parsedResult.suggestedTitle : trimmedCustomTitle
                        onImport(finalTitle, toImport, replaceExisting)
                        dismiss()
                    } label: {
                        Label(
                            selectedExercises.isEmpty
                                ? "Inserisci testo o scansiona foto"
                                : "Importa \(selectedExercises.count) \(selectedExercises.count == 1 ? "Esercizio" : "Esercizi")",
                            systemImage: "square.and.arrow.down.fill"
                        )
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: AppTheme.ButtonHeight.primary - 14)
                    }
                    .applePrimaryButtonStyle(tint: selectedExercises.isEmpty ? AppTheme.secondarySurface : AppTheme.accent)
                    .disabled(selectedExercises.isEmpty || isProcessingOCR || dictation.isListening)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .onDisappear {
                dictation.stopListening()
                dictation.onDictation = nil
                dictation.onNewSegment = nil
            }
            .sheet(item: $editing) { exercise in
                ExerciseEditorSheet(
                    exercise: exercise,
                    isNew: false,
                    suggestionsProvider: {
                        schedeStore.exerciseHistorySuggestions(matching: $0)
                    }
                ) { updated in
                    guard let i = parsedResult.exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
                    parsedResult.exercises[i] = updated
                    changedIDs.insert(updated.id)
                }
            }
            .sheet(item: $recoveringLine) { item in
                ExerciseEditorSheet(
                    exercise: Exercise(
                        id: UUID().uuidString,
                        type: .reps,
                        name: item.line,
                        sets: 3,
                        reps: 10,
                        restSeconds: 60
                    ),
                    isNew: true,
                    suggestionsProvider: {
                        schedeStore.exerciseHistorySuggestions(matching: $0)
                    }
                ) { created in
                    parsedResult.exercises.append(created)
                    recoveredUnparsedLines.insert(item.line)
                    Haptics.success()
                }
            }
            .task(id: inputText) {
                let text = inputText
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    didEditTitleManually = false
                    customTitle = ""
                }
                guard text != parsedText else { return }
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                let account = userId
                let result = await Task.detached(priority: .userInitiated) {
                    SmartWorkoutParser.parse(text, corrections: ImportCorrections.load(account))
                }.value
                guard !Task.isCancelled, text == inputText else { return }
                changedIDs.removeAll()
                recoveredUnparsedLines.removeAll()
                parsedResult = result
                parsedText = text
                excludedIds.removeAll()
                if !didEditTitleManually {
                    customTitle = result.suggestedTitle ?? ""
                }
            }
            .onChange(of: selectedPhotoItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await handlePhotoPickerItems(items) }
            }
            .fullScreenCover(isPresented: $isDocumentScannerPresented) {
                DocumentScannerView(
                    onScanFinished: { images in
                        Task { await runOCR(on: images) }
                    },
                    onError: { error in
                        Haptics.error()
                        ocrError = "Errore scansione documento: \(error.localizedDescription)"
                    }
                )
                .ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraImagePicker { image in
                    Task { await runOCR(on: [image]) }
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - Barra Sorgenti (4 riquadri: Incolla, Libreria, Scansiona, Detta)

    private var sourceActionsBar: some View {
        let disableNonMic = isProcessingOCR || dictation.isListening

        return HStack(spacing: 8) {
            Button {
                Haptics.light()
                if let pasted = UIPasteboard.general.string, !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    inputText = pasted
                    didEditTitleManually = false
                    excludedIds.removeAll()
                    recoveredUnparsedLines.removeAll()
                    ocrError = nil
                } else {
                    ocrError = "Appunti vuoti: copia prima il testo di una scheda."
                }
            } label: {
                sourceTile(icon: "doc.on.clipboard", title: "Incolla")
            }
            .pressScaleButtonStyle()
            .disabled(disableNonMic)
            .opacity(disableNonMic ? 0.5 : 1)

            PhotosPicker(
                selection: $selectedPhotoItems,
                maxSelectionCount: 5,
                matching: .images
            ) {
                sourceTile(icon: "photo.on.rectangle.angled", title: "Libreria")
            }
            .buttonStyle(.plain)
            .disabled(disableNonMic)
            .opacity(disableNonMic ? 0.5 : 1)

            Button {
                Haptics.light()
                if VNDocumentCameraViewController.isSupported {
                    isDocumentScannerPresented = true
                } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    isCameraPresented = true
                } else {
                    ocrError = "Scanner e fotocamera non disponibili su questo dispositivo. Usa la Libreria foto."
                }
            } label: {
                sourceTile(icon: "doc.viewfinder", title: "Scansiona")
            }
            .pressScaleButtonStyle()
            .disabled(disableNonMic)
            .opacity(disableNonMic ? 0.5 : 1)

            Button {
                Haptics.light()
                toggleDictation()
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: dictation.isListening ? "stop.fill" : "mic.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(dictation.isListening ? AppTheme.Semantic.danger : AppTheme.accent)
                        .symbolEffect(.pulse, isActive: dictation.isListening && !reduceMotion)
                    Text(dictation.isListening ? "Ferma" : "Detta")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(dictation.isListening ? AppTheme.Semantic.danger : .white)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .fitnessCard(
                    cornerRadius: 16,
                    backgroundColor: dictation.isListening ? AppTheme.Semantic.danger.opacity(0.18) : AppTheme.card,
                    borderColor: dictation.isListening ? AppTheme.Semantic.danger : AppTheme.cardBorder
                )
            }
            .pressScaleButtonStyle()
            .disabled(isProcessingOCR)
            .opacity(isProcessingOCR ? 0.5 : 1)
            .accessibilityLabel(dictation.isListening ? "Ferma dettatura vocale" : "Avvia dettatura vocale")
        }
    }

    private func sourceTile(icon: String, title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .fitnessCard(cornerRadius: 16)
    }

    private func toggleDictation() {
        if dictation.isListening {
            dictation.stopListening()
        } else {
            ocrError = nil
            var prefix = inputText
            dictation.onNewSegment = { prefix = inputText }
            dictation.onDictation = { transcript in
                inputText =
                    prefix + (prefix.isEmpty ? "" : "\n")
                    + transcript
                    .replacingOccurrences(of: "a capo", with: "\n", options: .caseInsensitive)
                    .replacingOccurrences(of: #"(?<=\d) per (?=\d)"#, with: "x", options: .regularExpression)
            }
            Task { await dictation.startListening() }
        }
    }

    // MARK: - Editor Testo

    private var textInputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Testo Scheda")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if dictation.isListening {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(AppTheme.Semantic.danger)
                            .frame(width: 7, height: 7)
                        Text("In ascolto...")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppTheme.Semantic.danger)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppTheme.Semantic.danger.opacity(0.14), in: Capsule())
                } else if !inputText.isEmpty {
                    Button("Svuota") {
                        Haptics.light()
                        inputText = ""
                        customTitle = ""
                        didEditTitleManually = false
                        excludedIds.removeAll()
                        recoveredUnparsedLines.removeAll()
                        ocrError = nil
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                }
            }

            TextEditor(text: $inputText)
                .disabled(dictation.isListening)
                .scrollContentBackground(.hidden)
                .foregroundStyle(.white)
                .font(.subheadline)
                .padding(10)
                .frame(minHeight: 140)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(dictation.isListening ? AppTheme.Semantic.danger.opacity(0.6) : AppTheme.cardBorder, lineWidth: 1)
                )

            Text(
                "Supporta fino a 5 screenshot dalla libreria o scansione fogli multi-pagina. Riconosce reps, isometria, cardio, superset, circuiti, piramidali ed EMOM."
            )
            .font(.caption2)
            .foregroundStyle(AppTheme.subtleText)
        }
    }

    // MARK: - Anteprima Live

    private var livePreviewSection: some View {
        let result = parsedResult
        let ignoredLines = remainingUnparsedLines

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Anteprima")
                    .font(.headline)
                    .foregroundStyle(.white)

                if parsedText == inputText && !result.exercises.isEmpty {
                    Text("\(selectedExercises.count) riconosciuti")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.Semantic.success)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.Semantic.success.opacity(0.16), in: Capsule())
                }

                if !ignoredLines.isEmpty {
                    Text("\(ignoredLines.count) ignorat\(ignoredLines.count == 1 ? "a" : "e")")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.Semantic.warning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.Semantic.warning.opacity(0.16), in: Capsule())
                }

                Spacer()
            }

            if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Titolo scheda")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.subtleText)
                    TextField("Titolo scheda (opzionale)", text: $customTitle)
                        .focused($isTitleFocused)
                        .textInputAutocapitalization(.words)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isTitleFocused ? AppTheme.accent : AppTheme.cardBorder, lineWidth: isTitleFocused ? 1.5 : 0.75)
                        )
                        .onChange(of: customTitle) { _, _ in
                            if isTitleFocused {
                                didEditTitleManually = true
                            }
                        }
                }
            }

            if parsedText != inputText {
                ProgressView("Analisi in corso…")
                    .tint(AppTheme.accent)
            } else if result.exercises.isEmpty {
                Text("Incolla una scheda, scansiona un foglio, detta a voce o tocca \"Esempio\" per vedere l'anteprima automatica.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .fitnessCard(cornerRadius: 18)
            } else {
                ForEach(result.exercises) { ex in
                    let isExcluded = excludedIds.contains(ex.id)
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if ex.type != .reps {
                                    Text(ex.type.badgeName)
                                        .font(.caption2.weight(.black))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(AppTheme.accent, in: Capsule())
                                }
                                Text(ex.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(isExcluded ? AppTheme.subtleText : .white)
                                    .strikethrough(isExcluded)
                                    .lineLimit(1)
                            }
                            Text(ex.summaryLine)
                                .font(.caption)
                                .foregroundStyle(AppTheme.accentLight.opacity(isExcluded ? 0.5 : 1))
                            if let w = ex.weightKg, w > 0 {
                                Text(formatWeight(w))
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                            if let subs = ex.subExercises, !subs.isEmpty {
                                Text(subs.map(\.name).joined(separator: " + "))
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.subtleText)
                                    .lineLimit(2)
                            }
                        }
                        Spacer()
                        if !isExcluded {
                            Button {
                                editing = ex
                            } label: {
                                Image(systemName: "pencil").frame(width: 44, height: 44)
                            }
                            .disabled(dictation.isListening || parsedText != inputText)
                            .accessibilityLabel("Correggi \(ex.name)")
                        }
                        Button {
                            Haptics.light()
                            if isExcluded {
                                excludedIds.remove(ex.id)
                            } else {
                                excludedIds.insert(ex.id)
                            }
                        } label: {
                            Image(systemName: isExcluded ? "plus.circle.fill" : "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(isExcluded ? AppTheme.Semantic.success : AppTheme.subtleText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isExcluded ? "Includi \(ex.name)" : "Escludi \(ex.name)")
                    }
                    .padding(12)
                    .fitnessCard(cornerRadius: 16)
                    .opacity(isExcluded ? 0.6 : 1)
                }
            }

            if !ignoredLines.isEmpty {
                DisclosureGroup(
                    "\(ignoredLines.count) \(ignoredLines.count == 1 ? "riga ignorata · tocca per aggiungere" : "righe ignorate · tocca per aggiungere")",
                    isExpanded: $showUnparsedDetails
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(ignoredLines, id: \.self) { line in
                            Button {
                                Haptics.light()
                                recoveringLine = UnparsedLineItem(line: line)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(line)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "plus.circle.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(AppTheme.accent)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(AppTheme.secondarySurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .pressScaleButtonStyle()
                            .accessibilityLabel("Aggiungi manualmente \(line)")
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.Semantic.warning)
                .padding(12)
                .fitnessCard(cornerRadius: 14)
            }
        }
    }

    // MARK: - OCR Helpers

    private func handlePhotoPickerItems(_ items: [PhotosPickerItem]) async {
        isProcessingOCR = true
        ocrProgressText = items.count > 1 ? "Caricamento \(items.count) immagini..." : "Lettura testo con Vision AI..."
        ocrError = nil
        defer {
            selectedPhotoItems = []
            isProcessingOCR = false
            ocrProgressText = "Lettura testo con Vision AI..."
        }

        var dataList: [Data] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                dataList.append(data)
            }
        }

        guard !dataList.isEmpty else {
            ocrError = "Impossibile caricare le immagini selezionate."
            return
        }

        do {
            let recognized = try await WorkoutOCRService.recognizeText(dataList: dataList) { current, total in
                ocrProgressText = total > 1 ? "Lettura pagina \(current) di \(total)..." : "Lettura testo con Vision AI..."
            }
            inputText = recognized
            didEditTitleManually = false
            excludedIds.removeAll()
            recoveredUnparsedLines.removeAll()
            Haptics.success()
        } catch {
            Haptics.error()
            ocrError = "Errore lettura OCR: \(error.localizedDescription)"
        }
    }

    private func runOCR(on images: [UIImage]) async {
        guard !images.isEmpty else { return }
        isProcessingOCR = true
        ocrProgressText = images.count > 1 ? "Lettura pagina 1 di \(images.count)..." : "Lettura testo con Vision AI..."
        ocrError = nil
        defer {
            isProcessingOCR = false
            ocrProgressText = "Lettura testo con Vision AI..."
        }

        do {
            let recognized = try await WorkoutOCRService.recognizeText(from: images) { current, total in
                ocrProgressText = total > 1 ? "Lettura pagina \(current) di \(total)..." : "Lettura testo con Vision AI..."
            }
            inputText = recognized
            didEditTitleManually = false
            excludedIds.removeAll()
            recoveredUnparsedLines.removeAll()
            Haptics.success()
        } catch {
            Haptics.error()
            ocrError = error.localizedDescription
        }
    }
}

private struct UnparsedLineItem: Identifiable {
    let id = UUID()
    let line: String
}

// MARK: - Scanner Documenti Nativo iOS (VisionKit)

private struct DocumentScannerView: UIViewControllerRepresentable {
    let onScanFinished: ([UIImage]) -> Void
    let onError: (Error) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let parent: DocumentScannerView

        init(_ parent: DocumentScannerView) {
            self.parent = parent
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            images.reserveCapacity(scan.pageCount)
            for idx in 0..<scan.pageCount {
                images.append(scan.imageOfPage(at: idx))
            }
            parent.dismiss()
            if !images.isEmpty {
                parent.onScanFinished(images)
            }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.dismiss()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            parent.dismiss()
            parent.onError(error)
        }
    }
}

// MARK: - Camera Fallback Wrapper UIKit

private struct CameraImagePicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: CameraImagePicker

        init(_ parent: CameraImagePicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

enum ImportCorrections {
    static func load(_ userID: String) -> [String: Exercise] {
        AppGroupStore.load([String: Exercise].self, fileName: "import-corrections-\(userID).json") ?? [:]
    }

    static func save(_ rules: [String: Exercise], _ userID: String) {
        _ = AppGroupStore.save(rules, fileName: "import-corrections-\(userID).json")
    }
}

struct ImportCorrectionList: View {
    let userId: String
    @State private var rules: [String: Exercise] = [:]
    @State private var confirmClear = false

    var body: some View {
        List {
            if rules.isEmpty {
                ContentUnavailableView("Nessuna correzione", systemImage: "text.badge.checkmark")
            } else {
                ForEach(rules.keys.sorted(), id: \.self) { key in
                    if let exercise = rules[key] {
                        VStack(alignment: .leading) {
                            Text(key).font(.caption).foregroundStyle(.secondary)
                            Text(exercise.name)
                            Text(exercise.summaryLine).font(.footnote)
                        }
                        .swipeActions {
                            Button("Elimina", role: .destructive) {
                                rules[key] = nil
                                ImportCorrections.save(rules, userId)
                            }
                        }
                    }
                }
                Button("Cancella tutte le correzioni", role: .destructive) { confirmClear = true }
            }
        }
        .onAppear { rules = ImportCorrections.load(userId) }
        .navigationTitle("Correzioni salvate")
        .confirmationDialog("Cancellare tutte le correzioni?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Cancella tutte", role: .destructive) {
                rules = [:]
                ImportCorrections.save(rules, userId)
            }
        }
    }
}
