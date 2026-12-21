@preconcurrency import AVFoundation
import CoreMotion
import Foundation
import Observation
import Vision

enum RepCounterMode: String, CaseIterable, Identifiable, Sendable {
    case cameraPose
    case motionSensor

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cameraPose: return "Fotocamera AI"
        case .motionSensor: return "Sensore Movimento"
        }
    }
}

enum RepExerciseProfile: String, CaseIterable, Identifiable, Sendable {
    case squat
    case pushup
    case pullCurl
    case overhead
    case generic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .squat: return "Squat"
        case .pushup: return "Push-up"
        case .pullCurl: return "Curl / Trazioni"
        case .overhead: return "Spinte"
        case .generic: return "Generico"
        }
    }

    static func inferSupported(from exerciseName: String) -> RepExerciseProfile? {
        let lower = exerciseName.lowercased()
        if lower.contains("squat") || lower.contains("affond") || lower.contains("lunge") || lower.contains("bulgar") {
            return .squat
        }
        if lower.contains("piegament") || lower.contains("pushup") || lower.contains("push-up") || lower.contains("push up")
            || lower.contains("dip")
        {
            return .pushup
        }
        if lower.contains("trazion") || lower.contains("pullup") || lower.contains("pull-up") || lower.contains("pull up")
            || lower.contains("chinup") || lower.contains("chin-up") || lower.contains("curl") || lower.contains("remator")
        {
            return .pullCurl
        }
        if lower.contains("military") || lower.contains("lento avanti") || lower.contains("shoulder press")
            || lower.contains("overhead press") || lower.contains("spinte in alto")
        {
            return .overhead
        }
        return nil
    }

    static func infer(from exerciseName: String) -> RepExerciseProfile {
        inferSupported(from: exerciseName) ?? .generic
    }
}

enum RepPhase: String, Sendable {
    case ready = "Pronto"
    case eccentric = "Discesa"
    case concentric = "Risalita"
}

/// Snapshot thread-safe (`Sendable`) dello scheletro rilevato da `VNDetectHumanBodyPoseRequest`.
struct DetectedBodyPose: Sendable {
    let joints: [String: CGPoint]
    let confidence: Double
}

@MainActor
@Observable
final class RepCounterService: NSObject {
    var mode: RepCounterMode = .cameraPose
    var profile: RepExerciseProfile = .squat
    var cameraPosition: AVCaptureDevice.Position = .front
    var isRunning: Bool = false
    var repCount: Int = 0
    var targetReps: Int = 0
    var phase: RepPhase = .ready
    var currentMetricLabel: String = "—"
    var bodyPose: DetectedBodyPose?
    var motionLevel: Double = 0
    var statusMessage: String?
    var errorMessage: String?
    var autoCompleteOnTarget: Bool = false

    @ObservationIgnored
    var onTargetReached: (() -> Void)?

    // Sessione AVFoundation accessibile dal preview layer
    @ObservationIgnored
    nonisolated let captureSession = AVCaptureSession()

    @ObservationIgnored
    private let videoQueue = DispatchQueue(label: "com.noexcuses.repcounter.video", qos: .userInteractive)
    @ObservationIgnored
    private let motionManager = CMMotionManager()
    @ObservationIgnored
    private let videoOutput = AVCaptureVideoDataOutput()

    // Stato macchina a stati Pose/Motion
    @ObservationIgnored
    private var lastRepTimestamp: Date = .distantPast
    @ObservationIgnored
    private var isInDownState: Bool = false
    @ObservationIgnored
    private var genericHighY: Double?
    @ObservationIgnored
    private var genericLowY: Double?
    @ObservationIgnored
    private var filteredVerticalAcc: Double = 0
    @ObservationIgnored
    private var motionSawPeak: Bool = false
    @ObservationIgnored
    private var cameraTask: Task<Void, Never>?
    @ObservationIgnored
    private let frameThrottle = FrameThrottleState()

    // MARK: - Ciclo di Vita

    func start() {
        stop()
        errorMessage = nil
        statusMessage = nil
        phase = .ready
        isInDownState = false
        motionSawPeak = false
        filteredVerticalAcc = 0
        genericHighY = nil
        genericLowY = nil

        switch mode {
        case .cameraPose:
            requestCameraStart()
        case .motionSensor:
            startMotionSensor()
        }
    }

    private func requestCameraStart() {
        cameraTask?.cancel()
        cameraTask = Task { [weak self] in await self?.startCameraPose() }
    }

    func stop() {
        cameraTask?.cancel()
        cameraTask = nil
        isRunning = false
        bodyPose = nil
        motionLevel = 0
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        let session = captureSession
        videoQueue.async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    func switchMode(_ newMode: RepCounterMode) {
        guard mode != newMode else { return }
        let wasRunning = isRunning || cameraTask != nil
        stop()
        mode = newMode
        currentMetricLabel = "—"
        errorMessage = nil
        if wasRunning {
            start()
        }
    }

    func switchCamera() {
        guard mode == .cameraPose else { return }
        cameraPosition = cameraPosition == .front ? .back : .front
        if isRunning || cameraTask != nil {
            requestCameraStart()
        }
    }

    func resetCount() {
        Haptics.light()
        repCount = 0
        phase = .ready
        isInDownState = false
        motionSawPeak = false
    }

    func adjustCount(by delta: Int) {
        Haptics.light()
        repCount = max(0, repCount + delta)
    }

    // MARK: - Modalità Fotocamera AI (Vision Pose)

    private func startCameraPose() async {
        guard !Task.isCancelled, mode == .cameraPose else { return }
        defer { if !Task.isCancelled { cameraTask = nil } }
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if authStatus == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard !Task.isCancelled else { return }
            if !granted {
                errorMessage = "Autorizza la fotocamera nelle Impostazioni per usare il Rep Counter AI."
                return
            }
        } else if authStatus == .denied || authStatus == .restricted {
            errorMessage = "Accesso fotocamera negato. Puoi usare il Sensore Movimento in alternativa."
            return
        }

        let position = cameraPosition
        guard
            AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) != nil
                || AVCaptureDevice.default(for: .video) != nil
        else {
            errorMessage = "Fotocamera non disponibile su questo dispositivo. Passa a \"Sensore Movimento\"."
            return
        }

        let configured = await configureCaptureSession(position: position)
        guard !Task.isCancelled, mode == .cameraPose, cameraPosition == position else { return }
        guard configured else {
            errorMessage = "Impossibile configurare la fotocamera."
            return
        }

        isRunning = true
        statusMessage = "Inquadra il corpo intero lateralmente o frontalmente."
        let session = captureSession
        videoQueue.async {
            if !session.isRunning {
                session.startRunning()
            }
        }
    }

    private func configureCaptureSession(position: AVCaptureDevice.Position) async -> Bool {
        let session = captureSession
        let output = videoOutput
        return await withCheckedContinuation { continuation in
            videoQueue.async {
                session.beginConfiguration()
                session.sessionPreset = .vga640x480

                for input in session.inputs {
                    session.removeInput(input)
                }
                for existingOut in session.outputs {
                    session.removeOutput(existingOut)
                }

                guard
                    let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                        ?? AVCaptureDevice.default(for: .video),
                    let input = try? AVCaptureDeviceInput(device: device),
                    session.canAddInput(input)
                else {
                    session.commitConfiguration()
                    continuation.resume(returning: false)
                    return
                }
                session.addInput(input)

                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                output.setSampleBufferDelegate(self, queue: self.videoQueue)

                guard session.canAddOutput(output) else {
                    session.commitConfiguration()
                    continuation.resume(returning: false)
                    return
                }
                session.addOutput(output)

                if let connection = output.connection(with: .video) {
                    if connection.isVideoRotationAngleSupported(90) {
                        connection.videoRotationAngle = 90
                    }
                    if position == .front && connection.isVideoMirroringSupported {
                        connection.isVideoMirrored = true
                    }
                }

                session.commitConfiguration()
                continuation.resume(returning: true)
            }
        }
    }

    private func processDetectedPose(_ pose: DetectedBodyPose?) {
        guard isRunning, mode == .cameraPose else { return }
        self.bodyPose = pose

        guard let pose else {
            currentMetricLabel = "—"
            statusMessage = "Corpo non rilevato nell'inquadratura"
            return
        }

        statusMessage = nil

        switch profile {
        case .squat:
            if let angle = bestJointAngle(in: pose.joints, a: "rightHip", b: "rightKnee", c: "rightAnkle")
                ?? bestJointAngle(in: pose.joints, a: "leftHip", b: "leftKnee", c: "leftAnkle")
            {
                handleAngleStateMachine(angle: angle, downThreshold: 112, upThreshold: 152)
            }
        case .pushup:
            if let angle = bestJointAngle(in: pose.joints, a: "rightShoulder", b: "rightElbow", c: "rightWrist")
                ?? bestJointAngle(in: pose.joints, a: "leftShoulder", b: "leftElbow", c: "leftWrist")
            {
                handleAngleStateMachine(angle: angle, downThreshold: 100, upThreshold: 150)
            }
        case .pullCurl:
            if let angle = bestJointAngle(in: pose.joints, a: "rightShoulder", b: "rightElbow", c: "rightWrist")
                ?? bestJointAngle(in: pose.joints, a: "leftShoulder", b: "leftElbow", c: "leftWrist")
            {
                // In curl/trazioni la fase attiva è la flessione (angolo piccolo)
                handleAngleStateMachine(angle: angle, downThreshold: 72, upThreshold: 138, countOnPeakDown: false)
            }
        case .overhead:
            if let angle = bestJointAngle(in: pose.joints, a: "rightShoulder", b: "rightElbow", c: "rightWrist")
                ?? bestJointAngle(in: pose.joints, a: "leftShoulder", b: "leftElbow", c: "leftWrist")
            {
                handleAngleStateMachine(angle: angle, downThreshold: 95, upThreshold: 155)
            }
        case .generic:
            guard let yPoint = pose.joints["neck"]?.y ?? pose.joints["root"]?.y else { return }
            let y = Double(yPoint)
            genericHighY = max(genericHighY ?? y, y)
            genericLowY = min(genericLowY ?? y, y)
            let span = (genericHighY ?? y) - (genericLowY ?? y)
            currentMetricLabel = String(format: "%.0f%%", span * 100)
            guard span >= 0.08 else { return }
            let normalized = (y - (genericLowY ?? y)) / span
            if normalized <= 0.30 && !isInDownState {
                isInDownState = true
                phase = .eccentric
            } else if normalized >= 0.72 && isInDownState {
                isInDownState = false
                phase = .concentric
                incrementRepIfCooldownPassed(minInterval: 0.65)
            }
        }
    }

    private func handleAngleStateMachine(
        angle: Double,
        downThreshold: Double,
        upThreshold: Double,
        countOnPeakDown: Bool = false
    ) {
        currentMetricLabel = "\(Int(angle.rounded()))°"
        if countOnPeakDown {
            if angle >= upThreshold && !isInDownState {
                isInDownState = true
                phase = .eccentric
            } else if angle <= downThreshold && isInDownState {
                isInDownState = false
                phase = .concentric
                incrementRepIfCooldownPassed(minInterval: 0.60)
            }
        } else {
            if angle <= downThreshold && !isInDownState {
                isInDownState = true
                phase = .eccentric
            } else if angle >= upThreshold && isInDownState {
                isInDownState = false
                phase = .concentric
                incrementRepIfCooldownPassed(minInterval: 0.60)
            }
        }
    }

    private func bestJointAngle(in joints: [String: CGPoint], a: String, b: String, c: String) -> Double? {
        guard let pa = joints[a], let pb = joints[b], let pc = joints[c] else { return nil }
        let ab = CGVector(dx: pa.x - pb.x, dy: pa.y - pb.y)
        let cb = CGVector(dx: pc.x - pb.x, dy: pc.y - pb.y)
        let dot = ab.dx * cb.dx + ab.dy * cb.dy
        let magA = hypot(ab.dx, ab.dy)
        let magC = hypot(cb.dx, cb.dy)
        guard magA > 0.001, magC > 0.001 else { return nil }
        let cosAngle = min(1.0, max(-1.0, dot / (magA * magC)))
        return Double(acos(cosAngle) * 180.0 / .pi)
    }

    // MARK: - Modalità Sensore Movimento (CoreMotion)

    private func startMotionSensor() {
        guard motionManager.isDeviceMotionAvailable else {
            errorMessage = "Sensore di movimento non disponibile su questo dispositivo."
            return
        }

        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        isRunning = true
        statusMessage = "Tieni l'iPhone in tasca o fissato al braccio."

        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let ua = motion.userAcceleration
            let g = motion.gravity
            // Accelerazione proiettata lungo la direzione verticale della gravità
            let vertical = -(ua.x * g.x + ua.y * g.y + ua.z * g.z)
            self.filteredVerticalAcc = 0.72 * self.filteredVerticalAcc + 0.28 * vertical
            self.motionLevel = min(1.0, abs(self.filteredVerticalAcc) / 0.55)
            self.currentMetricLabel = String(format: "%.2f g", self.filteredVerticalAcc)

            if self.filteredVerticalAcc < -0.22 && !self.motionSawPeak {
                self.motionSawPeak = true
                self.phase = .eccentric
            } else if self.filteredVerticalAcc > 0.22 && self.motionSawPeak {
                self.motionSawPeak = false
                self.phase = .concentric
                self.incrementRepIfCooldownPassed(minInterval: 0.65)
            }
        }
    }

    // MARK: - Incremento Ripetizioni

    private func incrementRepIfCooldownPassed(minInterval: TimeInterval) {
        let now = Date()
        guard now.timeIntervalSince(lastRepTimestamp) >= minInterval else { return }
        lastRepTimestamp = now
        repCount += 1
        Haptics.medium()
        WorkoutVoiceCoach.shared.speakRepNumber(repCount)

        if targetReps > 0 && repCount == targetReps {
            Haptics.success()
            if autoCompleteOnTarget {
                onTargetReached?()
            }
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate (nonisolated)

extension RepCounterService: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Throttle ~15 fps per batteria e reattività
        guard frameThrottle.shouldProcess(minInterval: 0.066) else {
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])

        do {
            try handler.perform([request])
            guard let observation = request.results?.first,
                let recognized = try? observation.recognizedPoints(.all)
            else {
                Task { @MainActor [weak self] in
                    self?.processDetectedPose(nil)
                }
                return
            }

            let mapping: [(String, VNHumanBodyPoseObservation.JointName)] = [
                ("neck", .neck),
                ("root", .root),
                ("leftShoulder", .leftShoulder),
                ("rightShoulder", .rightShoulder),
                ("leftElbow", .leftElbow),
                ("rightElbow", .rightElbow),
                ("leftWrist", .leftWrist),
                ("rightWrist", .rightWrist),
                ("leftHip", .leftHip),
                ("rightHip", .rightHip),
                ("leftKnee", .leftKnee),
                ("rightKnee", .rightKnee),
                ("leftAnkle", .leftAnkle),
                ("rightAnkle", .rightAnkle),
            ]

            var joints: [String: CGPoint] = [:]
            var totalConf = 0.0
            for (key, jointName) in mapping {
                if let point = recognized[jointName], point.confidence >= 0.25 {
                    joints[key] = point.location
                    totalConf += Double(point.confidence)
                }
            }

            let pose: DetectedBodyPose? =
                joints.isEmpty
                ? nil
                : DetectedBodyPose(joints: joints, confidence: totalConf / Double(joints.count))

            Task { @MainActor [weak self] in
                self?.processDetectedPose(pose)
            }
        } catch {
            // Ignora singoli frame falliti
        }
    }
}

private final class FrameThrottleState: @unchecked Sendable {
    private let lock = NSLock()
    private var lastTimestamp: CFAbsoluteTime = 0

    func shouldProcess(minInterval: CFAbsoluteTime) -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        defer { lock.unlock() }
        if now - lastTimestamp < minInterval {
            return false
        }
        lastTimestamp = now
        return true
    }
}
