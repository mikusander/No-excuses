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

    @State private var audioManager = WorkoutAudioManager.shared
    @State private var voiceCoach = WorkoutVoiceCoach.shared
    @State private var notificationManager = WorkoutNotificationManager.shared

    @State private var isEditingName = false
    @State private var nameDraft = ""
    @State private var isSavingName = false
    @State private var nameFeedback: String?
    @State private var notificationWarning: String?
    @State private var syncFeedback: String?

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

                    // Notifiche iPhone
                    Section("Importazione") {
                        NavigationLink("Correzioni salvate") { ImportCorrectionList(userId: userId) }
                    }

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

                        if let notificationWarning {
                            Text(notificationWarning)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    .listRowBackground(AppTheme.card)

                    // Sincronizzazione Offline
                    Section("Sincronizzazione Offline") {
                        LabeledContent("Connessione", value: networkMonitor.connectionLabel)
                        LabeledContent("Schede / Sessioni in cache", value: "\(schedeStore.schede.count) / \(historyStore.runs.count)")
                        if syncManager.totalPendingCount > 0 {
                            LabeledContent("In coda offline", value: "\(syncManager.totalPendingCount)")
                        }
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

                    Section {
                        Button(role: .destructive) {
                            Task { await authStore.signOut() }
                        } label: {
                            Label("Esci dall'account", systemImage: "rectangle.portrait.and.arrow.right")
                                .frame(maxWidth: .infinity, alignment: .center)
                                .fontWeight(.semibold)
                        }
                    }
                    .listRowBackground(AppTheme.card)
                }
                .modifier(PhoneBarScroll())
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Opzioni")
            .task {
                syncManager.refreshCounts(userId: userId)
                if notificationManager.isNotificationsEnabled {
                    let status = await notificationManager.checkAuthorizationStatus()
                    if status == .denied {
                        notificationWarning = "Abilita le notifiche in Impostazioni iPhone > No Excuses."
                    }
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
            let status = await notificationManager.checkAuthorizationStatus()
            if status == .denied {
                notificationWarning = "Permessi negati: abilita le notifiche in Impostazioni iPhone > No Excuses."
            }
        }
        if NetworkMonitor.shared.isOnline, let client = SupabaseManager.shared.client {
            _ = try? await client.auth.update(user: UserAttributes(data: ["native_notifications_enabled": .bool(enabled)]))
        }
    }
}
