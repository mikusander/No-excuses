import SwiftUI

/// Modalità libera (equivalente nativo iOS di `RepCounterPage.tsx`):
/// contatore ripetizioni libero (manuale, Fotocamera AI o Sensore Movimento) + log serie + timer recupero rapido / cronometro.
/// Nessun pulsante `-15s`/`+15s` né `-`/`+` di modifica parametri: i valori si impostano da tastiera o preset.
struct FreeModeView: View {
    private enum FreeTimerMode: String, CaseIterable, Identifiable {
        case rest
        case stopwatch

        var id: String { rawValue }

        var title: String {
            switch self {
            case .rest: return "Recupero"
            case .stopwatch: return "Cronometro"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var count: Int = 0
    @State private var targetReps: Int = 0
    @State private var completedSets: [Int] = []
    @State private var isRepCounterPresented = false
    @State private var isTargetAlertPresented = false
    @State private var targetDraft = ""

    // Modalità Timer
    @State private var timerMode: FreeTimerMode = .rest

    // Timer Recupero Rapido
    @State private var restTotalSeconds: Int = 60
    @State private var restRemainingSeconds: Int = 60
    @State private var restEndDate: Date?
    @State private var isRestRunning: Bool = false
    @State private var tickerTask: Task<Void, Never>?
    @State private var lastCountdownBeepSecond: Int?

    // Cronometro Libero
    @State private var stopwatchElapsedSeconds: Int = 0
    @State private var stopwatchStartDate: Date?
    @State private var stopwatchAccumulatedSeconds: TimeInterval = 0
    @State private var isStopwatchRunning: Bool = false
    @State private var stopwatchTask: Task<Void, Never>?

    // Feedback Reset Toast
    @State private var resetToastMessage: String?
    @State private var resetToastTask: Task<Void, Never>?

    private let restPresets = [30, 60, 90, 120]

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                GeometryReader { proxy in
                    let isLandscape = proxy.size.width > proxy.size.height

                    ScrollView {
                        if isLandscape {
                            HStack(alignment: .top, spacing: 16) {
                                repCounterCard
                                    .frame(maxWidth: .infinity)
                                timerCard
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        } else {
                            VStack(spacing: 20) {
                                repCounterCard
                                timerCard
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                if let message = resetToastMessage {
                    Label(message, systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .liquidGlassPill(tint: AppTheme.Semantic.rest, interactive: false)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("Modalità libera")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                PhoneOrientationDelegate.allowLandscape(true)
                UIApplication.shared.isIdleTimerDisabled = AppPreferences.shared.keepScreenAwakeDuringWorkout
                Task { await WorkoutNotificationManager.shared.requestAuthorizationIfNeeded() }
            }
            .onDisappear {
                PhoneOrientationDelegate.allowLandscape(false)
                UIApplication.shared.isIdleTimerDisabled = false
                stopRest()
                stopStopwatch()
                resetToastTask?.cancel()
                resetToastTask = nil
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") {
                        stopRest()
                        stopStopwatch()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .fontWeight(.semibold)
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
                    .animation(reduceMotion ? nil : .snappy, value: count)
                if targetReps > 0 {
                    Text("/ \(targetReps)")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                }
            }
            .padding(.vertical, 4)

            HStack(spacing: 12) {
                Button {
                    Haptics.light()
                    count = 0
                } label: {
                    Label("Azzera", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(height: 44)
                        .padding(.horizontal, 16)
                }
                .appleSecondaryButtonStyle()

                Button {
                    incrementCount()
                } label: {
                    Label("Conta Rep", systemImage: "hand.tap.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .applePrimaryButtonStyle()
            }

            Button {
                completeSetAndStartRest()
            } label: {
                Label("Completa Set & Avvia Recupero", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.Semantic.restDeep)
            .foregroundStyle(.white)
            .clipShape(Capsule())
            .pressScaleButtonStyle()

            if !completedSets.isEmpty {
                HStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(completedSets.enumerated()), id: \.offset) { index, reps in
                                Text(reps > 0 ? "Set \(index + 1): \(reps)" : "Set \(index + 1)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(AppTheme.secondarySurface, in: Capsule())
                            }
                        }
                    }

                    Button("Svuota") {
                        Haptics.light()
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                            completedSets.removeAll()
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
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

    // MARK: - Card Timer (Recupero / Cronometro)

    private var timerCard: some View {
        VStack(spacing: 16) {
            HStack {
                Label(
                    timerMode == .rest ? "Recupero Rapido" : "Cronometro",
                    systemImage: timerMode == .rest ? "timer" : "stopwatch"
                )
                .font(.headline)
                .foregroundStyle(.white)
                Spacer()
            }

            Picker("Modalità timer", selection: $timerMode) {
                ForEach(FreeTimerMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if timerMode == .rest {
                restTimerSection
            } else {
                stopwatchSection
            }
        }
        .padding(20)
        .fitnessCard(cornerRadius: 28)
    }

    // MARK: - Sezione Recupero Rapido

    private var restTimerSection: some View {
        let ratio =
            restTotalSeconds > 0
            ? min(1.0, max(0.0, Double(restRemainingSeconds) / Double(restTotalSeconds)))
            : 0
        let isUrgent = isRestRunning && restRemainingSeconds > 0 && restRemainingSeconds <= 3

        return VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(
                        AppTheme.Semantic.rest,
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: AppTheme.Semantic.rest.opacity(isRestRunning ? 0.38 : 0.16), radius: isUrgent ? 14 : 9)
                    .animation(reduceMotion ? nil : .linear(duration: 0.2), value: ratio)
                VStack(spacing: 4) {
                    Text(formatDuration(restRemainingSeconds))
                        .font(.system(size: 46, weight: .black, design: .monospaced))
                        .foregroundStyle(isRestRunning ? .white : AppTheme.subtleText)
                        .contentTransition(.numericText(countsDown: true))
                        .scaleEffect(isUrgent && !reduceMotion ? 1.06 : 1.0)
                        .animation(
                            isUrgent && !reduceMotion
                                ? .easeInOut(duration: 0.45).repeatForever(autoreverses: true)
                                : .default,
                            value: isUrgent
                        )
                    Text(isRestRunning ? "In pausa al tocco" : "Tocca per avviare")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .frame(width: 176, height: 176)
            .timerGestures(
                toggle: { toggleRest() },
                reset: { resetRestWithFeedback() }
            )

            Text("Tocca: pausa/avvia · Tieni premuto: azzera")
                .font(.caption2)
                .foregroundStyle(AppTheme.subtleText)

            LiquidGlassContainer(spacing: 8) {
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
                                .background {
                                    if isSelected {
                                        Capsule().fill(AppTheme.Semantic.rest)
                                    }
                                }
                                .modifier(FreeModeChipGlassModifier(isSelected: isSelected))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !isRestRunning {
                DurationInputRow(
                    title: "Durata personalizzata",
                    seconds: Binding(
                        get: { restTotalSeconds },
                        set: {
                            let safe = max(1, $0)
                            restTotalSeconds = safe
                            restRemainingSeconds = safe
                        }
                    ),
                    minSeconds: 1
                )
                .padding(.horizontal, 4)
            }

            HStack(spacing: 12) {
                Button {
                    resetRestWithFeedback()
                } label: {
                    Label("Azzera", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(height: 44)
                        .padding(.horizontal, 16)
                }
                .appleSecondaryButtonStyle()

                Button {
                    toggleRest()
                } label: {
                    Label(isRestRunning ? "Pausa" : "Avvia", systemImage: isRestRunning ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .applePrimaryButtonStyle()
            }
        }
    }

    // MARK: - Sezione Cronometro

    private var stopwatchSection: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(
                        isStopwatchRunning ? AppTheme.accent : Color.white.opacity(0.14),
                        lineWidth: 10
                    )
                    .shadow(color: AppTheme.accent.opacity(isStopwatchRunning ? 0.35 : 0), radius: 10)
                VStack(spacing: 4) {
                    Text(formatDuration(stopwatchElapsedSeconds))
                        .font(.system(size: 46, weight: .black, design: .monospaced))
                        .foregroundStyle(isStopwatchRunning || stopwatchElapsedSeconds > 0 ? .white : AppTheme.subtleText)
                        .contentTransition(.numericText())
                    Text(isStopwatchRunning ? "In esecuzione" : "Cronometro libero")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .frame(width: 176, height: 176)
            .timerGestures(
                toggle: { toggleStopwatch() },
                reset: { resetStopwatchWithFeedback() }
            )

            Text("Tocca: pausa/avvia · Tieni premuto: azzera")
                .font(.caption2)
                .foregroundStyle(AppTheme.subtleText)

            HStack(spacing: 12) {
                Button {
                    resetStopwatchWithFeedback()
                } label: {
                    Label("Azzera", systemImage: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(height: 44)
                        .padding(.horizontal, 16)
                }
                .appleSecondaryButtonStyle()

                Button {
                    toggleStopwatch()
                } label: {
                    Label(isStopwatchRunning ? "Pausa" : "Avvia", systemImage: isStopwatchRunning ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .applePrimaryButtonStyle()
            }
        }
    }

    // MARK: - Logica Contatore & Set

    private func incrementCount() {
        Haptics.medium()
        count += 1
        WorkoutVoiceCoach.shared.speakRepNumber(count)
        if targetReps > 0 && count == targetReps {
            Haptics.success()
            WorkoutVoiceCoach.shared.speakCue("Obiettivo raggiunto!", delay: 0.35)
        }
    }

    private func completeSetAndStartRest() {
        Haptics.success()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            completedSets.append(count)
            count = 0
        }
        stopStopwatch()
        timerMode = .rest
        startRestFromTotal()
    }

    // MARK: - Logica Recupero Rapido

    private func startRestFromTotal() {
        stopRest()
        let secs = max(1, restTotalSeconds)
        restRemainingSeconds = secs
        let end = Date().addingTimeInterval(TimeInterval(secs))
        restEndDate = end
        isRestRunning = true
        lastCountdownBeepSecond = nil
        WorkoutNotificationManager.shared.scheduleTimerNotification(
            title: "Recupero terminato",
            body: "Torna alla prossima serie!",
            fireDate: end,
            identifier: WorkoutNotificationManager.freeModeIdentifier
        )
        startTicker()
    }

    private func toggleRest() {
        Haptics.light()
        if isRestRunning {
            if let end = restEndDate {
                restRemainingSeconds = max(0, Int(ceil(end.timeIntervalSinceNow)))
            }
            stopRest()
        } else {
            let secs = restRemainingSeconds > 0 ? restRemainingSeconds : restTotalSeconds
            restRemainingSeconds = secs
            let end = Date().addingTimeInterval(TimeInterval(secs))
            restEndDate = end
            isRestRunning = true
            lastCountdownBeepSecond = nil
            WorkoutNotificationManager.shared.scheduleTimerNotification(
                title: "Recupero terminato",
                body: "Torna alla prossima serie!",
                fireDate: end,
                identifier: WorkoutNotificationManager.freeModeIdentifier
            )
            startTicker()
        }
    }

    private func resetRestWithFeedback() {
        Haptics.heavy()
        stopRest()
        restRemainingSeconds = restTotalSeconds
        showResetToast("Recupero azzerato")
    }

    private func stopRest() {
        isRestRunning = false
        restEndDate = nil
        lastCountdownBeepSecond = nil
        tickerTask?.cancel()
        tickerTask = nil
        WorkoutNotificationManager.shared.cancelTimerNotification(
            identifier: WorkoutNotificationManager.freeModeIdentifier
        )
    }

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { @MainActor in
            while !Task.isCancelled && isRestRunning {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, isRestRunning, let end = restEndDate else { break }
                let rem = max(0, Int(ceil(end.timeIntervalSinceNow)))
                restRemainingSeconds = rem
                if rem > 0 && rem <= 3 && rem != lastCountdownBeepSecond {
                    lastCountdownBeepSecond = rem
                    WorkoutAudioManager.shared.playCountdownTick(secondsLeft: rem)
                }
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

    // MARK: - Logica Cronometro

    private func toggleStopwatch() {
        Haptics.light()
        if isStopwatchRunning {
            if let start = stopwatchStartDate {
                stopwatchAccumulatedSeconds += max(0, Date().timeIntervalSince(start))
                stopwatchElapsedSeconds = Int(floor(stopwatchAccumulatedSeconds))
            }
            stopwatchStartDate = nil
            isStopwatchRunning = false
            stopwatchTask?.cancel()
            stopwatchTask = nil
        } else {
            stopwatchStartDate = Date()
            isStopwatchRunning = true
            startStopwatchTicker()
        }
    }

    private func resetStopwatchWithFeedback() {
        Haptics.heavy()
        stopStopwatch()
        stopwatchAccumulatedSeconds = 0
        stopwatchElapsedSeconds = 0
        showResetToast("Cronometro azzerato")
    }

    private func stopStopwatch() {
        if let start = stopwatchStartDate {
            stopwatchAccumulatedSeconds += max(0, Date().timeIntervalSince(start))
            stopwatchElapsedSeconds = Int(floor(stopwatchAccumulatedSeconds))
        }
        isStopwatchRunning = false
        stopwatchStartDate = nil
        stopwatchTask?.cancel()
        stopwatchTask = nil
    }

    private func startStopwatchTicker() {
        stopwatchTask?.cancel()
        stopwatchTask = Task { @MainActor in
            while !Task.isCancelled && isStopwatchRunning {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, isStopwatchRunning, let start = stopwatchStartDate else { break }
                let elapsed = stopwatchAccumulatedSeconds + max(0, Date().timeIntervalSince(start))
                stopwatchElapsedSeconds = Int(floor(elapsed))
            }
        }
    }

    // MARK: - Toast Feedback

    private func showResetToast(_ message: String) {
        resetToastTask?.cancel()
        withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) {
            resetToastMessage = message
        }
        resetToastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                resetToastMessage = nil
            }
        }
    }
}

private struct FreeModeChipGlassModifier: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content
        } else {
            content.liquidGlassPill(interactive: false)
        }
    }
}
