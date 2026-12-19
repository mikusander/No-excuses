import AVFoundation
import Foundation
import Observation

/// Coach vocale nativo in italiano (`AVSpeechSynthesizer`) con ducking audio coordinato col microfono.
@MainActor
@Observable
final class WorkoutVoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = WorkoutVoiceCoach()

    private static let enabledKey = "noexcuses_voice_coach_enabled"
    private static let rateKey = "noexcuses_voice_coach_rate"

    var isVoiceCoachEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isVoiceCoachEnabled, forKey: Self.enabledKey)
            if !isVoiceCoachEnabled {
                stopSpeaking()
            }
        }
    }

    var speechRate: Float {
        didSet {
            let clamped = min(0.60, max(0.42, speechRate))
            if clamped != speechRate {
                speechRate = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Self.rateKey)
        }
    }

    var isSpeaking: Bool = false

    @ObservationIgnored
    private let synthesizer = AVSpeechSynthesizer()

    private override init() {
        self.isVoiceCoachEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        let savedRate = UserDefaults.standard.float(forKey: Self.rateKey)
        self.speechRate = savedRate > 0 ? min(0.60, max(0.42, savedRate)) : 0.50
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Annunci Allenamento

    func announceExerciseStart(_ exercise: Exercise, setIndex: Int) {
        let name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name.isEmpty ? "prossimo esercizio" : name
        switch exercise.type {
        case .emom:
            speak("EMOM \(label). \(exercise.effectiveEmomRounds) round.")
        case .pyramid:
            speak("Piramidale \(label).")
        case .circuit:
            speak("Circuito \(label). Giro \(setIndex + 1).")
        case .superset:
            speak("Superset \(label). Round \(setIndex + 1).")
        case .isometry, .cardio:
            if isMaxTarget(exercise.durationSeconds) {
                speak("\(label), set \(setIndex + 1), massimo tempo.")
            } else {
                speak("\(label), set \(setIndex + 1), \(exercise.durationSeconds) secondi.")
            }
        case .reps:
            if isMaxTarget(exercise.reps) {
                speak("\(label), set \(setIndex + 1), massime ripetizioni.")
            } else {
                speak("\(label), set \(setIndex + 1), \(exercise.reps) ripetizioni.")
            }
        }
    }

    func announceRestStart(seconds: Int) {
        guard seconds > 0 else { return }
        if seconds >= 60 && seconds % 60 == 0 {
            let mins = seconds / 60
            speak("Recupero \(mins) \(mins == 1 ? "minuto" : "minuti").")
        } else {
            speak("Recupero \(seconds) secondi.")
        }
    }

    func announceRestTenSecondsLeft() {
        speak("Dieci secondi alla ripartenza.")
    }

    func announceRestFinished(nextTitle: String) {
        let clean = nextTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            speak("Si riparte!")
        } else {
            speak("Si riparte: \(clean).")
        }
    }

    func announceEmomRound(roundIndex: Int, totalRounds: Int) {
        speak("Round \(roundIndex + 1) di \(totalRounds). Via!")
    }

    func announceWorkoutCompleted() {
        speak("Allenamento completato! Ottimo lavoro.")
    }

    func speakRepNumber(_ rep: Int) {
        guard rep > 0 else { return }
        speak("\(rep)", interrupt: true)
    }

    func testVoice() {
        speak("Coach vocale pronto. Buon allenamento!", force: true, interrupt: true)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    // MARK: - Sintesi Vocale

    private func speak(_ text: String, force: Bool = false, interrupt: Bool = true) {
        guard force || isVoiceCoachEnabled else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            if WorkoutAudioManager.shared.isVoiceRecognitionActive {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            } else {
                try session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
            }
            try session.setActive(true)
        } catch {
            #if DEBUG
            print("[WorkoutVoiceCoach] Errore AVAudioSession: \(error)")
            #endif
        }

        if interrupt && synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = AVSpeechSynthesisVoice(language: "it-IT")
        utterance.rate = speechRate
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handleUtteranceEnded()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handleUtteranceEnded()
        }
    }

    private func handleUtteranceEnded() {
        isSpeaking = false
        guard !WorkoutAudioManager.shared.isVoiceRecognitionActive else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
