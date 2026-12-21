import PhotosUI
import SwiftUI
import UIKit

struct SmartImportSheet: View {
    let userId: String
    @State private var dictation = WorkoutVoiceCommandManager()
    @State private var editing: Exercise?
    @State private var changedIDs: Set<String> = []
    @State private var remember = false
    @Environment(SchedeStore.self) private var schedeStore
    let hasExistingExercises: Bool
    let onImport: (_ suggestedTitle: String?, _ exercises: [Exercise], _ replaceExisting: Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var inputText: String = ""
    @State private var excludedIds: Set<String> = []
    @State private var replaceExisting: Bool = false
    @State private var isProcessingOCR: Bool = false
    @State private var ocrError: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isCameraPresented: Bool = false
    @State private var showUnparsedDetails: Bool = false

    @State private var parsedResult = SmartParseResult(exercises: [], unparsedLines: [])
    @State private var parsedText = ""

    private var selectedExercises: [Exercise] {
        guard parsedText == inputText else { return [] }
        return parsedResult.selected(excluding: excludedIds)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        sourceActionsBar.disabled(isProcessingOCR || dictation.isListening)
                        if let error = dictation.errorMessage {
                            Text(error).font(.footnote).foregroundStyle(.orange)
                        }

                        if isProcessingOCR {
                            HStack(spacing: 12) {
                                ProgressView()
                                    .tint(AppTheme.accent)
                                Text("Lettura testo con Vision AI...")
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
                                .foregroundStyle(.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        textInputSection

                        livePreviewSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }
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
                        excludedIds.removeAll()
                        ocrError = nil
                    }
                    .foregroundStyle(AppTheme.accentLight)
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
                        onImport(parsedResult.suggestedTitle, toImport, replaceExisting)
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
                        .frame(height: 36)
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
                    exercise: exercise, isNew: false,
                    suggestionsProvider: {
                        schedeStore.exerciseHistorySuggestions(matching: $0)
                    }
                ) { updated in
                    guard let i = parsedResult.exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
                    parsedResult.exercises[i] = updated
                    changedIDs.insert(updated.id)
                }
            }
            .task(id: inputText) {
                let text = inputText
                guard text != parsedText else { return }
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                let account = userId
                let result = await Task.detached(priority: .userInitiated) {
                    SmartWorkoutParser.parse(text, corrections: ImportCorrections.load(account))
                }.value
                guard !Task.isCancelled, text == inputText else { return }
                changedIDs.removeAll()
                parsedResult = result
                parsedText = text
                excludedIds.removeAll()
            }
            .onChange(of: selectedPhotoItem) { _, item in
                guard let item else { return }
                Task { await handlePhotoPickerItem(item) }
            }
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraImagePicker { image in
                    Task { await runOCR(on: image) }
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - Barra Sorgenti

    private var sourceActionsBar: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.light()
                if let pasted = UIPasteboard.general.string, !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    inputText = pasted
                    excludedIds.removeAll()
                    ocrError = nil
                } else {
                    ocrError = "Appunti vuoti: copia prima il testo di una scheda."
                }
            } label: {
                sourceTile(icon: "doc.on.clipboard", title: "Incolla")
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                sourceTile(icon: "photo.on.rectangle", title: "Libreria")
            }
            .buttonStyle(.plain)

            Button {
                Haptics.light()
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    isCameraPresented = true
                } else {
                    ocrError = "Fotocamera non disponibile su questo dispositivo. Usa la Libreria foto."
                }
            } label: {
                sourceTile(icon: "camera.viewfinder", title: "Scansiona")
            }
            .buttonStyle(.plain)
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
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .fitnessCard(cornerRadius: 16)
    }

    // MARK: - Editor Testo

    private var textInputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Testo Scheda")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    if dictation.isListening {
                        dictation.stopListening()
                    } else {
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
                } label: {
                    Label(dictation.isListening ? "Ferma" : "Detta", systemImage: dictation.isListening ? "stop.fill" : "mic.fill")
                        .font(.subheadline)
                }.disabled(isProcessingOCR)
                if !inputText.isEmpty && !dictation.isListening {
                    Button("Svuota") {
                        inputText = ""
                        excludedIds.removeAll()
                        ocrError = nil
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                }
            }

            TextEditor(text: $inputText).disabled(dictation.isListening)
                .scrollContentBackground(.hidden)
                .foregroundStyle(.white)
                .font(.subheadline)
                .padding(10)
                .frame(minHeight: 140)
                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                )

            Text("Puoi modificare il testo prima di importare. Supporta reps, isometria, cardio, superset, circuiti, piramidali ed EMOM.")
                .font(.caption2)
                .foregroundStyle(AppTheme.subtleText)
        }
    }

    // MARK: - Anteprima Live

    private var livePreviewSection: some View {
        let result = parsedResult
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Anteprima (\(selectedExercises.count))")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if let title = result.suggestedTitle {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                        .lineLimit(1)
                }
            }

            if parsedText != inputText {
                ProgressView("Analisi in corso…")
            } else if result.exercises.isEmpty {
                Text("Incolla una scheda, scatta una foto o tocca \"Esempio\" per vedere l'anteprima automatica.")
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
                                .foregroundStyle(isExcluded ? .green : AppTheme.subtleText)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isExcluded ? "Includi \(ex.name)" : "Escludi \(ex.name)")
                    }
                    .padding(12)
                    .fitnessCard(cornerRadius: 16)
                    .opacity(isExcluded ? 0.6 : 1)
                }
            }

            if !result.unparsedLines.isEmpty {
                DisclosureGroup(
                    "\(result.unparsedLines.count) \(result.unparsedLines.count == 1 ? "riga ignorata" : "righe ignorate")",
                    isExpanded: $showUnparsedDetails
                ) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(result.unparsedLines.enumerated()), id: \.offset) { _, line in
                            Text("• \(line)")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.subtleText)
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(12)
                .fitnessCard(cornerRadius: 14)
            }
        }
    }

    // MARK: - OCR Helpers

    private func handlePhotoPickerItem(_ item: PhotosPickerItem) async {
        isProcessingOCR = true
        defer {
            selectedPhotoItem = nil
            isProcessingOCR = false
        }
        ocrError = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                ocrError = "Impossibile caricare l'immagine selezionata."
                return
            }
            inputText = try await WorkoutOCRService.recognizeText(data: data)
            excludedIds.removeAll()
            Haptics.success()
        } catch {
            ocrError = "Errore apertura immagine: \(error.localizedDescription)"
        }
    }

    private func runOCR(on image: UIImage) async {
        isProcessingOCR = true
        ocrError = nil
        defer { isProcessingOCR = false }

        do {
            let recognized = try await WorkoutOCRService.recognizeText(from: image)
            inputText = recognized
            excludedIds.removeAll()
            Haptics.success()
        } catch {
            Haptics.error()
            ocrError = error.localizedDescription
        }
    }
}

// MARK: - Camera Wrapper UIKit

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
