import Foundation

/// Persistenza atomica in App Group del checkpoint, unica fonte dei metadati per la Home.
enum WorkoutCheckpointStore {
    private static func fullFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "active_checkpoint_full_\(safe.isEmpty ? "guest" : safe).json"
    }

    private static func metaFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "active_checkpoint_meta_\(safe.isEmpty ? "guest" : safe).json"
    }

    private static let writer = DispatchQueue(label: "com.noexcuses.checkpoints", qos: .utility)

    private static func write(_ checkpoint: ActiveWorkoutCheckpoint) -> Bool {
        AppGroupStore.save(checkpoint, fileName: fullFileName(userId: checkpoint.userId))
    }

    static func schedule(_ checkpoint: ActiveWorkoutCheckpoint, completion: @escaping @Sendable (Bool) -> Void) {
        writer.async { completion(write(checkpoint)) }
    }

    // Salva ed esci e passaggio in background attendono anche le scritture precedenti.
    static func save(_ checkpoint: ActiveWorkoutCheckpoint) -> Bool {
        writer.sync { write(checkpoint) }
    }

    static func loadCheckpoint(userId: String) -> ActiveWorkoutCheckpoint? {
        writer.sync {
            guard let value = AppGroupStore.load(ActiveWorkoutCheckpoint.self, fileName: fullFileName(userId: userId)),
                value.userId == userId, !value.scheda.exercises.isEmpty
            else { return nil }
            return value
        }
    }

    static func loadMeta(userId: String) -> ActiveWorkoutCheckpointMeta? {
        guard let checkpoint = loadCheckpoint(userId: userId) else { return nil }
        let safeIndex = min(max(0, checkpoint.currentExerciseIndex), checkpoint.scheda.exercises.count - 1)
        let exercise = checkpoint.scheda.exercises[safeIndex]
        let totalSets: Int = {
            switch exercise.type {
            case .pyramid:
                return max(1, exercise.pyramidSteps?.count ?? 1)
            case .emom:
                return max(1, exercise.emomRounds ?? exercise.sets)
            default:
                return max(1, exercise.sets)
            }
        }()
        let exerciseCount = max(1, checkpoint.scheda.exercises.count)
        let setFrac = min(1.0, max(0.0, Double(checkpoint.currentSetIndex) / Double(max(1, totalSets))))
        let progress = min(1.0, max(0.0, (Double(safeIndex) + setFrac) / Double(exerciseCount)))
        return ActiveWorkoutCheckpointMeta(
            schedaId: checkpoint.scheda.idScheda,
            workoutName: checkpoint.scheda.nome,
            currentExerciseIndex: safeIndex,
            totalExercises: checkpoint.scheda.exercises.count,
            savedAt: checkpoint.savedAt,
            currentExerciseName: exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil : exercise.name,
            currentSetIndex: checkpoint.currentSetIndex,
            totalSets: totalSets,
            elapsedWorkoutSeconds: checkpoint.elapsedWorkoutSeconds,
            progressFraction: progress
        )
    }

    static func clear(userId: String) {
        writer.sync { AppGroupStore.delete(fileName: fullFileName(userId: userId)) }
        AppGroupStore.delete(fileName: metaFileName(userId: userId))
    }
}
