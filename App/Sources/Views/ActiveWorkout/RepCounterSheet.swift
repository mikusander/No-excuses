import AVFoundation
import SwiftUI

struct RepCounterSheet: View {
    let exerciseName: String
    let targetReps: Int
    let onConfirm: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var service = RepCounterService()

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
        ("rightKnee", "rightAnkle")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                VStack(spacing: 14) {
                    // Selettore modalità
                    Picker("Modalità", selection: Binding(
                        get: { service.mode },
                        set: { service.switchMode($0) }
                    )) {
                        ForEach(RepCounterMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    // Area centrale sensore / fotocamera
                    ZStack {
                        if service.mode == .cameraPose {
                            cameraStageView
                        } else {
                            motionStageView
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 270)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(AppTheme.cardBorder, lineWidth: 1)
                    )
                    .padding(.horizontal, 16)

                    if let error = service.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 16)
                    }

                    // Contatore grande
                    VStack(spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(service.repCount)")
                                .font(.system(size: 64, weight: .black, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .contentTransition(.numericText())
                                .animation(.snappy, value: service.repCount)

                            Text(targetReps > 0 ? "/ \(targetReps)" : "MAX")
                                .font(.title2.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }

                        HStack(spacing: 14) {
                            Button {
                                service.adjustCount(by: -1)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 36)
                                    .background(AppTheme.secondarySurface, in: Capsule())
                            }

                            Button {
                                service.resetCount()
                            } label: {
                                Text("Reset")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.subtleText)
                                    .padding(.horizontal, 14)
                                    .frame(height: 36)
                                    .background(AppTheme.secondarySurface, in: Capsule())
                            }

                            Button {
                                service.adjustCount(by: 1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 36)
                                    .background(AppTheme.secondarySurface, in: Capsule())
                            }
                        }
                    }

                    // Selettore profilo movimento
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(RepExerciseProfile.allCases) { profile in
                                let isSelected = service.profile == profile
                                Button {
                                    Haptics.light()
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

                    Spacer(minLength: 0)

                    // CTA in basso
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
                                .padding(.vertical, 14)
                                .background(AppTheme.secondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .foregroundStyle(.white)
                        }

                        Button {
                            let finalReps = service.repCount
                            service.stop()
                            onConfirm(finalReps)
                            dismiss()
                        } label: {
                            Label("Conferma Set", systemImage: "checkmark.circle.fill")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .foregroundStyle(.black)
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
            .onAppear {
                service.profile = RepExerciseProfile.infer(from: exerciseName)
                service.targetReps = targetReps
                service.onTargetReached = {
                    let finalReps = service.repCount
                    service.stop()
                    onConfirm(finalReps)
                    dismiss()
                }
                service.start()
            }
            .onDisappear {
                service.stop()
            }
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
                    context.stroke(path, with: .color(AppTheme.accent), lineWidth: 3.5)
                }

                for point in pose.joints.values {
                    let pt = screenPoint(point)
                    let rect = CGRect(x: pt.x - 4.5, y: pt.y - 4.5, width: 9, height: 9)
                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                }
            }
            .allowsHitTesting(false)

            // Overlay stato e flip camera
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

                if let status = service.statusMessage {
                    Text(status)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(.bottom, 10)
                }
            }
        }
    }

    private var motionStageView: some View {
        VStack(spacing: 16) {
            phaseBadge

            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 52))
                .foregroundStyle(AppTheme.accent)
                .symbolEffect(.pulse, isActive: service.isRunning)

            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(AppTheme.accent)
                            .frame(width: max(8, geo.size.width * service.motionLevel))
                            .animation(.easeOut(duration: 0.12), value: service.motionLevel)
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
                .fill(service.phase == .eccentric ? .orange : (service.phase == .concentric ? .green : AppTheme.accent))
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
