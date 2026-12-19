import AVFoundation
import Foundation
import Observation

/// Gestione audio nativa con `AVAudioSession` ducking:
/// abbassa brevemente Spotify / Apple Music per il beep senza mai interrompere la musica.
@MainActor
@Observable
final class WorkoutAudioManager: NSObject {
    static let shared = WorkoutAudioManager()

    private static let enabledKey = "noexcuses_audio_enabled"

    var isAudioEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isAudioEnabled, forKey: Self.enabledKey)
        }
    }

    /// Impostato a `true` mentre il riconoscimento vocale è attivo per non interrompere il microfono.
    var isVoiceRecognitionActive: Bool = false

    @ObservationIgnored
    private var audioPlayer: AVAudioPlayer?
    @ObservationIgnored
    private var deactivateTask: Task<Void, Never>?

    private override init() {
        if UserDefaults.standard.object(forKey: Self.enabledKey) == nil {
            self.isAudioEnabled = true
        } else {
            self.isAudioEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        }
        super.init()
    }

    func playTimerFinishedBeep() {
        guard isAudioEnabled else {
            Haptics.success()
            return
        }
        Haptics.success()
        playBundledBeep(volume: 1.0)
    }

    func playCountdownTick(secondsLeft: Int) {
        Haptics.light()
        guard isAudioEnabled, secondsLeft > 0, secondsLeft <= 3 else { return }
        playBundledBeep(volume: 0.45)
    }

    private func playBundledBeep(volume: Float) {
        guard let url = Bundle.main.url(forResource: "beep", withExtension: "wav") else { return }
        deactivateTask?.cancel()

        do {
            let session = AVAudioSession.sharedInstance()
            if isVoiceRecognitionActive {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .mixWithOthers])
            } else {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
            }
            try session.setActive(true)

            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = volume
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player

            let durationNs = UInt64((max(0.2, player.duration) + 0.15) * 1_000_000_000)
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

    private func restoreExternalAudio() {
        audioPlayer = nil
        guard !isVoiceRecognitionActive else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            #if DEBUG
            print("[WorkoutAudioManager] Errore ripristino sessione audio: \(error)")
            #endif
        }
    }
}
