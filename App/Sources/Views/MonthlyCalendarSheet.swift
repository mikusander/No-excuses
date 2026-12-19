import SwiftUI

struct MonthlyCalendarSheet: View {
    let activeDateKeys: Set<String>
    let runs: [WorkoutRunSummary]

    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date = Date()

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
                        HStack {
                            Button {
                                shiftMonth(by: -1)
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(AppTheme.secondarySurface, in: Circle())
                            }
                            Spacer()
                            Text(monthTitle)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Button {
                                shiftMonth(by: 1)
                            } label: {
                                Image(systemName: "chevron.right")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(AppTheme.secondarySurface, in: Circle())
                            }
                        }

                        // Griglia Giorni
                        VStack(spacing: 12) {
                            let weekdays = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"]
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 10) {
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
                                        Text("\(calendar.component(.day, from: date))")
                                            .font(.subheadline.monospacedDigit().weight(isDone || isToday ? .bold : .regular))
                                            .foregroundStyle(isDone ? .black : (isToday ? AppTheme.accent : .white))
                                            .frame(width: 36, height: 36)
                                            .background(
                                                Circle()
                                                    .fill(isDone ? AppTheme.accent : Color.clear)
                                            )
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(isToday && !isDone ? AppTheme.accent : Color.clear, lineWidth: 1.5)
                                            )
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
                        }
                        .padding(16)
                        .fitnessCard(cornerRadius: 18)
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
        }
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth).capitalized
    }

    private var monthCells: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let daysRange = calendar.range(of: .day, in: .month, for: displayedMonth) else {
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
