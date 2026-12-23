import AVFoundation
import SwiftUI

struct RepCounterSheet: View {
    let exerciseName: String
    let targetReps: Int
    var profile: RepExerciseProfile? = nil
    let onConfirm: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var service = RepCounterService()
    @State private var repFlashActive = false
    @State private var flashTask: Task<Void, Never>?

    private let skeletonConnections: [(String, String)] = [
        ("neck", "leftShoulder"),
        ("neck", "rightShoulder"),
        ("leftShoulder", "leftElbow"),
        ("leftElbow", "leftWrist"),
        ("rightShoulder", "rightElbow"),
        ("rightElbow", "rightWrist"),
        ("leftShoulder", "leftHip"),
        ("rightShoulder", "rightHip"),
        ("leftHip", "rightHip"),
        ("leftHip", "leftKnee"),
        ("leftKnee", "leftAnkle"),
        ("rightHip", "rightKnee"),
        ("rightKnee", "rightAnkle"),
    ]

    private var framingHint: String {
        switch service.profile {
        case .pushup:
            return "Inquadra il corpo di lato o in diagonale con spalle e gomiti visibili."
        case .pullCurl:
            return "Inquadra busto e braccia frontalmente per rilevare la flessione."
        case .squat:
            return "Inquadra tutto il corpo di lato con anche, ginocchia e caviglie visibili."
        case .overhead:
            return "Inquadra busto e braccia frontalmente lasciando spazio sopra la testa."
        case .generic:
            return "Inquadra l'intero corpo ben illuminato mantenendo la fotocamera stabile."
        }
    }

    private var progressFraction: Double {
        guard targetReps > 0 else { return 0 }
        return min(1.0, max(0.0, Double(service.repCount) / Double(targetReps)))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(spacing: 12) {
                    // Selettore modalità
                    Picker(
                        "Modalità",
                        selection: Binding(
                            get: { service.mode },
                            set: { service.switchMode($0) }
                        )
                    ) {
                        ForEach(RepCounterMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    // Area centrale sensore / fotocamera (flessibile e più ampia)
                    ZStack {
                        if service.mode == .cameraPose {
                            cameraStageView
                        } else {
                            motionStageView
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 240, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(
                                repFlashActive ? AppTheme.Semantic.success : AppTheme.cardBorder,
                                lineWidth: repFlashActive ? 4 : 1
                            )
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: repFlashActive)
                    )
                    .padding(.horizontal, 16)

                    if let error = service.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.Semantic.warning)
                            .padding(.horizontal, 16)
                    }

                    // Contatore grande + barra progresso target
                    VStack(spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(service.repCount)")
                                .font(.system(size: 60, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(repFlashActive ? AppTheme.Semantic.success : .white)
                                .contentTransition(.numericText())
                                .animation(.snappy, value: service.repCount)

                            Text(targetReps > 0 ? "/ \(targetReps)" : "MAX")
                                .font(.title2.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }

                        if targetReps > 0 {
                            ProgressView(value: progressFraction)
                                .tint(service.repCount >= targetReps ? AppTheme.Semantic.success : AppTheme.accent)
                                .padding(.horizontal, 40)
                        }

                        Button {
                            service.resetCount()
                        } label: {
                            Label("Azzera", systemImage: "arrow.counterclockwise")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.subtleText)
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .liquidGlassPill()
                        }
                        .buttonStyle(.plain)
                    }

                    // Selettore profilo movimento
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(RepExerciseProfile.allCases) { profile in
                                let isSelected = service.profile == profile
                                Button {
                                    Haptics.selection()
                                    service.profile = profile
                                } label: {
                                    Text(profile.displayName)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(isSelected ? .black : .white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(
                                            isSelected ? AppTheme.accent : AppTheme.secondarySurface,
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if targetReps > 0 {
                        Toggle("Completa set automaticamente al target", isOn: $service.autoCompleteOnTarget)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.subtleText)
                            .padding(.horizontal, 20)
                    }

                    // CTA in basso
                    LiquidGlassContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            Button {
                                if service.isRunning {
                                    service.stop()
                                } else {
                                    service.start()
                                }
                            } label: {
                                Label(service.isRunning ? "Pausa" : "Avvia", systemImage: service.isRunning ? "pause.fill" : "play.fill")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 36)
                            }
                            .appleSecondaryButtonStyle()

                            Button {
                                let finalReps = service.repCount
                                service.stop()
                                onConfirm(finalReps)
                                dismiss()
                            } label: {
                                Label("Conferma Set", systemImage: "checkmark.circle.fill")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 36)
                            }
                            .applePrimaryButtonStyle()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .padding(.top, 8)
            }
            .navigationTitle(exerciseName.isEmpty ? "Rep Counter" : exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        service.stop()
                        dismiss()
                    }
                }
            }
            .onChange(of: service.repCount) { oldCount, newCount in
                guard newCount > oldCount else { return }
                triggerRepFlash()
            }
            .onAppear {
                service.profile = profile ?? RepExerciseProfile.infer(from: exerciseName)
                service.targetReps = targetReps
                let counter = service
                let confirm = onConfirm
                let close = dismiss
                service.onTargetReached = { [weak counter] in
                    guard let counter, counter.isRunning else { return }
                    let finalReps = counter.repCount
                    counter.stop()
                    confirm(finalReps)
                    close()
                }
                service.start()
            }
            .onDisappear {
                flashTask?.cancel()
                service.onTargetReached = nil
                service.stop()
            }
        }
    }

    private func triggerRepFlash() {
        flashTask?.cancel()
        repFlashActive = true
        flashTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            repFlashActive = false
        }
    }

    private var cameraStageView: some View {
        ZStack {
            CameraPreviewView(session: service.captureSession)
                .background(Color.black)

            // Scheletro Vision AI
            Canvas { context, size in
                guard let pose = service.bodyPose else { return }

                func screenPoint(_ normalized: CGPoint) -> CGPoint {
                    CGPoint(x: normalized.x * size.width, y: (1.0 - normalized.y) * size.height)
                }

                for (startKey, endKey) in skeletonConnections {
                    guard let s = pose.joints[startKey], let e = pose.joints[endKey] else { continue }
                    var path = Path()
                    path.move(to: screenPoint(s))
                    path.addLine(to: screenPoint(e))
                    context.stroke(path, with: .color(repFlashActive ? AppTheme.Semantic.success : AppTheme.accent), lineWidth: 3.5)
                }

                for point in pose.joints.values {
                    let pt = screenPoint(point)
                    let rect = CGRect(x: pt.x - 4.5, y: pt.y - 4.5, width: 9, height: 9)
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                }
            }
            .allowsHitTesting(false)

            // Overlay stato, guida inquadratura e flip camera
            VStack {
                HStack {
                    phaseBadge
                    Spacer()
                    Button {
                        service.switchCamera()
                    } label: {
                        Image(systemName: "camera.rotate.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.6), in: Circle())
                    }
                }
                .padding(12)

                Spacer()

                Text(service.statusMessage ?? framingHint)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.68), in: Capsule())
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }
        }
    }

    private var motionStageView: some View {
        VStack(spacing: 16) {
            phaseBadge

            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 52))
                .foregroundStyle(repFlashActive ? AppTheme.Semantic.success : AppTheme.accent)
                .symbolEffect(.pulse, isActive: service.isRunning && !reduceMotion)

            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(repFlashActive ? AppTheme.Semantic.success : AppTheme.accent)
                            .frame(width: max(8, geo.size.width * service.motionLevel))
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: service.motionLevel)
                    }
                }
                .frame(height: 10)
                .padding(.horizontal, 28)

                Text(service.currentMetricLabel)
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.accentLight)
            }

            Text("Tieni l'iPhone in tasca o fissato al braccio durante l'esecuzione.")
                .font(.caption)
                .foregroundStyle(AppTheme.subtleText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.card)
    }

    private var phaseBadge: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(service.phase == .eccentric ? .orange : (service.phase == .concentric ? AppTheme.Semantic.success : AppTheme.accent))
                .frame(width: 8, height: 8)
            Text("\(service.phase.rawValue) · \(service.currentMetricLabel)")
                .font(.caption2.monospacedDigit().weight(.black))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.black.opacity(0.65), in: Capsule())
    }
}

// MARK: - Preview Fotocamera AVFoundation

private struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = session
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            guard let preview = layer as? AVCaptureVideoPreviewLayer else {
                fatalError("Expected AVCaptureVideoPreviewLayer")
            }
            return preview
        }
    }
}
