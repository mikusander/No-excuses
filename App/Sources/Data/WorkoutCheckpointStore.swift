import Foundation

/// Persistenza atomica in App Group del checkpoint completo e dei metadati leggeri per la Home.
enum WorkoutCheckpointStore {
    private static func fullFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "active_checkpoint_full_\(safe.isEmpty ? "guest" : safe).json"
    }

    private static func metaFileName(userId: String) -> String {
        let safe = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        return "active_checkpoint_meta_\(safe.isEmpty ? "guest" : safe).json"
    }

    static func save(_ checkpoint: ActiveWorkoutCheckpoint) {
        let userId = checkpoint.userId
        AppGroupStore.save(checkpoint, fileName: fullFileName(userId: userId))
        let meta = ActiveWorkoutCheckpointMeta(
            schedaId: checkpoint.scheda.idScheda,
            workoutName: checkpoint.scheda.nome,
            currentExerciseIndex: checkpoint.currentExerciseIndex,
            totalExercises: checkpoint.scheda.exercises.count,
            savedAt: checkpoint.savedAt
        )
        AppGroupStore.save(meta, fileName: metaFileName(userId: userId))
    }

    static func loadCheckpoint(userId: String) -> ActiveWorkoutCheckpoint? {
        AppGroupStore.load(ActiveWorkoutCheckpoint.self, fileName: fullFileName(userId: userId))
    }

    static func loadMeta(userId: String) -> ActiveWorkoutCheckpointMeta? {
        AppGroupStore.load(ActiveWorkoutCheckpointMeta.self, fileName: metaFileName(userId: userId))
    }

    static func clear(userId: String) {
        AppGroupStore.delete(fileName: fullFileName(userId: userId))
        AppGroupStore.delete(fileName: metaFileName(userId: userId))
    }
}
