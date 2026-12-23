import Foundation

/// Stato completo serializzabile di un allenamento in corso per ripresa immediata anche dopo chiusura app.
struct ActiveWorkoutCheckpoint: Codable, Equatable, Sendable {
    var userId: String
    var scheda: Scheda
    var currentExerciseIndex: Int
    var currentSetIndex: Int
    var currentSubExerciseIndex: Int
    var currentPyramidStepIndex: Int
    var currentEmomRoundIndex: Int

    var isResting: Bool
    var restEndDate: Date?
    var pausedRestSeconds: Int?
    var restTotalSeconds: Int
    var pendingExerciseAdvance: Bool
    var pendingPyramidAdvance: Bool

    var emomActive: Bool
    var emomRoundEndDate: Date?
    var emomRoundRemainingSeconds: Int
    var emomWorkFinished: Bool

    var isometryActive: Bool
    var isometryEndDate: Date?
    var isometryRemainingSeconds: Int
    var isometryStopwatchElapsed: Int

    var circuitLapTimes: [Int]
    var circuitStopwatchElapsed: Int

    var elapsedWorkoutSeconds: Int
    var generalNote: String
    var exerciseNotesByIndex: [Int: String]
    var savedAt: Date
    var completedExerciseIds: [String]? = nil
    var completedSlotsByExerciseId: [String: [Int]]? = nil
}

/// Allenamento completato in attesa di sincronizzazione verso Supabase (`workout_run` + `note_workout`).
struct QueuedCompletedWorkout: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var userId: String
    var schedaId: Int?
    var workoutNameSnapshot: String
    var exercisesSnapshot: [Exercise]
    var durataTotaleSecondi: Int
    var executedAt: Date
    var notes: [String]
    // Facoltativi per le code salvate dalle versioni precedenti.
    var remoteWorkoutId: Int?
    var executionTimestamp: String?
}

enum WorkoutSaveResult: Equatable, Sendable {
    case synced(workoutId: Int)
    case queuedOffline
}

struct MaxRecordRequest: Identifiable, Equatable, Sendable {
    enum Metric: Equatable, Sendable {
        case reps
        case durationSeconds
    }

    let id = UUID()
    let exerciseIndex: Int
    let exerciseName: String
    let setLabel: String
    let metric: Metric
    let suggestedValue: Int?
}
