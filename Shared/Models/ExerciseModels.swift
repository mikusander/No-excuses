import Foundation

/// Tipologie di esercizio supportate dall'app (100% compatibili con il formato Supabase esistente).
enum ExerciseType: String, Codable, CaseIterable, Sendable {
    case reps
    case isometry
    case cardio
    case superset
    case circuit
    case emom
    case pyramid

    var displayName: String {
        switch self {
        case .reps: return "Ripetizioni"
        case .isometry: return "Isometria"
        case .cardio: return "Cardio"
        case .superset: return "Superset"
        case .circuit: return "Circuito"
        case .emom: return "EMOM"
        case .pyramid: return "Piramidale"
        }
    }

    var badgeName: String {
        switch self {
        case .reps: return "REPS"
        case .isometry: return "ISOMETRIA"
        case .cardio: return "CARDIO"
        case .superset: return "SUPERSET"
        case .circuit: return "CIRCUITO"
        case .emom: return "EMOM"
        case .pyramid: return "PIRAMIDE"
        }
    }

    var systemImage: String {
        switch self {
        case .reps: return "dumbbell.fill"
        case .isometry: return "timer"
        case .cardio: return "heart.fill"
        case .superset: return "square.stack.3d.up.fill"
        case .circuit: return "arrow.trianglehead.2.clockwise.rotate.90"
        case .emom: return "stopwatch.fill"
        case .pyramid: return "chart.line.uptrend.xyaxis"
        }
    }

    var isComplex: Bool {
        switch self {
        case .superset, .circuit, .emom, .pyramid: return true
        case .reps, .isometry, .cardio: return false
        }
    }
}

enum SubExerciseType: String, Codable, CaseIterable, Sendable {
    case reps
    case isometry
    case cardio

    var displayName: String {
        switch self {
        case .reps: return "Ripetizioni"
        case .isometry: return "Isometria"
        case .cardio: return "Cardio"
        }
    }

    var isDurationBased: Bool {
        self == .isometry || self == .cardio
    }

    var singleExerciseType: ExerciseType {
        switch self {
        case .reps: return .reps
        case .isometry: return .isometry
        case .cardio: return .cardio
        }
    }
}

enum GroupCategory: String, Codable, Sendable {
    case superset
    case circuit
}

enum TrackingMode: String, Codable, Sendable {
    case repsLoad = "reps_load"
    case stopwatch
}

struct SubExercise: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var name: String
    var type: SubExerciseType
    var reps: Int
    var durationSeconds: Int
    var weightKg: Double?
    var instructionNote: String?

    init(
        id: String = UUID().uuidString,
        name: String,
        type: SubExerciseType = .reps,
        reps: Int = 10,
        durationSeconds: Int = 0,
        weightKg: Double? = nil,
        instructionNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.weightKg = weightKg
        self.instructionNote = instructionNote
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case type
        case reps
        case durationSeconds = "duration_seconds"
        case weightKg = "weight_kg"
        case instructionNote = "instruction_note"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.type = try container.decodeIfPresent(SubExerciseType.self, forKey: .type) ?? .reps
        self.reps = max(0, try container.decodeIfPresent(Int.self, forKey: .reps) ?? 0)
        self.durationSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? 0)
        self.weightKg = try container.decodeIfPresent(Double.self, forKey: .weightKg)
        self.instructionNote = try container.decodeIfPresent(String.self, forKey: .instructionNote)
    }
}

struct PyramidStep: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var type: SubExerciseType
    var reps: Int
    var durationSeconds: Int
    var restSeconds: Int
    var weightKg: Double?
    var instructionNote: String?

    init(
        id: String = UUID().uuidString,
        type: SubExerciseType = .reps,
        reps: Int = 10,
        durationSeconds: Int = 0,
        restSeconds: Int = 60,
        weightKg: Double? = nil,
        instructionNote: String? = nil
    ) {
        self.id = id
        self.type = type
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.restSeconds = restSeconds
        self.weightKg = weightKg
        self.instructionNote = instructionNote
    }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case reps
        case durationSeconds = "duration_seconds"
        case restSeconds = "rest_seconds"
        case weightKg = "weight_kg"
        case instructionNote = "instruction_note"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.type = try container.decodeIfPresent(SubExerciseType.self, forKey: .type) ?? .reps
        self.reps = max(0, try container.decodeIfPresent(Int.self, forKey: .reps) ?? 0)
        self.durationSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? 0)
        self.restSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .restSeconds) ?? 0)
        self.weightKg = try container.decodeIfPresent(Double.self, forKey: .weightKg)
        self.instructionNote = try container.decodeIfPresent(String.self, forKey: .instructionNote)
    }

    var targetLabel: String {
        if type.isDurationBased {
            return isMaxTarget(durationSeconds) ? "MAX · \(type.displayName)" : "\(formatDuration(durationSeconds)) · \(type.displayName)"
        }
        return isMaxTarget(reps) ? "MAX reps" : "\(reps) reps"
    }
}

struct Exercise: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var type: ExerciseType
    var name: String
    var sets: Int
    var reps: Int
    var durationSeconds: Int
    var restSeconds: Int
    var transitionRestSeconds: Int
    var weightKg: Double?
    var orderIndex: Int
    var groupCategory: GroupCategory?
    var trackingMode: TrackingMode?
    var lapDurationsSeconds: [Int]?
    var totalCircuitDurationSeconds: Int?
    var emomRounds: Int?
    var emomRoundDuration: Int?
    var pyramidSteps: [PyramidStep]?
    var subExercises: [SubExercise]?
    var instructionNote: String?
    var autoCountType: String?
    var completedSetsRecords: [Double?]?

    init(
        id: String = UUID().uuidString,
        type: ExerciseType = .reps,
        name: String,
        sets: Int = 3,
        reps: Int = 10,
        durationSeconds: Int = 0,
        restSeconds: Int = 60,
        transitionRestSeconds: Int = 0,
        weightKg: Double? = nil,
        orderIndex: Int = 0,
        groupCategory: GroupCategory? = nil,
        trackingMode: TrackingMode? = nil,
        lapDurationsSeconds: [Int]? = nil,
        totalCircuitDurationSeconds: Int? = nil,
        emomRounds: Int? = nil,
        emomRoundDuration: Int? = nil,
        pyramidSteps: [PyramidStep]? = nil,
        subExercises: [SubExercise]? = nil,
        instructionNote: String? = nil,
        autoCountType: String? = nil,
        completedSetsRecords: [Double?]? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.sets = max(1, sets)
        self.reps = max(0, reps)
        self.durationSeconds = max(0, durationSeconds)
        self.restSeconds = max(0, restSeconds)
        self.transitionRestSeconds = max(0, transitionRestSeconds)
        self.weightKg = weightKg
        self.orderIndex = max(0, orderIndex)
        self.groupCategory = groupCategory
        self.trackingMode = trackingMode
        self.lapDurationsSeconds = lapDurationsSeconds
        self.totalCircuitDurationSeconds = totalCircuitDurationSeconds
        self.emomRounds = emomRounds
        self.emomRoundDuration = emomRoundDuration
        self.pyramidSteps = pyramidSteps
        self.subExercises = subExercises
        self.instructionNote = instructionNote
        self.autoCountType = autoCountType
        self.completedSetsRecords = completedSetsRecords
    }

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case sets
        case reps
        case durationSeconds = "duration_seconds"
        case restSeconds = "rest_seconds"
        case transitionRestSeconds = "transition_rest_seconds"
        case weightKg = "weight_kg"
        case orderIndex = "order_index"
        case groupCategory = "group_category"
        case trackingMode = "tracking_mode"
        case lapDurationsSeconds = "lap_durations_seconds"
        case totalCircuitDurationSeconds = "total_circuit_duration_seconds"
        case emomRounds = "emom_rounds"
        case emomRoundDuration = "emom_round_duration"
        case pyramidSteps = "pyramid_steps"
        case subExercises
        case instructionNote = "instruction_note"
        case autoCountType = "auto_count_type"
        case completedSetsRecords = "completed_sets_records"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.type = try container.decodeIfPresent(ExerciseType.self, forKey: .type) ?? .reps
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.sets = max(1, try container.decodeIfPresent(Int.self, forKey: .sets) ?? 1)
        self.reps = max(0, try container.decodeIfPresent(Int.self, forKey: .reps) ?? 0)
        self.durationSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? 0)
        self.restSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .restSeconds) ?? 0)
        self.transitionRestSeconds = max(0, try container.decodeIfPresent(Int.self, forKey: .transitionRestSeconds) ?? 0)
        self.weightKg = try container.decodeIfPresent(Double.self, forKey: .weightKg)
        self.orderIndex = max(0, try container.decodeIfPresent(Int.self, forKey: .orderIndex) ?? 0)
        self.groupCategory = try container.decodeIfPresent(GroupCategory.self, forKey: .groupCategory)
        self.trackingMode = try container.decodeIfPresent(TrackingMode.self, forKey: .trackingMode)
        self.lapDurationsSeconds = try container.decodeIfPresent([Int].self, forKey: .lapDurationsSeconds)
        self.totalCircuitDurationSeconds = try container.decodeIfPresent(Int.self, forKey: .totalCircuitDurationSeconds)
        self.emomRounds = try container.decodeIfPresent(Int.self, forKey: .emomRounds)
        self.emomRoundDuration = try container.decodeIfPresent(Int.self, forKey: .emomRoundDuration)
        self.pyramidSteps = try container.decodeIfPresent([PyramidStep].self, forKey: .pyramidSteps)
        self.subExercises = try container.decodeIfPresent([SubExercise].self, forKey: .subExercises)
        self.instructionNote = try container.decodeIfPresent(String.self, forKey: .instructionNote)
        self.autoCountType = try container.decodeIfPresent(String.self, forKey: .autoCountType)
        self.completedSetsRecords = try container.decodeIfPresent([Double?].self, forKey: .completedSetsRecords)
    }

    var effectiveEmomRounds: Int {
        max(1, emomRounds ?? 1)
    }

    var effectiveEmomRoundDuration: Int {
        max(1, emomRoundDuration ?? (durationSeconds > 0 ? durationSeconds : 60))
    }

    var summaryLine: String {
        switch type {
        case .reps:
            let repLabel = isMaxTarget(reps) ? "MAX reps" : "\(reps) reps"
            return "\(sets) set · \(repLabel) · \(formatDuration(restSeconds)) rec."
        case .isometry, .cardio:
            let durLabel = isMaxTarget(durationSeconds) ? "MAX" : formatDuration(durationSeconds)
            return "\(sets) set · \(durLabel) · \(formatDuration(restSeconds)) rec."
        case .superset:
            let count = subExercises?.count ?? 0
            return "\(sets) round · \(count) esercizi · \(formatDuration(restSeconds)) rec."
        case .circuit:
            let count = subExercises?.count ?? 0
            return "\(sets) giri · \(count) stazioni · \(formatDuration(restSeconds)) rec."
        case .emom:
            let setLabel = sets == 1 ? "1 set" : "\(sets) set"
            return "\(setLabel) · \(effectiveEmomRounds) round × \(formatDuration(effectiveEmomRoundDuration))"
        case .pyramid:
            let count = pyramidSteps?.count ?? 0
            return "\(count) step piramidali"
        }
    }
}

// MARK: - Helper Formattazione Condivisi

func isMaxTarget(_ value: Int) -> Bool {
    value <= 0
}

func formatDuration(_ seconds: Int) -> String {
    let safe = max(0, seconds)
    let minutes = safe / 60
    let secs = safe % 60
    return String(format: "%02d:%02d", minutes, secs)
}

func formatDurationCompact(_ seconds: Int) -> String {
    let safe = max(0, seconds)
    let hours = safe / 3600
    let minutes = (safe % 3600) / 60
    let secs = safe % 60
    if hours > 0 {
        return "\(hours)h \(minutes)m"
    }
    if minutes > 0 && secs > 0 {
        return "\(minutes)m \(secs)s"
    }
    if minutes > 0 {
        return "\(minutes) min"
    }
    return "\(secs)s"
}

func formatWeight(_ weightKg: Double?) -> String {
    guard let w = weightKg, w.isFinite, w > 0 else {
        return "Corpo libero"
    }
    let formatted = w.formatted(.number.locale(Locale(identifier: "it_IT")).precision(.fractionLength(0...2)))
    return "\(formatted) kg"
}
