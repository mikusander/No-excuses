import SwiftUI

struct MonthlyCalendarSheet: View {
    let userId: String
    let activeDateKeys: Set<String>
    let runs: [WorkoutRunSummary]

    @Environment(HistoryStore.self) private var historyStore
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date = Date()
    @State private var selectedDayKey: String?

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2
        return cal
    }

    var body: some View {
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
                            .buttonStyle(.plain)
                            .accessibilityLabel("Mese precedente")
                            Spacer()
                            Text(monthTitle)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            if !calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) {
                                Button("Oggi") {
                                    Haptics.light()
                                    displayedMonth = Date()
                                    selectedDayKey = SupabaseDateParser.localDayKey(from: Date(), calendar: calendar)
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .liquidGlassPill(tint: AppTheme.accent)
                                .buttonStyle(.plain)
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
                            .buttonStyle(.plain)
                            .accessibilityLabel("Mese successivo")
                        }

                        // Griglia Giorni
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
                                        let isDone = activeDateKeys.contains(key)
                                        let isToday = calendar.isDateInToday(date)
                                        let isSelected = selectedDayKey == key
                                        Button {
                                            Haptics.light()
                                            selectedDayKey = isSelected ? nil : key
                                        } label: {
                                            Text("\(calendar.component(.day, from: date))")
                                                .font(
                                                    .subheadline.monospacedDigit().weight(
                                                        isDone || isToday || isSelected ? .bold : .regular)
                                                )
                                                .foregroundStyle(isDone ? .black : (isToday ? AppTheme.accent : .white))
                                                .frame(width: 36, height: 36)
                                                .background(
                                                    Circle()
                                                        .fill(
                                                            isDone
                                                                ? AppTheme.accent : (isSelected ? AppTheme.secondarySurface : Color.clear))
                                                )
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(
                                                            isSelected ? Color.white : (isToday && !isDone ? AppTheme.accent : Color.clear),
                                                            lineWidth: isSelected ? 2 : 1.5
                                                        )
                                                )
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                                        .accessibilityValue(isDone ? "Allenamento completato" : "Nessun allenamento")
                                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                                    } else {
                                        Color.clear.frame(width: 36, height: 36)
                                    }
                                }
                            }
                        }
                        .padding(18)
                        .fitnessCard()

                        // Riepilogo mese
                        HStack {
                            Label("\(runsInDisplayedMonth.count) allenamenti nel mese", systemImage: "flame.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            if selectedDayKey == nil {
                                Text("Tocca un giorno")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.subtleText)
                            }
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
                    .buttonStyle(.plain)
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
        let input = DateFormatter()
        input.calendar = calendar
        input.locale = Locale(identifier: "en_US_POSIX")
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: dayKey) else { return "Sessioni" }
        let output = DateFormatter()
        output.locale = Locale(identifier: "it_IT")
        output.dateFormat = "EEEE d MMMM"
        return output.string(from: date).capitalized
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth).capitalized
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
            displayedMonth = updated
        }
    }
}
