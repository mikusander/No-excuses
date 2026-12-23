import SwiftUI

struct MonthlyCalendarSheet: View {
    let userId: String
    let activeDateKeys: Set<String>
    let runs: [WorkoutRunSummary]

    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date = Date()
    @State private var selectedDayKey: String?
    @State private var isMonthReportPresented = false

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2
        return cal
    }

    private var runCountsByDayKey: [String: Int] {
        var counts: [String: Int] = [:]
        if !historyStore.runs.isEmpty {
            for run in historyStore.runs {
                guard let date = run.executionDate else { continue }
                let key = SupabaseDateParser.localDayKey(from: date, calendar: calendar)
                counts[key, default: 0] += 1
            }
        } else {
            for run in runs {
                guard let date = run.executionDate else { continue }
                let key = SupabaseDateParser.localDayKey(from: date, calendar: calendar)
                counts[key, default: 0] += 1
            }
        }
        return counts
    }

    private var displayedMonthDurationSeconds: Int {
        runsInDisplayedMonth.reduce(0) { $0 + max(0, $1.durataTotaleSecondi ?? 0) }
    }

    var body: some View {
        let dayCounts = runCountsByDayKey
        let startOfToday = calendar.startOfDay(for: Date())

        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 20) {
                        // Navigazione Mese
                        HStack(spacing: 10) {
                            Button {
                                shiftMonth(by: -1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .liquidGlassCircle()
                            }
                            .pressScaleButtonStyle()
                            .accessibilityLabel("Mese precedente")
                            Spacer()
                            Text(monthTitle)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            if !calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) {
                                Button("Oggi") {
                                    Haptics.light()
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        displayedMonth = Date()
                                    }
                                    selectedDayKey = SupabaseDateParser.localDayKey(from: Date(), calendar: calendar)
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .liquidGlassPill(tint: AppTheme.accent)
                                .pressScaleButtonStyle()
                            }
                            Button {
                                shiftMonth(by: 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .liquidGlassCircle()
                            }
                            .pressScaleButtonStyle()
                            .accessibilityLabel("Mese successivo")
                        }

                        // Griglia Giorni (con swipe orizzontale per cambiare mese)
                        VStack(spacing: 12) {
                            let weekdays = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"]
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 10) {
                                ForEach(weekdays, id: \.self) { label in
                                    Text(label)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppTheme.subtleText)
                                }

                                ForEach(Array(monthCells.enumerated()), id: \.offset) { _, date in
                                    if let date {
                                        let key = SupabaseDateParser.localDayKey(from: date, calendar: calendar)
                                        let count = dayCounts[key] ?? (activeDateKeys.contains(key) ? 1 : 0)
                                        let isDone = count > 0
                                        let isMulti = count >= 2
                                        let isToday = calendar.isDateInToday(date)
                                        let isFuture = calendar.startOfDay(for: date) > startOfToday
                                        let isSelected = selectedDayKey == key

                                        Button {
                                            Haptics.selection()
                                            selectedDayKey = isSelected ? nil : key
                                        } label: {
                                            VStack(spacing: 2) {
                                                Text("\(calendar.component(.day, from: date))")
                                                    .font(
                                                        .subheadline.monospacedDigit().weight(
                                                            isDone || isToday || isSelected ? .bold : .regular
                                                        )
                                                    )
                                                    .foregroundStyle(
                                                        isDone ? .black : (isToday ? AppTheme.accent : .white)
                                                    )
                                                    .frame(width: 36, height: 36)
                                                    .background(
                                                        Circle()
                                                            .fill(
                                                                isDone
                                                                    ? AppTheme.accent
                                                                    : (isSelected ? AppTheme.secondarySurface : Color.clear)
                                                            )
                                                    )
                                                    .overlay(
                                                        Circle()
                                                            .strokeBorder(
                                                                isSelected
                                                                    ? Color.white
                                                                    : (isToday && !isDone ? AppTheme.accent : Color.clear),
                                                                lineWidth: isSelected ? 2 : 1.5
                                                            )
                                                    )

                                                if isMulti {
                                                    HStack(spacing: 3) {
                                                        Circle().fill(AppTheme.accentLight).frame(width: 4, height: 4)
                                                        Circle().fill(AppTheme.accentLight).frame(width: 4, height: 4)
                                                    }
                                                    .frame(height: 4)
                                                } else {
                                                    Color.clear.frame(height: 4)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, minHeight: 46)
                                            .contentShape(Rectangle())
                                            .opacity(isFuture ? 0.32 : 1.0)
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(isFuture)
                                        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                                        .accessibilityValue(
                                            isFuture
                                                ? "Giorno futuro"
                                                : (isDone ? "\(count) \(count == 1 ? "allenamento" : "allenamenti")" : "Nessun allenamento")
                                        )
                                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    } else {
                                        Color.clear.frame(width: 36, height: 46)
                                    }
                                }
                            }
                        }
                        .padding(18)
                        .fitnessCard()
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 30)
                                .onEnded { value in
                                    let horizontal = value.translation.width
                                    let vertical = value.translation.height
                                    guard abs(horizontal) > 50, abs(horizontal) > abs(vertical) * 1.2 else { return }
                                    if horizontal < 0 {
                                        shiftMonth(by: 1)
                                    } else {
                                        shiftMonth(by: -1)
                                    }
                                }
                        )

                        // Riepilogo mese + Link diretto al Report
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Label(
                                    "\(runsInDisplayedMonth.count) \(runsInDisplayedMonth.count == 1 ? "allenamento" : "allenamenti")",
                                    systemImage: "calendar"
                                )
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)

                                if displayedMonthDurationSeconds > 0 {
                                    Text("Durata totale: \(formatDurationCompact(displayedMonthDurationSeconds))")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.subtleText)
                                } else {
                                    Text(selectedDayKey == nil ? "Tocca un giorno per i dettagli" : "Riepilogo del mese")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.subtleText)
                                }
                            }
                            Spacer()
                            Button {
                                Haptics.light()
                                isMonthReportPresented = true
                            } label: {
                                Label("Report", systemImage: "chart.bar.xaxis")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(AppTheme.accent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .liquidGlassPill(tint: AppTheme.accent)
                            }
                            .pressScaleButtonStyle()
                        }
                        .padding(16)
                        .fitnessCard(cornerRadius: 18)

                        // Sessioni del giorno selezionato
                        if let selectedDayKey {
                            selectedDaySection(dayKey: selectedDayKey)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Calendario")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi") { dismiss() }
                        .foregroundStyle(AppTheme.accent)
                }
            }
            .sheet(isPresented: $isMonthReportPresented) {
                PeriodicReportSheet(specificMonth: displayedMonth)
            }
            .onAppear {
                if selectedDayKey == nil {
                    let todayKey = SupabaseDateParser.localDayKey(from: Date(), calendar: calendar)
                    if activeDateKeys.contains(todayKey) {
                        selectedDayKey = todayKey
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func selectedDaySection(dayKey: String) -> some View {
        let detailedRuns = detailedRuns(forDayKey: dayKey)
        let summaryRuns = summaryRuns(forDayKey: dayKey)

        VStack(alignment: .leading, spacing: 10) {
            Text(formattedDayTitle(dayKey: dayKey))
                .font(.headline)
                .foregroundStyle(.white)

            if !detailedRuns.isEmpty {
                ForEach(detailedRuns) { run in
                    NavigationLink {
                        WorkoutHistoryDetailView(userId: userId, runId: run.id)
                    } label: {
                        HistoryRunRowCard(run: run)
                    }
                    .pressScaleButtonStyle()
                }
            } else if !summaryRuns.isEmpty {
                ForEach(summaryRuns) { run in
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AppTheme.accent)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(run.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            if let date = run.executionDate {
                                Text(date.formatted(date: .omitted, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
                        }
                        Spacer()
                        if let dur = run.durataTotaleSecondi, dur > 0 {
                            Text(formatDurationCompact(dur))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(AppTheme.accentLight)
                        }
                    }
                    .padding(14)
                    .fitnessCard(cornerRadius: 18)
                }
            } else {
                Text("Nessun allenamento registrato in questo giorno.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.subtleText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .fitnessCard(cornerRadius: 18)
            }
        }
    }

    private func detailedRuns(forDayKey key: String) -> [WorkoutRunDetail] {
        historyStore.runs.filter { run in
            guard let date = run.executionDate else { return false }
            return SupabaseDateParser.localDayKey(from: date, calendar: calendar) == key
        }
    }

    private func summaryRuns(forDayKey key: String) -> [WorkoutRunSummary] {
        runs.filter { run in
            guard let date = run.executionDate else { return false }
            return SupabaseDateParser.localDayKey(from: date, calendar: calendar) == key
        }
    }

    private func formattedDayTitle(dayKey: String) -> String {
        let parts = dayKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
            let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else {
            return "Sessioni"
        }
        return date.formatted(
            .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "it_IT"))
        ).capitalized
    }

    private var monthTitle: String {
        displayedMonth.formatted(
            .dateTime.month(.wide).year().locale(Locale(identifier: "it_IT"))
        ).capitalized
    }

    private var monthCells: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
            let daysRange = calendar.range(of: .day, in: .month, for: displayedMonth)
        else {
            return []
        }
        let firstWeekday = calendar.component(.weekday, from: monthInterval.start)
        let leadingEmpty = (firstWeekday + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: leadingEmpty)
        for day in daysRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthInterval.start) {
                cells.append(date)
            }
        }
        return cells
    }

    private var runsInDisplayedMonth: [WorkoutRunSummary] {
        runs.filter { run in
            guard let date = run.executionDate else { return false }
            return calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month)
        }
    }

    private func shiftMonth(by value: Int) {
        Haptics.light()
        if let updated = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
            withAnimation(.easeInOut(duration: 0.2)) {
                displayedMonth = updated
            }
        }
    }
}
