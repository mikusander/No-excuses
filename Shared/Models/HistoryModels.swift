import Foundation

// MARK: - Note Storico

struct WorkoutRunNote: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var idNota: Int?
    var testo: String
    var createdAt: String?

    init(
        id: String? = nil,
        idNota: Int? = nil,
        testo: String,
        createdAt: String? = nil
    ) {
        self.idNota = idNota
        self.testo = testo
        self.createdAt = createdAt
        if let id {
            self.id = id
        } else if let idNota {
            self.id = "cloud-\(idNota)"
        } else {
            self.id = "local-\(UUID().uuidString.lowercased())"
        }
    }
}

struct ParsedWorkoutNotes: Equatable, Sendable {
    var generalNote: String
    var exerciseNotesByIndex: [Int: String]

    var hasAnyNote: Bool {
        if !generalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return exerciseNotesByIndex.values.contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    static let empty = ParsedWorkoutNotes(generalNote: "", exerciseNotesByIndex: [:])
}

// MARK: - Dettaglio Sessione Storico

struct WorkoutRunDetail: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var idWorkout: Int?
    var offlineUuid: String?
    var idScheda: Int?
    var workoutNameSnapshot: String?
    var schedaNome: String?
    var exercisesSnapshot: [Exercise]
    var durataTotaleSecondi: Int?
    var dataEsecuzione: String
    var notes: [WorkoutRunNote]
    var isPendingOfflineSync: Bool

    init(
        id: String? = nil,
        idWorkout: Int? = nil,
        offlineUuid: String? = nil,
        idScheda: Int? = nil,
        workoutNameSnapshot: String? = nil,
        schedaNome: String? = nil,
        exercisesSnapshot: [Exercise] = [],
        durataTotaleSecondi: Int? = nil,
        dataEsecuzione: String,
        notes: [WorkoutRunNote] = [],
        isPendingOfflineSync: Bool = false
    ) {
        self.idWorkout = idWorkout
        self.offlineUuid = offlineUuid
        self.idScheda = idScheda
        self.workoutNameSnapshot = workoutNameSnapshot
        self.schedaNome = schedaNome
        self.exercisesSnapshot = exercisesSnapshot
        self.durataTotaleSecondi = durataTotaleSecondi
        self.dataEsecuzione = dataEsecuzione
        self.notes = notes
        self.isPendingOfflineSync = isPendingOfflineSync

        if let id {
            self.id = id
        } else if let idWorkout {
            self.id = "cloud-\(idWorkout)"
        } else if let offlineUuid {
            self.id = "offline-\(offlineUuid)"
        } else {
            self.id = "run-\(UUID().uuidString.lowercased())"
        }
    }

    var displayName: String {
        if let snap = workoutNameSnapshot, !snap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return snap
        }
        if let nome = schedaNome, !nome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nome
        }
        return "Allenamento"
    }

    var executionDate: Date? {
        SupabaseDateParser.parse(dataEsecuzione)
    }

    var hasNotes: Bool {
        notes.contains { !$0.testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Costruisce una `Scheda` pronta per ripetere l'allenamento.
    /// Usa la scheda attuale se esiste ed ha esercizi, altrimenti ripulisce lo snapshot storico.
    func toSchedaForRepeat(existingScheda: Scheda?) -> Scheda {
        if let existing = existingScheda, !existing.exercises.isEmpty {
            return existing
        }

        let cleanedExercises = exercisesSnapshot.enumerated().map { idx, ex in
            var copy = ex
            copy.orderIndex = idx
            copy.completedSetsRecords = nil
            copy.lapDurationsSeconds = nil
            copy.totalCircuitDurationSeconds = nil
            return copy
        }

        let fallbackId = idScheda ?? -max(1, abs(id.hashValue % 1_000_000))
        return Scheda(
            idScheda: fallbackId,
            nome: displayName,
            dataCreazione: dataEsecuzione,
            exercises: cleanedExercises
        )
    }
}

// MARK: - Grafici & Trend Esercizi

enum ExerciseTrendMetric: String, CaseIterable, Identifiable, Sendable {
    case weight
    case estimated1RM
    case volume
    case reps
    case duration

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weight: return "Carico (kg)"
        case .estimated1RM: return "1RM Stimato"
        case .volume: return "Volume (kg)"
        case .reps: return "Ripetizioni"
        case .duration: return "Durata (s)"
        }
    }

    var shortTitle: String {
        switch self {
        case .weight: return "Carico"
        case .estimated1RM: return "1RM"
        case .volume: return "Volume"
        case .reps: return "Reps"
        case .duration: return "Durata"
        }
    }
}

struct ExerciseTrendPoint: Identifiable, Equatable, Sendable {
    let id: String
    let runId: String
    let date: Date
    let workoutName: String
    let maxWeightKg: Double?
    let estimated1RM: Double?
    let totalVolumeKg: Double
    let totalReps: Int
    let bestSingleSetReps: Int
    let maxDurationSeconds: Int
    let setsCount: Int
    let note: String?

    func value(for metric: ExerciseTrendMetric) -> Double? {
        switch metric {
        case .weight:
            return maxWeightKg
        case .estimated1RM:
            return estimated1RM
        case .volume:
            return totalVolumeKg > 0 ? totalVolumeKg : nil
        case .reps:
            return totalReps > 0 ? Double(totalReps) : nil
        case .duration:
            return maxDurationSeconds > 0 ? Double(maxDurationSeconds) : nil
        }
    }
}

struct ExerciseTrendSeries: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let isDurationBased: Bool
    let hasWeightData: Bool
    let points: [ExerciseTrendPoint]
    let prWeightKg: Double?
    let pr1RM: Double?
    let prVolumeKg: Double
    let prReps: Int
    let prDurationSeconds: Int
    let sessionCount: Int
    let lastSessionDate: Date
    let deltaPercent: Double?

    var availableMetrics: [ExerciseTrendMetric] {
        if isDurationBased {
            var list: [ExerciseTrendMetric] = [.duration]
            if hasWeightData {
                list.append(.weight)
            }
            if prReps > 0 { list.append(.reps) }
            return list
        }
        var list: [ExerciseTrendMetric] = hasWeightData ? [.weight, .estimated1RM, .volume, .reps] : [.reps]
        if prDurationSeconds > 0 { list.append(.duration) }
        return list
    }

    var primaryMetric: ExerciseTrendMetric {
        if isDurationBased {
            return .duration
        }
        if hasWeightData {
            return .weight
        }
        return .reps
    }

    var primaryPRBadgeText: String {
        if isDurationBased {
            return "PR \(formatDuration(prDurationSeconds))"
        }
        if let prWeightKg, prWeightKg > 0 {
            return "PR \(formatWeight(prWeightKg))"
        }
        return "PR \(prReps) reps"
    }
}

// MARK: - Report Periodico

enum ReportPeriod: String, CaseIterable, Identifiable, Sendable {
    case days7
    case days30
    case days90
    case yearToDate
    case allTime

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .days7: return "7 giorni"
        case .days30: return "30 giorni"
        case .days90: return "90 giorni"
        case .yearToDate: return "Quest'anno"
        case .allTime: return "Tutto"
        }
    }

    var shortLabel: String {
        switch self {
        case .days7: return "7g"
        case .days30: return "30g"
        case .days90: return "90g"
        case .yearToDate: return "Anno"
        case .allTime: return "Tutto"
        }
    }

    var days: Int? {
        switch self {
        case .days7: return 7
        case .days30: return 30
        case .days90: return 90
        case .yearToDate, .allTime: return nil
        }
    }
}

enum MuscleGroup: String, CaseIterable, Identifiable, Sendable {
    case petto
    case schiena
    case gambe
    case spalle
    case bicipiti
    case tricipiti
    case core
    case cardioFullBody

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .petto: return "Petto"
        case .schiena: return "Schiena"
        case .gambe: return "Gambe"
        case .spalle: return "Spalle"
        case .bicipiti: return "Bicipiti"
        case .tricipiti: return "Tricipiti"
        case .core: return "Core"
        case .cardioFullBody: return "Cardio & Full Body"
        }
    }

    var systemImage: String {
        switch self {
        case .petto: return "figure.strengthtraining.traditional"
        case .schiena: return "figure.rowing"
        case .gambe: return "figure.squat"
        case .spalle: return "figure.arms.open"
        case .bicipiti: return "dumbbell.fill"
        case .tricipiti: return "bolt.fill"
        case .core: return "figure.core.training"
        case .cardioFullBody: return "heart.fill"
        }
    }
}

struct WeekdayStat: Identifiable, Equatable, Sendable {
    let id: Int  // 0 = Lun ... 6 = Dom
    let label: String
    let count: Int
}

struct MuscleExerciseItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let sets: Int
}

struct MuscleGroupStat: Identifiable, Equatable, Sendable {
    let id: MuscleGroup
    let sets: Int
    let sharePercent: Double
    let exercises: [MuscleExerciseItem]

    init(
        id: MuscleGroup,
        sets: Int,
        sharePercent: Double,
        exercises: [MuscleExerciseItem] = []
    ) {
        self.id = id
        self.sets = sets
        self.sharePercent = sharePercent
        self.exercises = exercises
    }
}

struct TopExerciseStat: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let sessions: Int
    let totalSets: Int
    let bestWeightKg: Double?
}

struct PeriodPRItem: Identifiable, Equatable, Sendable {
    let id: String
    let exerciseName: String
    let label: String
    let date: Date
}

struct PeriodicReportData: Equatable, Sendable {
    let period: ReportPeriod
    let dateRangeLabel: String
    let sessionsCount: Int
    let sessionsDelta: Int?
    let totalDurationSeconds: Int
    let durationDeltaPercent: Double?
    let averageDurationSeconds: Int
    let totalSets: Int
    let setsDeltaPercent: Double?
    let totalVolumeKg: Double
    let volumeDeltaPercent: Double?
    let activeDaysCount: Int
    let weeklyAverageSessions: Double
    let bestStreakInPeriod: Int
    let weekdayDistribution: [WeekdayStat]
    let muscleBreakdown: [MuscleGroupStat]
    let topExercises: [TopExerciseStat]
    let personalRecords: [PeriodPRItem]
    let insights: [String]
    let shareableSummary: String
}
