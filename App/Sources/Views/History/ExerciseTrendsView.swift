import Charts
import SwiftUI

struct ExerciseTrendsView: View {
    private enum TrendSortOrder: String, CaseIterable, Identifiable {
        case recent
        case frequent
        case progress
        case alphabetical

        var id: String { rawValue }

        var title: String {
            switch self {
            case .recent: return "Ultimi eseguiti"
            case .frequent: return "Più frequenti"
            case .progress: return "Miglior progresso %"
            case .alphabetical: return "Alfabetico A–Z"
            }
        }
    }

    @Environment(HistoryStore.self) private var historyStore
    @State private var searchQuery = ""
    @State private var sortOrder: TrendSortOrder = .frequent

    private var filteredTrends: [ExerciseTrendSeries] {
        let q = WorkoutNoteParser.normalizeName(searchQuery)
        let base = q.isEmpty
            ? historyStore.exerciseTrends
            : historyStore.exerciseTrends.filter {
                WorkoutNoteParser.normalizeName($0.displayName).contains(q)
            }

        switch sortOrder {
        case .recent:
            return base.sorted { $0.lastSessionDate > $1.lastSessionDate }
        case .frequent:
            return base.sorted {
                if $0.sessionCount != $1.sessionCount {
                    return $0.sessionCount > $1.sessionCount
                }
                return $0.lastSessionDate > $1.lastSessionDate
            }
        case .progress:
            return base.sorted { lhs, rhs in
                let ld = lhs.deltaPercent ?? -.infinity
                let rd = rhs.deltaPercent ?? -.infinity
                if ld != rd { return ld > rd }
                return lhs.sessionCount > rhs.sessionCount
            }
        case .alphabetical:
            return base.sorted {
                $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
        }
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            if historyStore.exerciseTrends.isEmpty {
                ContentUnavailableView(
                    "Nessun andamento disponibile",
                    systemImage: "chart.xyaxis.line",
                    description: Text("Completa almeno una sessione per monitorare la progressione di carichi, 1RM e ripetizioni.")
                )
            } else if filteredTrends.isEmpty {
                ContentUnavailableView(
                    "Nessun esercizio trovato",
                    systemImage: "magnifyingglass",
                    description: Text("Prova a cercare un altro esercizio.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        HStack {
                            Text("\(filteredTrends.count) esercizi monitorati")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.subtleText)
                            Spacer()
                        }
                        .padding(.horizontal, 4)

                        ForEach(filteredTrends) { series in
                            NavigationLink {
                                ExerciseTrendDetailView(series: series)
                            } label: {
                                ExerciseTrendRowCard(series: series)
                            }
                            .pressScaleButtonStyle()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("Trend Esercizi")
        .searchable(text: $searchQuery, prompt: "Cerca esercizio")
        .toolbar {
            if !historyStore.exerciseTrends.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Ordina per", selection: $sortOrder) {
                            ForEach(TrendSortOrder.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Ordina esercizi")
                }
            }
        }
    }
}

private struct ExerciseTrendRowCard: View {
    let series: ExerciseTrendSeries

    private var sparkValues: [Double] {
        series.points
            .suffix(8)
            .compactMap { $0.value(for: series.primaryMetric) }
            .filter { $0 > 0 }
    }

    private var sparkColor: Color {
        (series.deltaPercent ?? 0) >= 0 ? AppTheme.accent : .red
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(series.isDurationBased ? Color.cyan.opacity(0.16) : AppTheme.accent.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: series.isDurationBased ? "timer" : "dumbbell.fill")
                    .foregroundStyle(series.isDurationBased ? .cyan : AppTheme.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(series.displayName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(series.sessionCount) \(series.sessionCount == 1 ? "sessione" : "sessioni")")
                    Text("·")
                    Text(series.lastSessionDate.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT"))))
                }
                .font(.caption)
                .foregroundStyle(AppTheme.subtleText)
            }

            Spacer(minLength: 6)

            if sparkValues.count >= 2 {
                Chart(Array(sparkValues.enumerated()), id: \.offset) { idx, val in
                    LineMark(
                        x: .value("Index", idx),
                        y: .value("Valore", val)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(sparkColor)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
                .frame(width: 50, height: 24)
                .allowsHitTesting(false)
            }

            VStack(alignment: .trailing, spacing: 4) {
                Text(series.primaryPRBadgeText)
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.secondarySurface, in: Capsule())

                if let delta = series.deltaPercent {
                    DeltaPill(deltaPercent: delta)
                }
            }
        }
        .padding(14)
        .fitnessCard(cornerRadius: 18)
    }
}

// MARK: - Dettaglio Trend Singolo Esercizio

struct ExerciseTrendDetailView: View {
    let series: ExerciseTrendSeries

    @State private var selectedMetric: ExerciseTrendMetric
    @State private var selectedPoint: ExerciseTrendPoint?
    @State private var chartSelectedDate: Date?

    init(series: ExerciseTrendSeries) {
        self.series = series
        self._selectedMetric = State(initialValue: series.primaryMetric)
    }

    private var metricPoints: [(point: ExerciseTrendPoint, value: Double)] {
        series.points.compactMap { point in
            guard let val = point.value(for: selectedMetric), val > 0 else { return nil }
            return (point, val)
        }
    }

    private var bestValue: Double? {
        metricPoints.map(\.value).max()
    }

    private var lastValue: Double? {
        metricPoints.last?.value
    }

    private var averageValue: Double? {
        guard !metricPoints.isEmpty else { return nil }
        return metricPoints.reduce(0.0) { $0 + $1.value } / Double(metricPoints.count)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if series.availableMetrics.count > 1 {
                        Picker("Metrica", selection: $selectedMetric) {
                            ForEach(series.availableMetrics) { metric in
                                Text(metric.shortTitle).tag(metric)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: selectedMetric) { _, _ in
                            selectedPoint = nil
                            chartSelectedDate = nil
                        }
                    }

                    chartCard

                    kpiGrid

                    sessionsHistorySection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(series.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedMetric.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    if let selectedPoint, let v = selectedPoint.value(for: selectedMetric) {
                        Text(
                            "\(selectedPoint.date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT")))) · \(formattedValue(v, metric: selectedMetric))"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accentLight)
                    } else {
                        Text("Trascina sul grafico o tocca una sessione per ispezionarla")
                            .font(.caption)
                            .foregroundStyle(AppTheme.subtleText)
                    }
                }
                Spacer()
                if let delta = series.deltaPercent, selectedMetric == series.primaryMetric {
                    DeltaPill(deltaPercent: delta)
                }
            }

            if metricPoints.isEmpty {
                Text("Nessun dato disponibile per la metrica selezionata.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                Chart {
                    ForEach(metricPoints, id: \.point.id) { item in
                        AreaMark(
                            x: .value("Data", item.point.date),
                            y: .value(selectedMetric.shortTitle, item.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [AppTheme.accent.opacity(0.36), AppTheme.accent.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Data", item.point.date),
                            y: .value(selectedMetric.shortTitle, item.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .foregroundStyle(AppTheme.accent)

                        PointMark(
                            x: .value("Data", item.point.date),
                            y: .value(selectedMetric.shortTitle, item.value)
                        )
                        .symbolSize(selectedPoint?.id == item.point.id ? 95 : 42)
                        .foregroundStyle(selectedPoint?.id == item.point.id ? Color.white : AppTheme.accent)
                    }

                    if let selectedPoint {
                        RuleMark(x: .value("Selezionato", selectedPoint.date))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(Color.white.opacity(0.5))
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: min(5, max(2, metricPoints.count)))) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Color.white.opacity(0.08))
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "it_IT")))
                            .foregroundStyle(AppTheme.subtleText)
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
                .chartXSelection(value: $chartSelectedDate)
                .onChange(of: chartSelectedDate) { _, newDate in
                    guard let newDate, !metricPoints.isEmpty else { return }
                    let nearest = metricPoints.min { lhs, rhs in
                        abs(lhs.point.date.timeIntervalSince(newDate))
                            < abs(rhs.point.date.timeIntervalSince(newDate))
                    }
                    if let nearest, nearest.point.id != selectedPoint?.id {
                        selectedPoint = nearest.point
                        Haptics.selection()
                    }
                }
                .frame(height: 230)
            }
        }
        .padding(16)
        .fitnessCard(cornerRadius: 22)
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            kpiCard(
                label: "Record (PR)",
                value: bestValue.map { formattedValue($0, metric: selectedMetric) } ?? "—",
                accent: true
            )
            kpiCard(
                label: "Ultimo Valore",
                value: lastValue.map { formattedValue($0, metric: selectedMetric) } ?? "—",
                accent: false
            )
            kpiCard(
                label: "Media",
                value: averageValue.map { formattedValue($0, metric: selectedMetric) } ?? "—",
                accent: false
            )
            kpiCard(
                label: "Sessioni",
                value: "\(series.sessionCount)",
                accent: false
            )
        }
    }

    private func kpiCard(label: String, value: String, accent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.subtleText)
            Text(value)
                .font(.title3.monospacedDigit().weight(.bold))
                .foregroundStyle(accent ? AppTheme.accent : .white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .fitnessCard(cornerRadius: 18)
    }

    private var sessionsHistorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cronologia Sessioni")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(series.points.reversed()) { point in
                let isSelected = selectedPoint?.id == point.id
                Button {
                    Haptics.light()
                    if isSelected {
                        selectedPoint = nil
                        chartSelectedDate = nil
                    } else {
                        selectedPoint = point
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(
                                    point.date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "it_IT")))
                                        .capitalized
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                Text("\(point.workoutName) · \(point.setsCount) set")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let val = point.value(for: selectedMetric) {
                                Text(formattedValue(val, metric: selectedMetric))
                                    .font(.subheadline.monospacedDigit().weight(.bold))
                                    .foregroundStyle(isSelected ? AppTheme.accent : .white)
                            }
                        }

                        if let note = point.note, !note.isEmpty {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(AppTheme.subtleText)
                                .lineLimit(2)
                        }
                    }
                    .padding(14)
                    .fitnessCard(
                        cornerRadius: 16,
                        borderColor: isSelected ? AppTheme.accent : AppTheme.cardBorder
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func formattedValue(_ value: Double, metric: ExerciseTrendMetric) -> String {
        switch metric {
        case .weight:
            return formatWeight(value)
        case .estimated1RM:
            return "\(formatNumberIT(value, maxDecimals: 1)) kg"
        case .volume:
            return PeriodicReportEngine.formatVolumeKg(value)
        case .reps:
            return "\(Int(value.rounded())) reps"
        case .duration:
            return formatDuration(Int(value.rounded()))
        }
    }

    private func formatNumberIT(_ value: Double, maxDecimals: Int) -> String {
        value.formatted(
            .number
                .locale(Locale(identifier: "it_IT"))
                .precision(.fractionLength(0...maxDecimals))
        )
    }
}

private struct DeltaPill: View {
    let deltaPercent: Double

    var body: some View {
        let rounded = Int(deltaPercent.rounded())
        let isPositive = rounded > 0
        let isNegative = rounded < 0
        let color: Color = isPositive ? .green : (isNegative ? .red : AppTheme.subtleText)
        let prefix = isPositive ? "+" : ""

        Text("\(prefix)\(rounded)%")
            .font(.caption2.monospacedDigit().weight(.black))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.16), in: Capsule())
    }
}
