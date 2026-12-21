import Foundation
import Testing

@testable import No_Excuses

struct WorkoutTests {
    @Test func liveBounds() {
        #expect(WorkoutLimits.liveRange(minimum: 31, maximum: 50).contains(31))
        #expect(WorkoutLimits.liveRange(minimum: 121, maximum: 120) == 121...121)
        #expect(WorkoutLimits.record("nan") == nil)
        #expect(WorkoutLimits.record("1e99") == nil)
        #expect(WorkoutLimits.record("2,5") == 2.5)
    }

    @Test func rememberedCorrection() throws {
        let text = "Squat 4x10"
        let parsed = SmartWorkoutParser.parse(text)
        let key = try #require(parsed.sources.values.first)
        let corrected = Exercise(name: "Squat corretto", sets: 4, reps: 8, autoCountType: "squats")
        let result = SmartWorkoutParser.parse(text + "\n" + text + "\nSquat 3x10", corrections: [key: corrected])
        #expect(result.exercises.map(\.reps) == [8, 8, 10])
        #expect(Set(result.exercises.map(\.id)).count == 3)
        #expect(result.exercises.first?.autoCountType == nil)
    }

    @Test func importedSelection() {
        let result = SmartWorkoutParser.parse("Squat 4x10\nPanca 3x8")
        #expect(result.exercises.count == 2)
        let excluded = Set(result.exercises.prefix(1).map(\.id))
        #expect(result.selected(excluding: excluded).map(\.name) == ["Panca"])
    }

    @Test func oversizedImport() {
        let result = SmartWorkoutParser.parse("Squat 999999999999999999x10\nPlank 3x999999999999999999min")
        #expect(result.exercises.isEmpty)
        #expect(!result.unparsedLines.isEmpty)
    }

    @Test func distinctDatabaseIDs() throws {
        let payload = #"""
            [{"id_esecuzione":1,"ordine":1,"tipo":"REPS","reps":10},
             {"id_esecuzione":2,"ordine":2,"id_superset":1},
             {"id_esecuzione":3,"ordine":3,"id_emom":1,"set_num":2,"emom":{"round_totali":6}},
             {"id_esecuzione":4,"ordine":4,"id_piramide":1}]
            """#
        let rows = try JSONDecoder().decode([WorkoutSchemaAdapter.DbEsecuzioneRow].self, from: Data(payload.utf8))
        let exercises = WorkoutSchemaAdapter.parseDbExerciseRows(rows)
        #expect(Set(exercises.map(\.id)).count == 4)
        let emom = try #require(exercises.first { $0.type == .emom })
        #expect(emom.sets == 2)
        #expect(emom.effectiveEmomRounds == 6)
    }

    @Test func pyramidMax() {
        let ex = Exercise(
            type: .pyramid, name: "Squat",
            pyramidSteps: [
                PyramidStep(reps: 0, restSeconds: 10, weightKg: 20),
                PyramidStep(reps: 5, restSeconds: 0, weightKg: 30),
            ], completedSetsRecords: [8, nil])
        #expect(PeriodicReportEngine.estimateSetsAndVolume(for: [ex]).volumeKg == 310)
    }

    @Test func noteRoundTrip() {
        let exercises = [Exercise(name: "Spinte")]
        let texts = WorkoutNoteParser.buildTaggedNotes(
            exercises: exercises,
            generalNote: "Note\nseconda riga", exerciseNotesByIndex: [0: "Buona tecnica"])
        let parsed = WorkoutNoteParser.parse(notes: texts.map { WorkoutRunNote(testo: $0) }, exercises: exercises)
        #expect(parsed.generalNote == "Note\nseconda riga")
        #expect(parsed.exerciseNotesByIndex[0] == "Buona tecnica")
    }

    @Test func queueCoalescing() {
        var queue: [PendingSchedaMutation] = []
        let first = PendingSchedaMutation(userId: "test", operation: .create, localSchedaId: -7)
        queue.enqueue(first)
        let other = PendingSchedaMutation(userId: "test", operation: .update, localSchedaId: 2)
        queue.enqueue(other)
        queue.enqueue(PendingSchedaMutation(userId: "test", operation: .update, localSchedaId: -7))
        #expect(queue.last?.operation == .create)
        queue.enqueue(PendingSchedaMutation(userId: "test", operation: .delete, localSchedaId: -7))
        #expect(queue == [other])
        var partial = first
        partial.remoteSchedaId = 41
        queue.enqueue(partial)
        queue.enqueue(PendingSchedaMutation(userId: "test", operation: .delete, localSchedaId: -7))
        #expect(queue.last?.remoteSchedaId == 41)
        #expect(queue.first == other)
    }

    @Test func durableStorage() throws {
        let file = "test-\(UUID().uuidString).json"
        defer { AppGroupStore.delete(fileName: file) }
        #expect(try AppGroupStore.read([Int].self, fileName: file) == nil)
        try AppGroupStore.write([1, 2], fileName: file)
        #expect(try AppGroupStore.read([Int].self, fileName: file) == [1, 2])
        #expect(throws: DecodingError.self) { try AppGroupStore.read([String].self, fileName: file) }
        #expect(!AppGroupStore.save([Double.nan], fileName: file))
        #expect(try AppGroupStore.read([Int].self, fileName: file) == [1, 2])
    }

    @Test func weightedTrend() throws {
        let exercise = Exercise(name: "Squat", sets: 3, reps: 10, weightKg: 60)
        let entry = try #require(PeriodicReportEngine.unpack(exercises: [exercise]).first)
        #expect(entry.totalVolumeKg == 1800)
        #expect(entry.estimated1RM == 80)
    }

    @Test func reportIncludesAllRuns() {
        let date = ISO8601DateFormatter.supabase.string(from: Date())
        let runs = (1...301).map { WorkoutRunDetail(idWorkout: $0, durataTotaleSecondi: 60, dataEsecuzione: date) }
        let report = PeriodicReportEngine.generateReport(from: runs, period: .allTime)
        #expect(report.sessionsCount == 301)
        #expect(report.totalDurationSeconds == 18060)
    }

    @Test func snapshotAfterTemplateDeletion() {
        let run = WorkoutRunDetail(
            idWorkout: 1,
            exercisesSnapshot: [
                Exercise(name: "Squat", completedSetsRecords: [8])
            ], dataEsecuzione: "2026-01-02T12:00:00Z")
        let template = run.toSchedaForRepeat(existingScheda: nil)
        #expect(template.idScheda < 0)
        #expect(template.exercises.first?.completedSetsRecords == nil)
    }
    @Test func pyramidDecodesLegacyAndTimedRows() throws {
        let legacy = try JSONDecoder().decode(PyramidStep.self, from: Data(#"{"reps":12,"rest_seconds":20}"#.utf8))
        #expect(legacy.type == .reps)
        #expect(legacy.reps == 12)

        let cardioMeta = WorkoutSchemaAdapter.encodeNoteWithMeta(note: "Ritmo costante", meta: ["exerciseType": "cardio"])
        let rows: [[String: Any]] = [
            ["id_esecuzione": 1, "ordine": 1, "id_piramide": 1, "stepindex_piramide": 1, "tipo": "REPS", "reps": 12],
            ["id_esecuzione": 2, "ordine": 2, "id_piramide": 1, "stepindex_piramide": 2, "tipo": "ISOMETRIA", "durata_secondi": 20],
            [
                "id_esecuzione": 3, "ordine": 3, "id_piramide": 1, "stepindex_piramide": 3, "tipo": "ISOMETRIA",
                "durata_secondi": 45, "note_esercizio": try #require(cardioMeta),
            ],
        ]
        let data = try JSONSerialization.data(withJSONObject: rows)
        let decoded = try JSONDecoder().decode([WorkoutSchemaAdapter.DbEsecuzioneRow].self, from: data)
        let pyramid = try #require(WorkoutSchemaAdapter.parseDbExerciseRows(decoded).first)
        let steps = try #require(pyramid.pyramidSteps)
        #expect(steps.map(\.type) == [.reps, .isometry, .cardio])
        #expect(steps.map(\.durationSeconds) == [0, 20, 45])
        #expect(steps.last?.instructionNote == "Ritmo costante")
        let encoded = try JSONEncoder().encode(pyramid)
        #expect(try JSONDecoder().decode(Exercise.self, from: encoded) == pyramid)
    }

    @Test func mixedPyramidMetricsKeepRepsAndSecondsSeparate() {
        let exercise = Exercise(
            type: .pyramid, name: "Piramide",
            pyramidSteps: [
                PyramidStep(reps: 10, weightKg: 20),
                PyramidStep(type: .isometry, durationSeconds: 0),
                PyramidStep(type: .cardio, durationSeconds: 30),
            ], completedSetsRecords: [nil, 45])
        let metrics = PeriodicReportEngine.unpack(exercises: [exercise])
        #expect(metrics.first(where: { !$0.isDurationBased })?.totalVolumeKg == 200)
        #expect(metrics.first(where: { $0.isDurationBased })?.maxDurationSeconds == 45)
        #expect(PeriodicReportEngine.estimateSetsAndVolume(for: [exercise]).sets == 3)
    }

}
