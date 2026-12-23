import Foundation
import Testing

@testable import No_Excuses

struct Phase6Tests {
    private func makeRun(
        id: String,
        date: Date,
        exercises: [Exercise],
        durationSeconds: Int = 2700,
        name: String = "Sessione Test"
    ) -> WorkoutRunDetail {
        WorkoutRunDetail(
            id: id,
            idScheda: 1,
            workoutNameSnapshot: name,
            exercisesSnapshot: exercises,
            durataTotaleSecondi: durationSeconds,
            dataEsecuzione: ISO8601DateFormatter.supabase.string(from: date)
        )
    }

    @Test func weeklyAverageSessionsAndNoStreakInSummary() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2

        let ref = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 18)))

        let runs7 = [
            makeRun(id: "r1", date: ref, exercises: [Exercise(name: "Panca piana", sets: 4, reps: 8, weightKg: 80)]),
            makeRun(
                id: "r2",
                date: try #require(cal.date(byAdding: .day, value: -2, to: ref)),
                exercises: [Exercise(name: "Squat", sets: 3, reps: 10, weightKg: 100)]
            ),
            makeRun(
                id: "r3",
                date: try #require(cal.date(byAdding: .day, value: -5, to: ref)),
                exercises: [Exercise(name: "Trazioni", sets: 3, reps: 8)]
            ),
        ]

        // 7 giorni = 1 settimana -> 3.0 sessioni/sett.
        let report7 = PeriodicReportEngine.generateReport(from: runs7, period: .days7, referenceDate: ref)
        #expect(report7.sessionsCount == 3)
        #expect(abs(report7.weeklyAverageSessions - 3.0) < 0.05)
        #expect(!report7.shareableSummary.lowercased().contains("streak max"))
        #expect(report7.shareableSummary.contains("Media settimanale"))

        // 30 giorni -> 3 / (30/7) ≈ 0.7 sessioni/sett.
        let report30 = PeriodicReportEngine.generateReport(from: runs7, period: .days30, referenceDate: ref)
        let expected30 = 3.0 / (30.0 / 7.0)
        #expect(abs(report30.weeklyAverageSessions - expected30) < 0.05)

        // Mese specifico (giugno 2026 = 30 giorni)
        let reportMonth = PeriodicReportEngine.generateMonthReport(from: runs7, month: ref)
        #expect(reportMonth.sessionsCount == 3)
        #expect(abs(reportMonth.weeklyAverageSessions - expected30) < 0.05)

        // All-time con span >= 7 giorni: 21 giorni prima + oggi = 22 giorni (~3.14 settimane), 2 sessioni -> ~0.64/sett.
        let olderDate = try #require(cal.date(byAdding: .day, value: -21, to: ref))
        let allTimeRuns = [
            makeRun(id: "a1", date: olderDate, exercises: [Exercise(name: "Panca", sets: 3, reps: 10)]),
            makeRun(id: "a2", date: ref, exercises: [Exercise(name: "Panca", sets: 3, reps: 10)]),
        ]
        let reportAll = PeriodicReportEngine.generateReport(from: allTimeRuns, period: .allTime, referenceDate: ref)
        #expect(reportAll.sessionsCount == 2)
        #expect(reportAll.weeklyAverageSessions > 0.5 && reportAll.weeklyAverageSessions < 0.8)
    }

    @Test func muscleBreakdownIncludesExerciseDrilldown() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "it_IT")
        cal.firstWeekday = 2

        let ref = try #require(cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 12)))
        let prev = try #require(cal.date(byAdding: .day, value: -1, to: ref))

        let runs = [
            makeRun(
                id: "m1",
                date: ref,
                exercises: [
                    Exercise(name: "Panca piana", sets: 4, reps: 8, weightKg: 80),
                    Exercise(name: "Croci ai cavi", sets: 3, reps: 12, weightKg: 15),
                ]
            ),
            makeRun(
                id: "m2",
                date: prev,
                exercises: [
                    Exercise(name: "Panca piana", sets: 2, reps: 10, weightKg: 75),
                ]
            ),
        ]

        let report = PeriodicReportEngine.generateReport(from: runs, period: .days7, referenceDate: ref)
        let petto = try #require(report.muscleBreakdown.first { $0.id == .petto })
        #expect(petto.sets == 9)
        #expect(petto.exercises.count == 2)
        #expect(petto.exercises[0].name == "Panca piana")
        #expect(petto.exercises[0].sets == 6)
        #expect(petto.exercises[1].name == "Croci ai cavi")
        #expect(petto.exercises[1].sets == 3)
        #expect(petto.exercises.reduce(0) { $0 + $1.sets } == petto.sets)
    }

    @Test func freeModeNotificationIdentifierIsDistinct() {
        let ids: Set<String> = [
            WorkoutNotificationManager.restIdentifier,
            WorkoutNotificationManager.emomIdentifier,
            WorkoutNotificationManager.isometryIdentifier,
            WorkoutNotificationManager.freeModeIdentifier,
        ]
        #expect(ids.count == 4)
    }
}
