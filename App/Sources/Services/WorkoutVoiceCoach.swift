import AVFoundation
import Foundation
import Observation

/// Coach vocale nativo in italiano (`AVSpeechSynthesizer`) fedele alla logica della web app (`restyling`),
/// con selezione della migliore voce `it-IT`, delay anti-collisione beep+voce e ducking coordinato.
@MainActor
@Observable
final class WorkoutVoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = WorkoutVoiceCoach()

    private static let rateKey = "noexcuses_voice_coach_rate"

    var speechRate: Float {
        didSet {
            let clamped = min(0.54, max(0.40, speechRate))
            if clamped != speechRate {
                speechRate = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Self.rateKey)
        }
    }

    var selectedVoiceDisplayName: String {
        let voice = cachedItalianVoice ?? Self.pickBestItalianVoice()
        guard let voice else { return "Predefinita iOS (it-IT)" }
        return "\(voice.name) (\(voice.language))"
    }

    /// Alias sincronizzato con `WorkoutAudioManager.shared.audioMode == .full`.
    var isVoiceCoachEnabled: Bool {
        get { WorkoutAudioManager.shared.isVoiceGuidanceEnabled }
        set { WorkoutAudioManager.shared.audioMode = newValue ? .full : .minimal }
    }

    var isSpeaking: Bool = false
    @ObservationIgnored
    private(set) var hasPendingSpeech: Bool = false

    @ObservationIgnored
    private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored
    private var delayedSpeakTask: Task<Void, Never>?
    @ObservationIgnored
    private var cachedItalianVoice: AVSpeechSynthesisVoice?

    private override init() {
        let savedRate = UserDefaults.standard.float(forKey: Self.rateKey)
        self.speechRate = savedRate > 0 ? min(0.54, max(0.40, savedRate)) : 0.47
        super.init()
        synthesizer.delegate = self
        self.cachedItalianVoice = Self.pickBestItalianVoice()
    }

    // MARK: - Annunci Completi (Allineati a `ActiveWorkoutPage.tsx`)

    func announceSetCue(
        exercise: Exercise,
        setIndex: Int,
        pyramidStepIndex: Int = 0,
        emomRoundIndex: Int = 0,
        delay: TimeInterval = 0
    ) {
        let message = Self.buildSetAnnouncementCue(
            exercise: exercise,
            setIndex: setIndex,
            pyramidStepIndex: pyramidStepIndex,
            emomRoundIndex: emomRoundIndex
        )
        speak(message, delay: delay)
    }

    func announceRest(
        durationSeconds: Int,
        nextTitle: String,
        nextWeightKg: Double?,
        delay: TimeInterval = 0
    ) {
        let message = Self.buildRestVoiceAnnouncement(
            durationSeconds: durationSeconds,
            nextTitle: nextTitle,
            nextWeightKg: nextWeightKg
        )
        speak(message, delay: delay)
    }

    func announceEmomNextRound(delay: TimeInterval = 0.45) {
        speak("Prossimo round.", delay: delay)
    }

    func announceWorkoutCompleted() {
        speak("Allenamento completato! Ottimo lavoro.", delay: 0.4)
    }

    func speakRepNumber(_ rep: Int) {
        guard rep > 0 else { return }
        speak("\(rep)", interrupt: true)
    }

    func speakCue(_ text: String, delay: TimeInterval = 0) {
        speak(text, delay: delay)
    }

    func testVoice(delay: TimeInterval = 0) {
        speak("Guida vocale attiva. Buon allenamento!", force: true, interrupt: true, delay: delay)
    }

    func stopSpeaking() {
        delayedSpeakTask?.cancel()
        delayedSpeakTask = nil
        hasPendingSpeech = false
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    // MARK: - Builder Testo Naturale Italiano

    static func buildRestVoiceAnnouncement(
        durationSeconds: Int,
        nextTitle: String,
        nextWeightKg: Double?
    ) -> String {
        let durationText = formatDurationVoice(durationSeconds)
        let cleanName = nextTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanName.isEmpty || cleanName.lowercased() == "fine allenamento" {
            return "Recupero \(durationText). Fine allenamento in arrivo."
        }

        if let w = nextWeightKg, w.isFinite, w > 0 {
            return "Recupero \(durationText). Prossimo: \(cleanName), \(formatWeightVoice(w))."
        }
        return "Recupero \(durationText). Prossimo: \(cleanName)."
    }

    static func buildSetAnnouncementCue(
        exercise: Exercise,
        setIndex: Int,
        pyramidStepIndex: Int = 0,
        emomRoundIndex: Int = 0
    ) -> String {
        var parts: [String] = []
        let name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty {
            parts.append(name)
        }

        switch exercise.type {
        case .pyramid:
            parts.append("Piramidale")
            let steps = exercise.pyramidSteps ?? []
            if steps.indices.contains(pyramidStepIndex) {
                let step = steps[pyramidStepIndex]
                if let w = step.weightKg ?? exercise.weightKg, w.isFinite, w > 0 {
                    parts.append(formatWeightVoice(w))
                }
                parts.append(step.reps > 0 ? "\(step.reps) ripetizioni" : "ripetizioni a sfinimento")
            }
            parts.append("Step \(pyramidStepIndex + 1) di \(max(1, steps.count))")

        case .superset:
            parts.append("Superset")
            parts.append("Round \(setIndex + 1) di \(max(1, exercise.sets))")
            if let subs = exercise.subExercises, !subs.isEmpty {
                let subParts = subs.map { formatSubExerciseVoice($0) }.filter { !$0.isEmpty }
                if !subParts.isEmpty {
                    parts.append(subParts.joined(separator: ". "))
                }
            }

        case .emom:
            parts.append("EMOM")
            parts.append("Round \(emomRoundIndex + 1) di \(exercise.effectiveEmomRounds)")
            if let subs = exercise.subExercises, !subs.isEmpty {
                let subParts = subs.map { formatSubExerciseVoice($0) }.filter { !$0.isEmpty }
                if !subParts.isEmpty {
                    parts.append(subParts.joined(separator: ". "))
                }
            }

        case .circuit:
            parts.append("Circuito")
            if let w = exercise.weightKg, w.isFinite, w > 0 {
                parts.append(formatWeightVoice(w))
            }
            parts.append("Giro \(setIndex + 1) di \(max(1, exercise.sets))")

        case .isometry:
            parts.append("Isometria")
            if let w = exercise.weightKg, w.isFinite, w > 0 {
                parts.append(formatWeightVoice(w))
            }
            parts.append(exercise.durationSeconds > 0 ? "\(exercise.durationSeconds) secondi" : "tenuta a sfinimento")
            parts.append("Set \(setIndex + 1) di \(max(1, exercise.sets))")

        case .cardio:
            parts.append("Cardio")
            if let w = exercise.weightKg, w.isFinite, w > 0 {
                parts.append(formatWeightVoice(w))
            }
            parts.append(exercise.durationSeconds > 0 ? formatDurationVoice(exercise.durationSeconds) : "a sfinimento")
            parts.append("Set \(setIndex + 1) di \(max(1, exercise.sets))")

        case .reps:
            if let w = exercise.weightKg, w.isFinite, w > 0 {
                parts.append(formatWeightVoice(w))
            }
            parts.append(exercise.reps > 0 ? "\(exercise.reps) ripetizioni" : "ripetizioni a sfinimento")
            parts.append("Set \(setIndex + 1) di \(max(1, exercise.sets))")
        }

        return parts.joined(separator: ". ")
    }

    private static func formatSubExerciseVoice(_ sub: SubExercise) -> String {
        var tokens: [String] = []
        let subName = sub.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subName.isEmpty { tokens.append(subName) }
        if let w = sub.weightKg, w.isFinite, w > 0 {
            tokens.append(formatWeightVoice(w))
        }
        if sub.type.isDurationBased {
            tokens.append(sub.durationSeconds > 0 ? "\(sub.durationSeconds) secondi" : "tenuta a sfinimento")
        } else {
            tokens.append(sub.reps > 0 ? "\(sub.reps) ripetizioni" : "ripetizioni a sfinimento")
        }
        return tokens.joined(separator: ", ")
    }

    private static func formatDurationVoice(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        let mins = safe / 60
        let secs = safe % 60
        if mins == 0 {
            return "\(secs) \(secs == 1 ? "secondo" : "secondi")"
        }
        if secs == 0 {
            return "\(mins) \(mins == 1 ? "minuto" : "minuti")"
        }
        return "\(mins) \(mins == 1 ? "minuto" : "minuti") e \(secs) \(secs == 1 ? "secondo" : "secondi")"
    }

    private static func formatWeightVoice(_ weightKg: Double) -> String {
        let rounded = (weightKg * 100).rounded() / 100
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            let intVal = Int(rounded)
            return "\(intVal) \(intVal == 1 ? "chilo" : "chili")"
        }
        let str = String(format: "%g", rounded).replacingOccurrences(of: ".", with: " virgola ")
        return "\(str) chili"
    }

    // MARK: - Sintesi Vocale

    private func speak(
        _ text: String,
        force: Bool = false,
        interrupt: Bool = true,
        delay: TimeInterval = 0
    ) {
        guard force || WorkoutAudioManager.shared.isVoiceGuidanceEnabled else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        delayedSpeakTask?.cancel()
        delayedSpeakTask = nil

        if delay > 0.01 {
            hasPendingSpeech = true
            let ns = UInt64(delay * 1_000_000_000)
            delayedSpeakTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: ns)
                guard !Task.isCancelled, let self else { return }
                self.hasPendingSpeech = false
                self.performSpeak(trimmed, interrupt: interrupt)
            }
        } else {
            hasPendingSpeech = false
            performSpeak(trimmed, interrupt: interrupt)
        }
    }

    private func performSpeak(_ text: String, interrupt: Bool) {
        do {
            let session = AVAudioSession.sharedInstance()
            if WorkoutAudioManager.shared.isVoiceRecognitionActive {
                try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .mixWithOthers])
            } else {
                try session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
            }
            try session.setActive(true)
        } catch {
            #if DEBUG
            print("[WorkoutVoiceCoach] Errore AVAudioSession: \(error)")
            #endif
        }

        if interrupt && (synthesizer.isSpeaking || synthesizer.isPaused) {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = cachedItalianVoice ?? Self.pickBestItalianVoice()
        utterance.rate = speechRate
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        utterance.preUtteranceDelay = 0.08
        utterance.postUtteranceDelay = 0.08

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private static func pickBestItalianVoice() -> AVSpeechSynthesisVoice? {
        let excludedTokens = [
            "eloquence", "novelty", "eddy", "flo", "grandma", "grandpa",
            "reed", "rocko", "sandy", "shelley", "albert", "badnews",
            "bahh", "bells", "boing", "bubbles", "cellos", "goodnews",
            "jester", "organ", "superstar", "trinoids", "whisper", "wobble", "zarvox"
        ]
        let preferredNames = ["federica", "alice", "luca", "paola"]

        let allItalian = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            let lang = voice.language.lowercased()
            return lang == "it-it" || lang.hasPrefix("it-") || lang == "it"
        }

        let naturalItalian = allItalian.filter { voice in
            let idLower = voice.identifier.lowercased()
            let nameLower = voice.name.lowercased()
            return !excludedTokens.contains(where: { idLower.contains($0) || nameLower.contains($0) })
        }

        let pool = naturalItalian.isEmpty ? allItalian : naturalItalian
        let sorted = pool.sorted { lhs, rhs in
            if lhs.quality != rhs.quality {
                return lhs.quality.rawValue > rhs.quality.rawValue
            }
            let lPref = preferredNames.firstIndex(of: lhs.name.lowercased()) ?? Int.max
            let rPref = preferredNames.firstIndex(of: rhs.name.lowercased()) ?? Int.max
            if lPref != rPref {
                return lPref < rPref
            }
            return lhs.language.lowercased() == "it-it" && rhs.language.lowercased() != "it-it"
        }
        return sorted.first ?? AVSpeechSynthesisVoice(language: "it-IT")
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
        guard !hasPendingSpeech, !WorkoutAudioManager.shared.isVoiceRecognitionActive else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
