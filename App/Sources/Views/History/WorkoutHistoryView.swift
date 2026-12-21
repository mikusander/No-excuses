import SwiftUI

struct WorkoutHistoryView: View {
    let userId: String

    @Environment(HistoryStore.self) private var historyStore
    @Environment(SchedeStore.self) private var schedeStore
    @Environment(HomeStore.self) private var homeStore
    @Environment(WorkoutSyncManager.self) private var syncManager
    @Environment(NetworkMonitor.self) private var networkMonitor

    @State private var isReportPresented = false
    @State private var pendingDeleteRun: WorkoutRunDetail?
    @State private var actionError: String?

    private let filterOptions: [(label: String, days: Int?)] = [
        ("Tutti", nil),
        ("7g", 7),
        ("30g", 30),
        ("90g", 90),
    ]

    var body: some View {
        @Bindable var bindableHistory = historyStore
        let groups = historyStore.runsGroupedByMonth

        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if !networkMonitor.isOnline || syncManager.totalPendingCount > 0 {
                            SyncStatusBanner(userId: userId)
                        }

                        analyticsQuickAccessSection

                        filterChipsBar

                        if let error = actionError ?? historyStore.errorMessage {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        if historyStore.runs.isEmpty && historyStore.isLoading {
                            ProgressView("Caricamento storico...")
                                .tint(AppTheme.accent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 48)
                        } else if historyStore.runs.isEmpty {
                            ContentUnavailableView(
                                "Nessun Allenamento",
                                systemImage: "calendar.badge.clock",
                                description: Text(
                                    "Completa la tua prima sessione per vedere qui lo storico, i grafici trend e i report periodici.")
                            )
                            .padding(.top, 24)
                        } else if groups.isEmpty {
                            ContentUnavailableView(
                                "Nessun Risultato",
                                systemImage: "magnifyingglass",
                                description: Text("Prova a cambiare filtro periodo o termine di ricerca.")
                            )
                            .padding(.top, 24)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 20) {
                                ForEach(groups, id: \.title) { group in
                                    LazyVStack(alignment: .leading, spacing: 10) {
                                        HStack {
                                            Text(group.title)
                                                .font(.headline.weight(.bold))
                                                .foregroundStyle(.white)
                                            Spacer()
                                            Text("\(group.runs.count)")
                                                .font(.caption.monospacedDigit().weight(.bold))
                                                .foregroundStyle(AppTheme.subtleText)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(AppTheme.secondarySurface, in: Capsule())
                                        }
                                        .padding(.horizontal, 4)

                                        ForEach(group.runs) { run in
                                            HStack(spacing: 8) {
                                                NavigationLink {
                                                    WorkoutHistoryDetailView(userId: userId, runId: run.id)
                                                } label: {
                                                    HistoryRunRowCard(run: run)
                                                }
                                                .buttonStyle(.plain)
                                                .contextMenu {
                                                    Button(role: .destructive) {
                                                        pendingDeleteRun = run
                                                    } label: {
                                                        Label("Elimina sessione", systemImage: "trash")
                                                    }
                                                }

                                                Button {
                                                    Haptics.warning()
                                                    pendingDeleteRun = run
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.caption.weight(.semibold))
                                                        .foregroundStyle(AppTheme.subtleText)
                                                        .frame(width: 34, height: 34)
                                                        .background(AppTheme.card, in: Circle())
                                                        .overlay(Circle().strokeBorder(AppTheme.cardBorder, lineWidth: 0.75))
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel("Elimina \(run.displayName)")
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .modifier(PhoneBarScroll())
                .refreshable {
                    await syncManager.syncAll(
                        userId: userId,
                        schedeStore: schedeStore,
                        homeStore: homeStore,
                        historyStore: historyStore
                    )
                }
            }
            .navigationTitle("Storico")
            .searchable(text: $bindableHistory.searchText, prompt: "Cerca scheda, esercizio o nota")
            .sheet(isPresented: $isReportPresented) {
                PeriodicReportSheet()
            }
            .alert(
                "Elimina allenamento?",
                isPresented: Binding(
                    get: { pendingDeleteRun != nil },
                    set: { if !$0 { pendingDeleteRun = nil } }
                ),
                presenting: pendingDeleteRun
            ) { run in
                Button("Annulla", role: .cancel) {
                    pendingDeleteRun = nil
                }
                Button("Elimina", role: .destructive) {
                    Task { await deleteRun(run) }
                }
            } message: { run in
                Text(
                    "La sessione \"\(run.displayName)\" e le relative note saranno eliminate definitivamente. Se sei offline, la modifica sarà sincronizzata al ritorno della rete."
                )
            }
            .task(id: userId) {
                if historyStore.runs.isEmpty {
                    await historyStore.loadLocalFirst(userId: userId)
                }
            }
        }
    }

    // MARK: - Sezioni UI

    private var analyticsQuickAccessSection: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.light()
                isReportPresented = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ZStack {
                            Circle()
                                .fill(AppTheme.accent.opacity(0.2))
                                .frame(width: 36, height: 36)
                            Image(systemName: "chart.bar.xaxis")
                                .font(.body.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Report periodico")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("Volume, costanza e record")
                            .font(.caption)
                            .foregroundStyle(AppTheme.subtleText)
                            .lineLimit(1)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fitnessCard(
                    cornerRadius: 20,
                    borderColor: AppTheme.accent.opacity(0.28)
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                ExerciseTrendsView()
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.18))
                                .frame(width: 36, height: 36)
                            Image(systemName: "chart.xyaxis.line")
                                .font(.body.weight(.bold))
                                .foregroundStyle(.green)
                        }
                        Spacer()
                        if !historyStore.exerciseTrends.isEmpty {
                            Text("\(historyStore.exerciseTrends.count)")
                                .font(.caption2.monospacedDigit().weight(.black))
                                .foregroundStyle(.green)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.green.opacity(0.16), in: Capsule())
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trend Esercizi")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("Grafici carichi & 1RM")
                            .font(.caption)
                            .foregroundStyle(AppTheme.subtleText)
                            .lineLimit(1)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fitnessCard(cornerRadius: 20)
            }
            .buttonStyle(.plain)
        }
    }

    private var filterChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(filterOptions, id: \.label) { option in
                        let isSelected = historyStore.selectedFilterDays == option.days
                        Button {
                            Haptics.light()
                            historyStore.selectedFilterDays = option.days
                        } label: {
                            Text(option.label)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(isSelected ? .black : .white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background {
                                    if isSelected {
                                        Capsule().fill(AppTheme.accent)
                                    }
                                }
                                .modifier(HistoryChipGlassModifier(isSelected: isSelected))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func deleteRun(_ run: WorkoutRunDetail) async {
        actionError = nil
        do {
            try await historyStore.deleteRun(run, userId: userId)
            syncManager.refreshCounts(userId: userId)
            Haptics.success()
            homeStore.updateDashboard(
                userId: userId, history: historyStore.runs,
                schede: schedeStore.schede, folderState: schedeStore.folderState)
            if NetworkMonitor.shared.isOnline {
                await syncManager.syncAll(userId: userId, schedeStore: schedeStore, homeStore: homeStore, historyStore: historyStore)
            }
        } catch {
            Haptics.error()
            actionError = "Impossibile eliminare la sessione: \(error.localizedDescription)"
        }
        pendingDeleteRun = nil
    }
}

struct HistoryRunRowCard: View {
    let run: WorkoutRunDetail

    var body: some View {
        let stats = PeriodicReportEngine.estimateSetsAndVolume(for: run.exercisesSnapshot)

        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(run.isPendingOfflineSync ? Color.orange.opacity(0.18) : AppTheme.accent.opacity(0.15))
                    .frame(width: 46, height: 46)
                Image(systemName: run.isPendingOfflineSync ? "icloud.and.arrow.up" : "checkmark.circle.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(run.isPendingOfflineSync ? .orange : AppTheme.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(run.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if run.isPendingOfflineSync {
                        Text("In coda")
                            .font(.caption2.weight(.black))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.orange, in: Capsule())
                    }
                }

                if let date = run.executionDate {
                    Text(
                        date.formatted(
                            .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(Locale(identifier: "it_IT"))
                        ).capitalized
                    )
                    .font(.caption)
                    .foregroundStyle(AppTheme.subtleText)
                }

                HStack(spacing: 8) {
                    Label("\(run.exercisesSnapshot.count) es.", systemImage: "list.bullet")
                    if stats.volumeKg > 0 {
                        Text("· \(PeriodicReportEngine.formatVolumeKg(stats.volumeKg))")
                    }
                    if run.hasNotes {
                        Image(systemName: "note.text")
                            .foregroundStyle(AppTheme.accentLight)
                    }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(AppTheme.subtleText)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                if let dur = run.durataTotaleSecondi, dur > 0 {
                    Text(formatDurationCompact(dur))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(AppTheme.accentLight)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AppTheme.secondarySurface, in: Capsule())
                }
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppTheme.subtleText)
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 20)
    }
}

private struct HistoryChipGlassModifier: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content
        } else {
            content.liquidGlassPill(interactive: false)
        }
    }
}
