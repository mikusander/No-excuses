import Foundation
import Testing

@testable import No_Excuses

@MainActor
struct Phase1FoundationTests {
    @Test func deepLinkParsing() throws {
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://scheda/42"))) == .scheda(42))
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://scheda?id=7"))) == .scheda(7))
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://calendar"))) == .calendar)
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://report"))) == .report)
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://home"))) == .home)

        let recoveryURL = try #require(URL(string: "noexcuses://auth-callback#access_token=xyz&type=recovery"))
        #expect(AppDeepLinkRouter.parse(recoveryURL) == .authCallback(recoveryURL))

        let tokenOnlyURL = try #require(URL(string: "noexcuses://reset?type=recovery"))
        #expect(AppDeepLinkRouter.parse(tokenOnlyURL) == .authCallback(tokenOnlyURL))

        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "https://example.com/scheda/42"))) == nil)
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://unknown"))) == nil)
        #expect(AppDeepLinkRouter.parse(try #require(URL(string: "noexcuses://scheda/not-a-number"))) == nil)
    }

    @Test func schedaDurationAndSetsEstimation() {
        let exercises: [Exercise] = [
            // reps: 3 * clamp(10*3=30, 20...90) + 2*60 = 90 + 120 = 210s, transition 30s
            Exercise(type: .reps, name: "Panca", sets: 3, reps: 10, restSeconds: 60, transitionRestSeconds: 30),
            // isometry: 2 * 45 + 1 * 30 = 120s, transition 15s
            Exercise(type: .isometry, name: "Plank", sets: 2, durationSeconds: 45, restSeconds: 30, transitionRestSeconds: 15),
            // cardio: 1 * 300 = 300s, transition 0s
            Exercise(type: .cardio, name: "Corsa", sets: 1, durationSeconds: 300, restSeconds: 60, transitionRestSeconds: 0),
            // emom: 2 * 5 * 60 + 1 * 120 = 720s, transition 20s
            Exercise(
                type: .emom,
                name: "EMOM",
                sets: 2,
                restSeconds: 120,
                transitionRestSeconds: 20,
                emomRounds: 5,
                emomRoundDuration: 60
            ),
            // superset: 2 * (30 + 40) + 1 * 90 = 230s, transition 0s
            Exercise(
                type: .superset,
                name: "SS",
                sets: 2,
                restSeconds: 90,
                transitionRestSeconds: 0,
                subExercises: [
                    SubExercise(name: "Curl", type: .reps, reps: 10),
                    SubExercise(name: "Hold", type: .isometry, durationSeconds: 40),
                ]
            ),
            // circuit: 2 * (36 + 30) + 1 * 60 = 192s, transition 45s
            Exercise(
                type: .circuit,
                name: "Circ",
                sets: 2,
                restSeconds: 60,
                transitionRestSeconds: 45,
                subExercises: [
                    SubExercise(name: "Squat", type: .reps, reps: 12),
                    SubExercise(name: "Skip", type: .cardio, durationSeconds: 30),
                ]
            ),
            // pyramid: step1(36)+rest(60) + step2(24)+rest(90) + step3(40) = 250s
            // last exercise transitionRestSeconds (120) must be ignored
            Exercise(
                type: .pyramid,
                name: "Piramide",
                sets: 1,
                transitionRestSeconds: 120,
                pyramidSteps: [
                    PyramidStep(type: .reps, reps: 12, restSeconds: 60),
                    PyramidStep(type: .reps, reps: 8, restSeconds: 90),
                    PyramidStep(type: .isometry, durationSeconds: 40, restSeconds: 100),
                ]
            ),
        ]

        let scheda = Scheda(idScheda: 1, nome: "Completa", dataCreazione: "2026-01-01T00:00:00Z", exercises: exercises)

        // totalSetsCount = 3 + 2 + 1 + (2*5) + 2 + 2 + 3 = 23
        #expect(scheda.totalSetsCount == 23)

        // estimatedDurationSeconds = (210+30) + (120+15) + 300 + (720+20) + 230 + (192+45) + 250 = 2132s (~36 min)
        #expect(scheda.estimatedDurationSeconds == 2132)
        #expect(scheda.estimatedDurationLabel == "~36 min")

        let emptyScheda = Scheda(idScheda: 2, nome: "Vuota", dataCreazione: "2026-01-01T00:00:00Z", exercises: [])
        #expect(emptyScheda.totalSetsCount == 0)
        #expect(emptyScheda.estimatedDurationSeconds == 0)
        #expect(emptyScheda.estimatedDurationLabel == "")

        let longScheda = Scheda(
            idScheda: 3,
            nome: "Lunga",
            dataCreazione: "2026-01-01T00:00:00Z",
            exercises: [
                Exercise(type: .cardio, name: "Corsa", sets: 1, durationSeconds: 3600),
                Exercise(type: .cardio, name: "Camminata", sets: 1, durationSeconds: 900),
            ]
        )
        #expect(longScheda.estimatedDurationLabel == "~1h 15m")
    }

    @Test func appPreferencesWeeklyGoalClamping() throws {
        let suiteName = "com.noexcuses.tests.prefs.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.weeklyGoalDays == 4)
        #expect(prefs.autoStartRestAfterDurationTimer == false)
        #expect(prefs.keepScreenAwakeDuringWorkout == true)
        #expect(prefs.hapticsEnabled == true)

        prefs.weeklyGoalDays = 0
        #expect(prefs.weeklyGoalDays == 1)

        prefs.weeklyGoalDays = 12
        #expect(prefs.weeklyGoalDays == 7)

        prefs.weeklyGoalDays = 5
        prefs.autoStartRestAfterDurationTimer = true
        prefs.keepScreenAwakeDuringWorkout = false
        prefs.hapticsEnabled = false

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.weeklyGoalDays == 5)
        #expect(reloaded.autoStartRestAfterDurationTimer == true)
        #expect(reloaded.keepScreenAwakeDuringWorkout == false)
        #expect(reloaded.hapticsEnabled == false)
    }
}
