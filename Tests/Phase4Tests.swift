import Foundation
import Testing

@testable import No_Excuses

struct Phase4Tests {
    @Test func combineRecognizedPagesTrimsAndJoins() {
        let combined = WorkoutOCRService.combineRecognizedPages([
            "  Panca 4x8  ",
            "",
            "   \n ",
            "Squat 3x10\n",
        ])
        #expect(combined == "Panca 4x8\nSquat 3x10")
        #expect(WorkoutOCRService.combineRecognizedPages([]) == "")
        #expect(WorkoutOCRService.combineRecognizedPages(["   ", "\n"]) == "")
    }

    @Test func smartParserUnparsedLinesAndSuggestedTitle() {
        let input = """
            Scheda Push
            Panca Piana 4x8 60kg rec 90s
            Nota generica senza numeri
            Croci manubri 3x12
            """
        let result = SmartWorkoutParser.parse(input)
        #expect(result.suggestedTitle == "Scheda Push")
        #expect(result.exercises.count == 2)
        #expect(result.unparsedLines.contains("Nota generica senza numeri"))
    }
}
