import SwiftUI

struct SettingsView: View {
    let userId: String

    @Environment(AuthStore.self) private var authStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor

    @State private var syncFeedback: String?
    @State private var audioManager = WorkoutAudioManager.shared
    @State private var voiceCoach = WorkoutVoiceCoach.shared

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                List {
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
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(AppTheme.card)

                    Section("Allenamento & Audio") {
                        Toggle("Audio e Beep Timer (con ducking)", isOn: $audioManager.isAudioEnabled)
                        Toggle("Coach Vocale (Sintesi Vocale IT)", isOn: $voiceCoach.isVoiceCoachEnabled)
                        if voiceCoach.isVoiceCoachEnabled {
                            Picker("Velocità voce", selection: $voiceCoach.speechRate) {
                                Text("Lenta").tag(Float(0.44))
                                Text("Normale").tag(Float(0.50))
                                Text("Rapida").tag(Float(0.57))
                            }
                            .pickerStyle(.segmented)

                            Button {
                                voiceCoach.testVoice()
                            } label: {
                                Label("Prova voce", systemImage: "waveform")
                            }
                        }
                        LabeledContent("Connessione", value: networkMonitor.connectionLabel)
                    }
                    .listRowBackground(AppTheme.card)

                    Section("Sincronizzazione Offline") {
                        LabeledContent("Schede in cache", value: "\(schedeStore.schede.count)")
                        LabeledContent("Cartelle sincronizzate", value: "\(schedeStore.folders.count)")
                        LabeledContent("Allenamenti in cache", value: "\(max(homeStore.recentRuns.count, historyStore.runs.count))")
                        LabeledContent("Allenamenti in coda", value: "\(syncManager.pendingWorkoutsCount)")
                        LabeledContent("Modifiche schede in coda", value: "\(syncManager.pendingSchedeMutationsCount)")
                        if let lastSync = syncManager.lastSyncDate {
                            LabeledContent("Ultimo sync", value: lastSync.formatted(date: .omitted, time: .shortened))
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
                                    syncFeedback = "Sync parziale: \(err)"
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

                    Section("Informazioni") {
                        LabeledContent("Versione", value: "2.0.0 (Nativo iOS)")
                        LabeledContent("Database", value: "Supabase Cloud")
                        LabeledContent("App Group", value: AppGroupStore.appGroupIdentifier)
                    }
                    .listRowBackground(AppTheme.card)

                    Section {
                        Button(role: .destructive) {
                            Task { await authStore.signOut() }
                        } label: {
                            Label("Esci dall'account", systemImage: "rectangle.portrait.and.arrow.right")
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .listRowBackground(AppTheme.card)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Profilo")
            .onAppear {
                syncManager.refreshCounts(userId: userId)
            }
        }
    }
}
