import SwiftUI

struct SettingsView: View {
    let userId: String

    @Environment(AuthStore.self) private var authStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore

    @State private var isSyncingNow = false
    @State private var syncFeedback: String?
    @State private var audioManager = WorkoutAudioManager.shared
    @State private var pendingOfflineWorkouts = 0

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
                        LabeledContent("In coda offline", value: "\(pendingOfflineWorkouts)")
                    }
                    .listRowBackground(AppTheme.card)

                    Section("Sincronizzazione Offline") {
                        LabeledContent("Schede in cache", value: "\(schedeStore.schede.count)")
                        LabeledContent("Cartelle sincronizzate", value: "\(schedeStore.folders.count)")
                        LabeledContent("Allenamenti in cache", value: "\(homeStore.recentRuns.count)")

                        Button {
                            Task {
                                isSyncingNow = true
                                syncFeedback = nil
                                let flushed = await WorkoutRunRepository.flushOfflineQueue(userId: userId)
                                await schedeStore.loadAndSync(userId: userId)
                                await homeStore.loadDashboard(
                                    userId: userId,
                                    schede: schedeStore.schede,
                                    folderState: schedeStore.folderState
                                )
                                pendingOfflineWorkouts = WorkoutRunRepository.pendingQueueCount(userId: userId)
                                isSyncingNow = false
                                syncFeedback = flushed > 0
                                    ? "Sincronizzati \(flushed) allenamenti dalla coda offline."
                                    : "Sincronizzazione completata."
                                Haptics.success()
                            }
                        } label: {
                            HStack {
                                Label("Sincronizza ora", systemImage: "arrow.triangle.2.circlepath")
                                Spacer()
                                if isSyncingNow {
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .disabled(isSyncingNow)

                        if let syncFeedback {
                            Text(syncFeedback)
                                .font(.caption)
                                .foregroundStyle(.green)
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
                pendingOfflineWorkouts = WorkoutRunRepository.pendingQueueCount(userId: userId)
            }
        }
    }
}
