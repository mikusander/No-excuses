import Charts
import SwiftUI

struct PeriodicReportSheet: View {
    let specificMonth: Date?

    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPeriod: ReportPeriod = .days30
    @State private var report: PeriodicReportData?
    @State private var expandedMuscleGroup: MuscleGroup?

    init(specificMonth: Date? = nil) {
        self.specificMonth = specificMonth
    }

    private struct ReportKey: Hashable {
        var period: ReportPeriod
        var monthTimeInterval: Int?
        var revision: UInt
    }

    private var navigationTitleText: String {
        if let specificMonth {
            let title = specificMonth.formatted(
                .dateTime.month(.wide).year().locale(Locale(identifier: "it_IT"))
            ).capitalized
            return "Report \(title)"
        }
        return "Report Periodico"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if specificMonth == nil {
                            Picker("Periodo", selection: $selectedPeriod) {
                                ForEach(ReportPeriod.allCases) { period in
                                    Text(period.shortLabel).tag(period)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        if let currentReport = report {
                            HStack {
                                Label(currentReport.dateRangeLabel, systemImage: "calendar")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.subtleText)
                                Spacer()
                            }

                            kpiGrid(report: currentReport)

                            weekdayChartCard(report: currentReport)

                            if !currentReport.muscleBreakdown.isEmpty {
                                muscleBreakdownCard(report: currentReport)
                            }

                            if !currentReport.personalRecords.isEmpty {
                                personalRecordsCard(report: currentReport)
                            }

                            if !currentReport.topExercises.isEmpty {
                                topExercisesCard(report: currentReport)
                            }

                            insightsCard(report: currentReport)
                        } else {
                            ProgressView("Elaborazione del report…").padding(.top, 40)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .task(
                id: ReportKey(
                    period: selectedPeriod,
                    monthTimeInterval: specificMonth.map { Int($0.timeIntervalSince1970) },
                    revision: historyStore.revision
                )
            ) {
                let snapshot = historyStore.runs
                let period = selectedPeriod
                let targetMonth = specificMonth
                report = nil
                expandedMuscleGroup = nil
                let result = await Task.detached(priority: .userInitiated) {
                    if let targetMonth {
                        return PeriodicReportEngine.generateMonthReport(from: snapshot, month: targetMonth)
                    }
                    return PeriodicReportEngine.generateReport(from: snapshot, period: period)
                }.value
                if !Task.isCancelled { report = result }
            }
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let report {
                        ShareLink(item: report.shareableSummary) {
                            Label("Condividi report", systemImage: "square.and.arrow.up")
                        }
                        .tint(AppTheme.accent)
                    }
                }
            }
        }
    }

    // MARK: - KPI Grid

    private func kpiGrid(report: PeriodicReportData) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            reportKpiCard(
                title: "Sessioni",
                value: "\(report.sessionsCount)",
                subtitle: "\(report.activeDaysCount) giorni attivi",
                deltaText: report.sessionsDelta.map { d in d >= 0 ? "+\(d)" : "\(d)" },
                deltaPositive: (report.sessionsDelta ?? 0) >= 0
            )
            reportKpiCard(
                title: "Durata Totale",
                value: formatDurationCompact(report.totalDurationSeconds),
                subtitle: report.averageDurationSeconds > 0
                    ? "Media \(formatDurationCompact(report.averageDurationSeconds))"
                    : "Nessuna durata",
                deltaText: percentLabel(report.durationDeltaPercent),
                deltaPositive: (report.durationDeltaPercent ?? 0) >= 0
            )
            reportKpiCard(
                title: "Volume Stimato",
                value: PeriodicReportEngine.formatVolumeKg(report.totalVolumeKg),
                subtitle: "\(report.totalSets) serie totali",
                deltaText: percentLabel(report.volumeDeltaPercent),
                deltaPositive: (report.volumeDeltaPercent ?? 0) >= 0
            )
            reportKpiCard(
                title: "Media Settimanale",
                value: "\(PeriodicReportEngine.formatWeeklyAverage(report.weeklyAverageSessions))/sett.",
                subtitle: report.personalRecords.isEmpty
                    ? "\(report.activeDaysCount) giorni attivi"
                    : "\(report.personalRecords.count) PR nel periodo",
                deltaText: nil,
                deltaPositive: true
            )
        }
    }

    private func reportKpiCard(
        title: String,
        value: String,
        subtitle: String,
        deltaText: String?,
        deltaPositive: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.subtleText)
                Spacer()
                if let deltaText {
                    Text(deltaText)
                        .font(.caption2.monospacedDigit().weight(.black))
                        .foregroundStyle(deltaPositive ? .green : .red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((deltaPositive ? Color.green : Color.red).opacity(0.16), in: Capsule())
                }
            }
            Text(value)
                .font(.title2.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AppTheme.subtleText)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fitnessCard(cornerRadius: 18)
    }

    // MARK: - Grafico Settimanale

    private func weekdayChartCard(report: PeriodicReportData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Frequenza per Giorno")
                .font(.headline)
                .foregroundStyle(.white)

            Chart(report.weekdayDistribution) { item in
                BarMark(
                    x: .value("Giorno", item.label),
                    y: .value("Sessioni", item.count)
                )
                .foregroundStyle(item.count > 0 ? AppTheme.accent : AppTheme.secondarySurface)
                .cornerRadius(6)
                .annotation(position: .top) {
                    if item.count > 0 {
                        Text("\(item.count)")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel()
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .foregroundStyle(AppTheme.subtleText)
                }
            }
            .frame(height: 170)
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20)
    }

    // MARK: - Grafico Gruppi Muscolari Interattivo

    private func muscleBreakdownCard(report: PeriodicReportData) -> some View {
        let maxSets = max(1, report.muscleBreakdown.map(\.sets).max() ?? 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Distribuzione Gruppi Muscolari")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Text("Tocca un gruppo")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.subtleText)
            }

            VStack(spacing: 10) {
                ForEach(report.muscleBreakdown) { item in
                    let isExpanded = expandedMuscleGroup == item.id
                    let fraction = max(0.06, min(1.0, Double(item.sets) / Double(maxSets)))

                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            guard !item.exercises.isEmpty else { return }
                            Haptics.selection()
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                                expandedMuscleGroup = isExpanded ? nil : item.id
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Image(systemName: item.id.systemImage)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.accent)
                                        .frame(width: 20)
                                    Text(item.id.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("\(item.sets) serie · \(Int(item.sharePercent.rounded()))%")
                                        .font(.caption.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(AppTheme.subtleText)
                                    if !item.exercises.isEmpty {
                                        Image(systemName: "chevron.down")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(AppTheme.subtleText)
                                            .rotationEffect(.degrees(isExpanded ? 180 : 0))
                                    }
                                }

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(AppTheme.secondarySurface)
                                        Capsule()
                                            .fill(isExpanded ? AppTheme.accentLight : AppTheme.accent)
                                            .frame(width: geo.size.width * fraction)
                                    }
                                }
                                .frame(height: 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if isExpanded && !item.exercises.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(item.exercises) { ex in
                                    HStack {
                                        Text(ex.name)
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.9))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(ex.sets) serie")
                                            .font(.caption.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(AppTheme.accentLight)
                                    }
                                }
                            }
                            .padding(.leading, 28)
                            .padding(.trailing, 4)
                            .padding(.vertical, 8)
                            .background(
                                AppTheme.secondarySurface.opacity(0.55),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20)
    }

    // MARK: - Personal Records

    private func personalRecordsCard(report: PeriodicReportData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Record Personali nel Periodo", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(report.personalRecords) { pr in
                HStack {
                    Image(systemName: "trophy.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pr.exerciseName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(pr.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT"))))
                            .font(.caption2)
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    Spacer()
                    Text(pr.label)
                        .font(.caption.monospacedDigit().weight(.black))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AppTheme.accent, in: Capsule())
                }
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20)
    }

    // MARK: - Top Esercizi

    private func topExercisesCard(report: PeriodicReportData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Esercizi più Eseguiti")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(Array(report.topExercises.enumerated()), id: \.element.id) { idx, item in
                HStack(spacing: 12) {
                    Text("\(idx + 1)")
                        .font(.caption.monospacedDigit().weight(.black))
                        .foregroundStyle(AppTheme.accent)
                        .frame(width: 24, height: 24)
                        .background(AppTheme.accent.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text("\(item.sessions) \(item.sessions == 1 ? "sessione" : "sessioni") · \(item.totalSets) serie")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.subtleText)
                    }
                    Spacer()
                    if let bestW = item.bestWeightKg, bestW > 0 {
                        Text(formatWeight(bestW))
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(AppTheme.accentLight)
                    }
                }
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20)
    }

    // MARK: - Insight Automatici

    private func insightsCard(report: PeriodicReportData) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Insight Automatici", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(Array(report.insights.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 8) {
                    Circle()
                        .fill(AppTheme.accent)
                        .frame(width: 6, height: 6)
                        .padding(.top, 6)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 20, borderColor: AppTheme.accent.opacity(0.25))
    }

    private func percentLabel(_ value: Double?) -> String? {
        guard let value, value.isFinite else { return nil }
        let rounded = Int(value.rounded())
        return rounded >= 0 ? "+\(rounded)%" : "\(rounded)%"
    }
}
