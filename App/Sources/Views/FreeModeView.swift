import SwiftUI

/// Free Mode (equivalente nativo iOS di `RepCounterPage.tsx`):
/// contatore ripetizioni libero (manuale, Fotocamera AI o Sensore Movimento) + timer recupero rapido.
struct FreeModeView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var count: Int = 0
    @State private var targetReps: Int = 0
    @State private var isRepCounterPresented = false
    @State private var isTargetAlertPresented = false
    @State private var targetDraft = ""

    // Timer Recupero Rapido
    @State private var restTotalSeconds: Int = 60
    @State private var restRemainingSeconds: Int = 60
    @State private var restEndDate: Date?
    @State private var isRestRunning: Bool = false
    @State private var tickerTask: Task<Void, Never>?

    private let restPresets = [30, 60, 90, 120]

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        repCounterCard
                        restTimerCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("Free Mode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") {
                        stopRest()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $isRepCounterPresented) {
                RepCounterSheet(
                    exerciseName: "Allenamento Libero",
                    targetReps: targetReps
                ) { recorded in
                    count = recorded
                    if targetReps > 0 && recorded >= targetReps {
                        Haptics.success()
                        WorkoutVoiceCoach.shared.speakCue("Obiettivo raggiunto!")
                    }
                }
            }
            .alert("Obiettivo Ripetizioni", isPresented: $isTargetAlertPresented) {
                TextField("Es. 12 (0 = libero)", text: $targetDraft)
                    .keyboardType(.numberPad)
                Button("Annulla", role: .cancel) {}
                Button("Salva") {
                    let parsed = Int(targetDraft.trimmingCharacters(in: .whitespaces)) ?? 0
                    targetReps = max(0, parsed)
                }
            }
            .onDisappear {
                tickerTask?.cancel()
                tickerTask = nil
            }
        }
    }

    // MARK: - Contatore Reps

    private var repCounterCard: some View {
        VStack(spacing: 16) {
            HStack {
                Label("Contatore", systemImage: "figure.strengthtraining.traditional")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    targetDraft = targetReps > 0 ? "\(targetReps)" : ""
                    isTargetAlertPresented = true
                } label: {
                    Text(targetReps > 0 ? "Target: \(targetReps)" : "Imposta target")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(targetReps > 0 ? AppTheme.accent : AppTheme.subtleText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .liquidGlassPill(tint: targetReps > 0 ? AppTheme.accent : nil)
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count)")
                    .font(.system(size: 76, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: count)
                if targetReps > 0 {
                    Text("/ \(targetReps)")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }
            }
            .padding(.vertical, 4)

            LiquidGlassContainer(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        Haptics.light()
                        count = max(0, count - 1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.title3.weight(.bold))
                            .frame(width: 56, height: 48)
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        Haptics.light()
                        count = 0
                    } label: {
                        Text("Reset")
                            .font(.subheadline.weight(.semibold))
                            .frame(height: 48)
                            .padding(.horizontal, 18)
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        incrementCount()
                    } label: {
                        Image(systemName: "plus")
                            .font(.title3.weight(.bold))
                            .frame(width: 56, height: 48)
                    }
                    .applePrimaryButtonStyle()
                }
            }

            Button {
                Haptics.medium()
                isRepCounterPresented = true
            } label: {
                Label("Apri Fotocamera AI / Sensore", systemImage: "camera.viewfinder")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .appleSecondaryButtonStyle()
        }
        .padding(20)
        .fitnessCard(cornerRadius: 28)
    }

    // MARK: - Timer Recupero Rapido

    private var restTimerCard: some View {
        let ratio = restTotalSeconds > 0
            ? min(1.0, max(0.0, Double(restRemainingSeconds) / Double(restTotalSeconds)))
            : 0

        return VStack(spacing: 16) {
            HStack {
                Label("Recupero Rapido", systemImage: "timer")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
            }

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(AppTheme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: ratio)
                Text(formatDuration(restRemainingSeconds))
                    .font(.system(size: 46, weight: .black, design: .monospaced))
                    .foregroundStyle(isRestRunning ? .white : AppTheme.subtleText)
                    .contentTransition(.numericText(countsDown: true))
            }
            .frame(width: 170, height: 170)

            HStack(spacing: 8) {
                ForEach(restPresets, id: \.self) { secs in
                    let isSelected = restTotalSeconds == secs && !isRestRunning
                    Button {
                        Haptics.light()
                        stopRest()
                        restTotalSeconds = secs
                        restRemainingSeconds = secs
                    } label: {
                        Text(secs >= 60 ? "\(secs / 60)'" + (secs % 60 > 0 ? "\(secs % 60)\"" : "") : "\(secs)s")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(isSelected ? .black : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .liquidGlassPill(tint: isSelected ? AppTheme.accent : nil)
                    }
                    .buttonStyle(.plain)
                }
            }

            LiquidGlassContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        adjustRest(by: -15)
                    } label: {
                        Text("-15s")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                    }
                    .appleSecondaryButtonStyle()

                    Button {
                        toggleRest()
                    } label: {
                        Label(isRestRunning ? "Pausa" : "Avvia", systemImage: isRestRunning ? "pause.fill" : "play.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .applePrimaryButtonStyle()

                    Button {
                        adjustRest(by: 15)
                    } label: {
                        Text("+15s")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                    }
                    .appleSecondaryButtonStyle()
                }
            }
        }
        .padding(20)
        .fitnessCard(cornerRadius: 28)
    }

    // MARK: - Logica

    private func incrementCount() {
        Haptics.medium()
        count += 1
        WorkoutVoiceCoach.shared.speakRepNumber(count)
        if targetReps > 0 && count == targetReps {
            Haptics.success()
            WorkoutVoiceCoach.shared.speakCue("Obiettivo raggiunto!", delay: 0.35)
        }
    }

    private func toggleRest() {
        Haptics.light()
        if isRestRunning {
            if let end = restEndDate {
                restRemainingSeconds = max(0, Int(ceil(end.timeIntervalSinceNow)))
            }
            restEndDate = nil
            isRestRunning = false
            tickerTask?.cancel()
            tickerTask = nil
        } else {
            let secs = restRemainingSeconds > 0 ? restRemainingSeconds : restTotalSeconds
            restRemainingSeconds = secs
            restEndDate = Date().addingTimeInterval(TimeInterval(secs))
            isRestRunning = true
            startTicker()
        }
    }

    private func adjustRest(by delta: Int) {
        Haptics.light()
        let updated = max(5, restRemainingSeconds + delta)
        restRemainingSeconds = updated
        restTotalSeconds = max(restTotalSeconds, updated)
        if isRestRunning {
            restEndDate = Date().addingTimeInterval(TimeInterval(updated))
        }
    }

    private func stopRest() {
        isRestRunning = false
        restEndDate = nil
        tickerTask?.cancel()
        tickerTask = nil
    }

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor in
            while !Task.isCancelled && isRestRunning {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, isRestRunning, let end = restEndDate else { break }
                let rem = max(0, Int(ceil(end.timeIntervalSinceNow)))
                restRemainingSeconds = rem
                if rem <= 0 {
                    stopRest()
                    restRemainingSeconds = restTotalSeconds
                    WorkoutAudioManager.shared.playTimerFinishedBeep()
                    WorkoutVoiceCoach.shared.speakCue("Recupero terminato.", delay: 0.5)
                    break
                }
            }
        }
    }
}
