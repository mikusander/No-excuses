import AVFoundation
import Foundation
import Observation
import Speech

enum WorkoutVoiceCommand: String, Sendable {
    case completePrimary
    case skipRest
    case addRestTime
    case nextExercise
    case previousExercise
    case toggleTimer

    var displayLabel: String {
        switch self {
        case .completePrimary: return "Fatto / Avanti"
        case .skipRest: return "Salta Recupero"
        case .addRestTime: return "+15s Recupero"
        case .nextExercise: return "Esercizio Successivo"
        case .previousExercise: return "Esercizio Precedente"
        case .toggleTimer: return "Pausa / Avvia Timer"
        }
    }
}

/// Riconoscimento comandi vocali hands-free in italiano (`Speech` + `AVAudioEngine`).
@MainActor
@Observable
final class WorkoutVoiceCommandManager {
    var isListening: Bool = false
    var lastRecognizedCommand: String?
    var lastTranscriptSnippet: String = ""
    var errorMessage: String?

    @ObservationIgnored
    var onCommand: ((WorkoutVoiceCommand) -> Void)?

    @ObservationIgnored
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "it-IT"))
    @ObservationIgnored
    private let audioEngine = AVAudioEngine()
    @ObservationIgnored
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored
    private var recognitionTask: SFSpeechRecognitionTask?
    @ObservationIgnored
    private var restartTask: Task<Void, Never>?
    @ObservationIgnored
    private var clearBadgeTask: Task<Void, Never>?

    @ObservationIgnored
    private var lastProcessedCharCount: Int = 0
    @ObservationIgnored
    private var lastCommandTimestamp: Date = .distantPast
    @ObservationIgnored
    private var shouldKeepListening: Bool = false

    func toggleListening() {
        if isListening {
            stopListening()
        } else {
            Task { await startListening() }
        }
    }

    func startListening() async {
        errorMessage = nil
        shouldKeepListening = true

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorMessage = "Riconoscimento vocale italiano non disponibile."
            shouldKeepListening = false
            return
        }

        let speechStatus = await requestSpeechAuthorization()
        guard speechStatus == .authorized else {
            errorMessage = "Autorizza il riconoscimento vocale nelle Impostazioni iPhone."
            shouldKeepListening = false
            return
        }

        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard micAllowed else {
            errorMessage = "Autorizza l'uso del microfono nelle Impostazioni iPhone."
            shouldKeepListening = false
            return
        }

        guard shouldKeepListening else { return }
        startRecognitionSession(with: recognizer)
    }

    func stopListening() {
        shouldKeepListening = false
        restartTask?.cancel()
        restartTask = nil
        teardownEngine()
        isListening = false
        WorkoutAudioManager.shared.isVoiceRecognitionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Gestione Sessione Audio

    private func startRecognitionSession(with recognizer: SFSpeechRecognizer) {
        teardownEngine()
        lastProcessedCharCount = 0

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            errorMessage = "Impossibile avviare la sessione microfono."
            shouldKeepListening = false
            return
        }

        WorkoutAudioManager.shared.isVoiceRecognitionActive = true

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isListening = true
        } catch {
            errorMessage = "Errore avvio audio engine: \(error.localizedDescription)"
            stopListening()
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            if let result {
                let transcript = result.bestTranscription.formattedString
                let isFinal = result.isFinal
                Task { @MainActor [weak self] in
                    self?.handleTranscript(transcript, isFinal: isFinal)
                }
            }
            if error != nil {
                Task { @MainActor [weak self] in
                    guard let self, self.shouldKeepListening else { return }
                    self.scheduleSessionRestart()
                }
            }
        }

        // Apple limita il riconoscimento continuo a ~60s: riavvia pulito ogni 45s
        restartTask?.cancel()
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 45_000_000_000)
            guard !Task.isCancelled, let self, self.shouldKeepListening, let rec = self.speechRecognizer else { return }
            self.startRecognitionSession(with: rec)
        }
    }

    private func scheduleSessionRestart() {
        guard shouldKeepListening, let rec = speechRecognizer else { return }
        restartTask?.cancel()
        restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, let self, self.shouldKeepListening else { return }
            self.startRecognitionSession(with: rec)
        }
    }

    private func teardownEngine() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    // MARK: - Parsing Comandi Italiani

    private func handleTranscript(_ fullText: String, isFinal: Bool) {
        guard shouldKeepListening else { return }

        let lowered = fullText.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lowered.isEmpty else { return }

        // Estrae solo la coda nuova per evitare ri-esecuzioni della stessa parola
        let startIndexOffset = min(lastProcessedCharCount, lowered.count)
        let tailIndex = lowered.index(lowered.startIndex, offsetBy: startIndexOffset)
        let tail = String(lowered[tailIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
        lastTranscriptSnippet = String(lowered.suffix(40))

        guard !tail.isEmpty else {
            if isFinal {
                scheduleSessionRestart()
            }
            return
        }

        let now = Date()
        guard now.timeIntervalSince(lastCommandTimestamp) >= 1.8 else {
            if isFinal {
                scheduleSessionRestart()
            }
            return
        }

        if let command = detectCommand(in: tail) {
            lastProcessedCharCount = lowered.count
            lastCommandTimestamp = now
            showRecognizedBadge(command.displayLabel)
            Haptics.medium()
            onCommand?(command)
        } else if isFinal {
            scheduleSessionRestart()
        }
    }

    private func detectCommand(in text: String) -> WorkoutVoiceCommand? {
        // Ordine dal più specifico al più generico
        let rules: [(WorkoutVoiceCommand, [String])] = [
            (.nextExercise, ["prossimo esercizio", "esercizio successivo"]),
            (.previousExercise, ["esercizio precedente", "indietro"]),
            (.skipRest, ["salta recupero", "salta", "riparti", "via"]),
            (.addRestTime, ["più tempo", "piu tempo", "aggiungi", "più quindici", "piu quindici", "più trenta", "piu trenta"]),
            (.toggleTimer, ["pausa", "ferma", "avvia", "inizia"]),
            (.completePrimary, ["fine set", "completato", "fatto", "finito", "avanti", "prossimo"])
        ]

        for (cmd, keywords) in rules {
            if keywords.contains(where: { text.contains($0) }) {
                return cmd
            }
        }
        return nil
    }

    private func showRecognizedBadge(_ label: String) {
        lastRecognizedCommand = label
        clearBadgeTask?.cancel()
        clearBadgeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.lastRecognizedCommand = nil
        }
    }

    private func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}
