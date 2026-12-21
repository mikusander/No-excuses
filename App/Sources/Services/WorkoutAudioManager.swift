import AVFoundation
import Foundation
import Observation
import Supabase

/// Le 3 modalità audio identiche alla web app (`audioSettings.ts`).
enum AudioMode: String, CaseIterable, Identifiable, Sendable {
    case disabled
    case minimal
    case full

    var id: String { rawValue }

    var title: String {
        switch self {
        case .disabled: return "Disattivato"
        case .minimal: return "Minimale"
        case .full: return "Completa"
        }
    }

    var description: String {
        switch self {
        case .disabled: return "Nessun suono né voce."
        case .minimal: return "Solo segnale acustico alla fine di ogni timer."
        case .full: return "Voce guida completa (esercizio, carico, reps, recupero) + segnali acustici."
        }
    }

    var systemImage: String {
        switch self {
        case .disabled: return "speaker.slash.fill"
        case .minimal: return "speaker.wave.1.fill"
        case .full: return "speaker.wave.3.fill"
        }
    }

    var next: AudioMode {
        switch self {
        case .full: return .minimal
        case .minimal: return .disabled
        case .disabled: return .full
        }
    }
}

/// Gestione audio nativa con `AVAudioSession` ducking e sincronizzazione cloud con Supabase.
@MainActor
@Observable
final class WorkoutAudioManager: NSObject {
    static let shared = WorkoutAudioManager()

    private static let modeKey = "noexcuses_audio_mode"
    private static let legacyEnabledKey = "noexcuses_audio_enabled"

    var audioMode: AudioMode {
        didSet {
            UserDefaults.standard.set(audioMode.rawValue, forKey: Self.modeKey)
            UserDefaults.standard.set(audioMode != .disabled, forKey: Self.legacyEnabledKey)
            if audioMode != .full {
                WorkoutVoiceCoach.shared.stopSpeaking()
            }
        }
    }

    /// Bridge retrocompatibile per eventuali toggle booleani legacy.
    var isAudioEnabled: Bool {
        get { audioMode != .disabled }
        set { audioMode = newValue ? .full : .disabled }
    }

    var areTimerEndSoundsEnabled: Bool {
        audioMode == .minimal || audioMode == .full
    }

    var areCountdownBeepsEnabled: Bool {
        audioMode == .full
    }

    var isVoiceGuidanceEnabled: Bool {
        audioMode == .full
    }

    /// Impostato a `true` mentre il riconoscimento vocale è attivo per non interrompere il microfono.
    var isVoiceRecognitionActive: Bool = false

    @ObservationIgnored
    private var audioPlayer: AVAudioPlayer?
    @ObservationIgnored
    private var deactivateTask: Task<Void, Never>?
    @ObservationIgnored private var beepTask: Task<Void, Never>?

    private override init() {
        if let raw = UserDefaults.standard.string(forKey: Self.modeKey),
            let parsed = AudioMode(rawValue: raw)
        {
            self.audioMode = parsed
        } else if UserDefaults.standard.object(forKey: Self.legacyEnabledKey) != nil {
            self.audioMode = UserDefaults.standard.bool(forKey: Self.legacyEnabledKey) ? .full : .disabled
        } else {
            self.audioMode = .full
        }
        super.init()
    }

    func cycleAudioMode() {
        audioMode = audioMode.next
        Haptics.light()
    }

    func playTimerFinishedBeep(force: Bool = false) {
        Haptics.success()
        guard force || areTimerEndSoundsEnabled else { return }
        playBundledBeep(volume: 1.0)
    }

    func playCountdownTick(secondsLeft: Int) {
        Haptics.light()
        guard areCountdownBeepsEnabled, secondsLeft > 0, secondsLeft <= 3 else { return }
        playBundledBeep(volume: 0.45)
    }

    func testAudio() {
        playTimerFinishedBeep(force: true)
        if audioMode == .full {
            WorkoutVoiceCoach.shared.testVoice(delay: 0.55)
        }
    }

    // MARK: - Sincronizzazione Supabase (`user_metadata.audio_mode` + `profili.voice_assistant`)

    private struct ProfileAudioUpdate: Encodable {
        let voiceAssistant: Bool
        let updatedAt: String

        enum CodingKeys: String, CodingKey {
            case voiceAssistant = "voice_assistant"
            case updatedAt = "updated_at"
        }
    }

    func syncFromCloud() async {
        guard let client = SupabaseManager.shared.client else { return }
        guard let session = try? await client.auth.session else { return }
        if case .string(let raw)? = session.user.userMetadata["audio_mode"],
            let parsed = AudioMode(rawValue: raw)
        {
            audioMode = parsed
        }
    }

    func saveAudioModeToCloud(_ mode: AudioMode, userId: String) async {
        audioMode = mode
        guard NetworkMonitor.shared.isOnline,
            let client = SupabaseManager.shared.client
        else { return }

        do {
            guard client.auth.currentUser?.id.uuidString.lowercased() == userId else { return }
            try await client.auth.update(user: UserAttributes(data: ["audio_mode": .string(mode.rawValue)]))
            let update = ProfileAudioUpdate(
                voiceAssistant: mode == .full,
                updatedAt: ISO8601DateFormatter.supabase.string(from: Date())
            )
            try await client
                .from("profili")
                .update(update)
                .eq("id_utente", value: userId)
                .execute()
        } catch {
            #if DEBUG
                print("[WorkoutAudioManager] Errore sync audio_mode: \(error)")
            #endif
        }
    }

    // MARK: - Riproduzione Interna

    private func playBundledBeep(volume: Float) {
        guard let url = Bundle.main.url(forResource: "beep", withExtension: "wav") else { return }
        deactivateTask?.cancel()

        beepTask?.cancel()
        beepTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await WorkoutAudioSession.shared.activate(recording: self.isVoiceRecognitionActive)
                guard !Task.isCancelled else { return }
                self.playPreparedBeep(url: url, volume: volume)
            } catch {
                #if DEBUG
                    print("[Audio] Segnale non disponibile: \(error)")
                #endif
            }
        }
    }

    private func playPreparedBeep(url: URL, volume: Float) {
        do {
            let player = try audioPlayer ?? AVAudioPlayer(contentsOf: url)
            player.currentTime = 0
            player.volume = volume
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player

            let durationNs = UInt64((max(0.25, player.duration) + 0.18) * 1_000_000_000)
            deactivateTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: durationNs)
                guard !Task.isCancelled else { return }
                self?.restoreExternalAudio()
            }
        } catch {
            #if DEBUG
                print("[WorkoutAudioManager] Errore riproduzione beep: \(error)")
            #endif
        }
    }

    func restoreExternalAudio() {
        guard audioPlayer?.isPlaying != true else { return }
        // FIX: non disattivare mai la sessione audio mentre parla il Coach Vocale o è attivo il microfono!
        guard !isVoiceRecognitionActive,
            !WorkoutVoiceCoach.shared.isSpeaking,
            !WorkoutVoiceCoach.shared.hasPendingSpeech
        else { return }
        Task { await WorkoutAudioSession.shared.deactivate() }
    }
}

/// Serializza i cambi di categoria evitando chiamate AVAudioSession bloccanti sul MainActor.
actor WorkoutAudioSession {
    static let shared = WorkoutAudioSession()

    func activate(recording: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if recording {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
        } else {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
        }
        try session.setActive(true)
    }

    func deactivate() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            #if DEBUG
                print("[Audio] Ripristino non riuscito: \(error)")
            #endif
        }
    }
}
