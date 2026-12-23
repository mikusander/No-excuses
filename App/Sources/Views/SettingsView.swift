import Supabase
import SwiftUI

struct SettingsView: View {
    let userId: String

    @Environment(AuthStore.self) private var authStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor
    @Environment(\.openURL) private var openURL

    @State private var audioManager = WorkoutAudioManager.shared
    @State private var voiceCoach = WorkoutVoiceCoach.shared
    @State private var notificationManager = WorkoutNotificationManager.shared
    @State private var preferences = AppPreferences.shared

    @State private var isEditingName = false
    @State private var nameDraft = ""
    @State private var isSavingName = false
    @State private var nameFeedback: String?
    @State private var notificationWarning: String?
    @State private var isNotificationsDenied = false
    @State private var syncFeedback: String?
    @State private var isResetPasswordPresented = false
    @State private var isSyncInspectorPresented = false
    @State private var isLogoutConfirmPresented = false

    private var appVersionLabel: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                List {
                    // Account & Nome Utente
                    Section("Account") {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(AppTheme.accent.opacity(0.2))
                                    .frame(width: 48, height: 48)
                                Text(String(authStore.displayName.prefix(1)).uppercased())
                                    .font(.title3.weight(.black))
                                    .foregroundStyle(AppTheme.accent)
                            }
                            if isEditingName {
                                VStack(alignment: .leading, spacing: 8) {
                                    TextField("Nome atleta", text: $nameDraft)
                                        .textInputAutocapitalization(.words)
                                        .foregroundStyle(.white)
                                    HStack(spacing: 10) {
                                        Button("Annulla") {
                                            isEditingName = false
                                            nameFeedback = nil
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.subtleText)
                                        Button(isSavingName ? "Salvataggio..." : "Salva") {
                                            Task { await saveUsername() }
                                        }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(AppTheme.accent)
                                        .disabled(isSavingName)
                                    }
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(authStore.displayName)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    if let email = authStore.email {
                                        Text(email)
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.subtleText)
                                    }
                                }
                                Spacer()
                                Button {
                                    nameDraft = authStore.displayName
                                    nameFeedback = nil
                                    isEditingName = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .foregroundStyle(AppTheme.accent)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Modifica nome")
                            }
                        }
                        .padding(.vertical, 4)

                        if let nameFeedback {
                            Text(nameFeedback)
                                .font(.caption)
                                .foregroundStyle(nameFeedback.contains("Errore") ? .red : .green)
                        }

                        Button {
                            Haptics.light()
                            isResetPasswordPresented = true
                        } label: {
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Cambia password")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(networkMonitor.isOnline ? .white : AppTheme.subtleText)
                                        if !networkMonitor.isOnline {
                                            Text("Richiede connessione internet")
                                                .font(.caption2)
                                                .foregroundStyle(AppTheme.subtleText)
                                        }
                                    }
                                } icon: {
                                    Image(systemName: "lock.rotation")
                                        .foregroundStyle(networkMonitor.isOnline ? AppTheme.accent : AppTheme.subtleText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(!networkMonitor.isOnline)
                    }
                    .listRowBackground(AppTheme.card)

                    // Preferenze Allenamento
                    Section("Allenamento") {
                        Stepper(value: $preferences.weeklyGoalDays, in: 1...7) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Obiettivo settimanale")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text(
                                    "\(preferences.weeklyGoalDays) \(preferences.weeklyGoalDays == 1 ? "giorno" : "giorni") / sett."
                                )
                                .font(.caption)
                                .foregroundStyle(AppTheme.accentLight)
                            }
                        }
                        .tint(AppTheme.accent)
                        .onChange(of: preferences.weeklyGoalDays) { _, _ in
                            Haptics.selection()
                            homeStore.refreshWidgetSnapshot()
                        }

                        Toggle(isOn: $preferences.autoStartRestAfterDurationTimer) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Avvio automatico recupero")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Avvia subito il recupero al termine di isometrie e cardio")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .tint(AppTheme.accent)

                        Toggle(isOn: $preferences.keepScreenAwakeDuringWorkout) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Mantieni schermo attivo")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Impedisce il blocco schermo durante workout e modalità libera")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .tint(AppTheme.accent)

                        Toggle(isOn: $preferences.hapticsEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Feedback aptico")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Vibrazioni su pulsanti, timer e traguardi")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .tint(AppTheme.accent)
                    }
                    .listRowBackground(AppTheme.card)

                    // Audio a 3 Modalità (identico alla web app!)
                    Section {
                        ForEach(AudioMode.allCases) { mode in
                            let isSelected = audioManager.audioMode == mode
                            Button {
                                Haptics.medium()
                                Task {
                                    await audioManager.saveAudioModeToCloud(mode, userId: userId)
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: mode.systemImage)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(isSelected ? AppTheme.accent : AppTheme.subtleText)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mode.title)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.white)
                                        Text(mode.description)
                                            .font(.caption)
                                            .foregroundStyle(AppTheme.subtleText)
                                    }

                                    Spacer()

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(AppTheme.accent)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            .contentShape(Rectangle())
                        }

                        if audioManager.audioMode == .full {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Velocità voce")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                Picker("Velocità voce", selection: $voiceCoach.speechRate) {
                                    Text("Lenta").tag(Float(0.43))
                                    Text("Normale").tag(Float(0.47))
                                    Text("Rapida").tag(Float(0.52))
                                }
                                .pickerStyle(.segmented)
                                Text("Voce attiva: \(voiceCoach.selectedVoiceDisplayName)")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                            .padding(.vertical, 2)
                        }

                        Button {
                            audioManager.testAudio()
                        } label: {
                            Label("Testa Audio", systemImage: "play.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    } header: {
                        Text("Audio & Guida Vocale")
                    }
                    .listRowBackground(AppTheme.card)

                    // Importazione
                    Section("Importazione") {
                        NavigationLink("Correzioni salvate") { ImportCorrectionList(userId: userId) }
                    }
                    .listRowBackground(AppTheme.card)

                    // Notifiche iPhone
                    Section("Notifiche iPhone") {
                        Toggle(
                            isOn: Binding(
                                get: { notificationManager.isNotificationsEnabled },
                                set: { newValue in
                                    Task { await updateNotifications(enabled: newValue) }
                                }
                            )
                        ) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Avvisi fine recupero")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Segnale acustico anche a schermo bloccato")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .tint(AppTheme.accent)

                        if let notificationWarning {
                            Text(notificationWarning)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        if isNotificationsDenied {
                            Button {
                                Haptics.light()
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            } label: {
                                Label("Apri Impostazioni iOS", systemImage: "gearshape.arrow.triangle.2.circlepath")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.accent)
                            }
                        }
                    }
                    .listRowBackground(AppTheme.card)

                    // Sincronizzazione Offline
                    Section("Sincronizzazione Offline") {
                        LabeledContent("Connessione", value: networkMonitor.connectionLabel)
                        LabeledContent("Schede / Sessioni in cache", value: "\(schedeStore.schede.count) / \(historyStore.runs.count)")

                        Button {
                            Haptics.light()
                            isSyncInspectorPresented = true
                        } label: {
                            HStack {
                                Label("Coda offline", systemImage: "tray.full")
                                    .foregroundStyle(.white)
                                Spacer()
                                if syncManager.totalPendingCount > 0 {
                                    Text("\(syncManager.totalPendingCount)")
                                        .font(.caption.monospacedDigit().weight(.black))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(.orange, in: Capsule())
                                } else {
                                    Text("Vuota")
                                        .font(.subheadline)
                                        .foregroundStyle(AppTheme.subtleText)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        .buttonStyle(.plain)

                        if let lastSync = syncManager.lastSyncDate {
                            LabeledContent("Ultima sincronizzazione", value: lastSync.formatted(date: .omitted, time: .shortened))
                        }

                        Button {
                            Task {
                                syncFeedback = nil
                                await syncManager.syncAll(
                                    userId: userId,
                                    schedeStore: schedeStore,
                                    homeStore: homeStore,
                                    historyStore: historyStore
                                )
                                if let err = syncManager.lastSyncError {
                                    syncFeedback = "Sincronizzazione incompleta · \(err)"
                                } else {
                                    syncFeedback = "Sincronizzazione completata."
                                    Haptics.success()
                                }
                            }
                        } label: {
                            HStack {
                                Label("Sincronizza ora", systemImage: "arrow.triangle.2.circlepath")
                                Spacer()
                                if syncManager.isSyncing {
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .disabled(syncManager.isSyncing)

                        if let syncFeedback {
                            Text(syncFeedback)
                                .font(.caption)
                                .foregroundStyle(syncManager.lastSyncError == nil ? .green : .orange)
                        }
                    }
                    .listRowBackground(AppTheme.card)

                    // Logout con conferma
                    Section {
                        Button(role: .destructive) {
                            Haptics.warning()
                            isLogoutConfirmPresented = true
                        } label: {
                            Label("Esci dall'account", systemImage: "rectangle.portrait.and.arrow.right")
                                .frame(maxWidth: .infinity, alignment: .center)
                                .fontWeight(.semibold)
                        }
                    }
                    .listRowBackground(AppTheme.card)

                    // Footer versione app
                    Section {
                        Text("No Excuses v\(appVersionLabel)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppTheme.subtleText)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .listRowBackground(Color.clear)
                }
                .modifier(PhoneBarScroll())
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Opzioni")
            .sheet(isPresented: $isResetPasswordPresented) {
                ResetPasswordSheet()
            }
            .sheet(isPresented: $isSyncInspectorPresented) {
                SyncQueueInspectorSheet(userId: userId)
            }
            .alert("Uscire dall'account?", isPresented: $isLogoutConfirmPresented) {
                Button("Annulla", role: .cancel) {}
                Button("Esci", role: .destructive) {
                    Task { await authStore.signOut() }
                }
            } message: {
                if syncManager.totalPendingCount > 0 {
                    Text(
                        "Hai \(syncManager.totalPendingCount) modifiche offline non ancora sincronizzate. Resteranno salvate su questo dispositivo fino al prossimo accesso con questo account. Vuoi uscire comunque?"
                    )
                } else {
                    Text("Vuoi disconnetterti dal tuo account No Excuses?")
                }
            }
            .task {
                syncManager.refreshCounts(userId: userId)
                let status = await notificationManager.checkAuthorizationStatus()
                isNotificationsDenied = (status == .denied)
                if notificationManager.isNotificationsEnabled && status == .denied {
                    notificationWarning = "Permessi negati: abilita le notifiche in Impostazioni iPhone > No Excuses."
                }
            }
        }
    }

    private func saveUsername() async {
        isSavingName = true
        nameFeedback = nil
        defer { isSavingName = false }
        do {
            try await authStore.updateUsername(nameDraft)
            isEditingName = false
            nameFeedback = "Nome aggiornato."
            Haptics.success()
        } catch {
            Haptics.error()
            nameFeedback = "Errore: \(error.localizedDescription)"
        }
    }

    private func updateNotifications(enabled: Bool) async {
        notificationWarning = nil
        notificationManager.isNotificationsEnabled = enabled
        if enabled {
            await notificationManager.requestAuthorizationIfNeeded()
        }
        let status = await notificationManager.checkAuthorizationStatus()
        isNotificationsDenied = (status == .denied)
        if enabled && status == .denied {
            notificationWarning = "Permessi negati: abilita le notifiche in Impostazioni iPhone > No Excuses."
        }
        if NetworkMonitor.shared.isOnline, let client = SupabaseManager.shared.client {
            _ = try? await client.auth.update(user: UserAttributes(data: ["native_notifications_enabled": .bool(enabled)]))
        }
    }
}
