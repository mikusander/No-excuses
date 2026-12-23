import Foundation
import Testing

@testable import No_Excuses

@MainActor
struct Phase2Tests {
    @Test func homeStoreWeeklyAndMonthlyStats() {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2

        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let offsetFromMonday = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -offsetFromMonday, to: today)!

        let todayRun = WorkoutRunDetail(
            id: "run-today",
            idScheda: 1,
            workoutNameSnapshot: "Push",
            exercisesSnapshot: [Exercise(name: "Panca", sets: 3, reps: 10)],
            durataTotaleSecondi: 2400,
            dataEsecuzione: ISO8601DateFormatter.supabase.string(from: today.addingTimeInterval(3600))
        )
        let mondayRun = WorkoutRunDetail(
            id: "run-monday",
            idScheda: 2,
            workoutNameSnapshot: "Pull",
            exercisesSnapshot: [Exercise(name: "Trazioni", sets: 3, reps: 8)],
            durataTotaleSecondi: 1800,
            dataEsecuzione: ISO8601DateFormatter.supabase.string(from: monday.addingTimeInterval(3600))
        )

        let runs: [WorkoutRunDetail] = offsetFromMonday == 0 ? [todayRun] : [todayRun, mondayRun]
        let home = HomeStore()
        home.updateDashboard(userId: "u1", history: runs, schede: [], folderState: .empty)

        #expect(home.weeklyDaysStatus.count == 7)
        #expect(home.weeklyDaysStatus.filter(\.isToday).count == 1)
        #expect(home.weeklyDaysStatus[offsetFromMonday].isToday == true)
        #expect(home.weeklyDaysStatus[offsetFromMonday].isCompleted == true)
        if offsetFromMonday < 6 {
            #expect(home.weeklyDaysStatus[offsetFromMonday + 1].isFuture == true)
        }

        if offsetFromMonday == 0 {
            #expect(home.weeklyActiveDaysCount == 1)
            #expect(home.weeklyDurationSeconds == 2400)
        } else {
            #expect(home.weeklyActiveDaysCount == 2)
            #expect(home.weeklyDurationSeconds == 4200)
        }

        // Almeno la run di oggi cade sicuramente nel mese corrente
        #expect(home.currentMonthSessionsCount >= 1)
        #expect(home.currentMonthDurationSeconds >= 2400)
    }

    @Test func periodicReportSpecificMonth() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.timeZone = .current

        let novDate = try #require(cal.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 10)))
        let decDate1 = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 10)))
        let decDate2 = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 10)))
        let janDate = try #require(cal.date(from: DateComponents(year: 2027, month: 1, day: 3, hour: 10)))

        let runs: [WorkoutRunDetail] = [
            WorkoutRunDetail(
                id: "nov-1",
                workoutNameSnapshot: "Nov",
                exercisesSnapshot: [Exercise(name: "Squat", sets: 3, reps: 10, weightKg: 60)],
                durataTotaleSecondi: 1800,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: novDate)
            ),
            WorkoutRunDetail(
                id: "dec-1",
                workoutNameSnapshot: "Dec 1",
                exercisesSnapshot: [Exercise(name: "Squat", sets: 3, reps: 10, weightKg: 70)],
                durataTotaleSecondi: 2000,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: decDate1)
            ),
            WorkoutRunDetail(
                id: "dec-2",
                workoutNameSnapshot: "Dec 2",
                exercisesSnapshot: [Exercise(name: "Panca", sets: 4, reps: 8, weightKg: 50)],
                durataTotaleSecondi: 2200,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: decDate2)
            ),
            WorkoutRunDetail(
                id: "jan-1",
                workoutNameSnapshot: "Jan",
                exercisesSnapshot: [Exercise(name: "Stacco", sets: 3, reps: 5, weightKg: 100)],
                durataTotaleSecondi: 2500,
                dataEsecuzione: ISO8601DateFormatter.supabase.string(from: janDate)
            ),
        ]

        let report = PeriodicReportEngine.generateMonthReport(from: runs, month: decDate1)
        #expect(report.sessionsCount == 2)
        #expect(report.sessionsDelta == 1)  // 2 in dicembre vs 1 in novembre
        #expect(report.totalDurationSeconds == 4200)
        #expect(report.totalSets == 7)
        #expect(report.dateRangeLabel.lowercased().contains("dicembre"))
        #expect(report.dateRangeLabel.contains("2026"))
    }
}
