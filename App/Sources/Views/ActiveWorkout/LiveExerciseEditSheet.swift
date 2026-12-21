import SwiftUI

struct LiveExerciseEditSheet: View {
    let exercise: Exercise
    let isCurrentExercise: Bool
    let minSets: Int
    let minEmomRounds: Int
    let onSave: (Exercise, Bool) -> Void

    @State private var updateTemplate = false

    var body: some View {
        ExerciseEditorSheet(
            exercise: exercise, isNew: false,
            liveTemplate: $updateTemplate,
            minimumSets: isCurrentExercise ? minSets : 1,
            minimumRounds: isCurrentExercise ? minEmomRounds : 1,
            suggestionsProvider: { _ in [] },
            onSave: { updated in onSave(updated, updateTemplate) }
        )
    }
}
