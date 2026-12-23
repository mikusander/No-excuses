import Foundation
import Testing

@testable import No_Excuses

@MainActor
struct Phase3Tests {
    @Test func folderUpdateNameAndColor() {
        let userId = "test-phase3-\(UUID().uuidString)"
        defer { AppGroupStore.delete(fileName: "folders_\(userId).json") }

        let initial = FolderRepository.createFolder(name: "Push", color: "#FF5E00", userId: userId)
        guard let folder = initial.folders.first else {
            Issue.record("Cartella non creata")
            return
        }

        _ = FolderRepository.assignScheda(schedaId: 101, to: folder.id, userId: userId)
        _ = FolderRepository.assignScheda(schedaId: 202, to: folder.id, userId: userId)

        let updated = FolderRepository.updateFolder(
            folderId: folder.id,
            newName: "Upper Body",
            color: "#3B82F6",
            userId: userId
        )

        #expect(updated.folders.count == 1)
        #expect(updated.folders[0].name == "Upper Body")
        #expect(updated.folders[0].color == "#3B82F6")
        #expect(updated.assignments["101"] == folder.id)
        #expect(updated.assignments["202"] == folder.id)
        #expect(updated.folders[0].schedeOrder == ["101", "202"])
    }

    @Test func schedaSortingModes() {
        let store = SchedeStore()
        let alpha = Scheda(idScheda: 1, nome: "Push Day", dataCreazione: "2026-01-01T00:00:00Z", exercises: [])
        let beta = Scheda(idScheda: 2, nome: "Arms", dataCreazione: "2026-01-02T00:00:00Z", exercises: [])
        let gamma = Scheda(idScheda: 3, nome: "Legs", dataCreazione: "2026-01-03T00:00:00Z", exercises: [])
        let list = [alpha, beta, gamma]

        let now = Date()
        let lastDates: [Int: Date] = [
            1: now.addingTimeInterval(-86400 * 5),
            2: now.addingTimeInterval(-3600),
            3: now.addingTimeInterval(-86400 * 2),
        ]

        let recent = store.sortedSchede(from: list, lastExecutionDates: lastDates, sortOrder: .recent)
        #expect(recent.map(\.idScheda) == [1, 2, 3])

        let lastExec = store.sortedSchede(from: list, lastExecutionDates: lastDates, sortOrder: .lastExecuted)
        #expect(lastExec.map(\.idScheda) == [2, 3, 1])

        let alphabetical = store.sortedSchede(from: list, lastExecutionDates: lastDates, sortOrder: .alphabetical)
        #expect(alphabetical.map(\.nome) == ["Arms", "Legs", "Push Day"])
    }

    @Test func weightDecimalParsingAndFormatting() {
        #expect(QuickWeightEditSheet.parseWeight("12,5") == 12.5)
        #expect(QuickWeightEditSheet.parseWeight("12.") == 12.0)
        #expect(QuickWeightEditSheet.parseWeight("12,") == 12.0)
        #expect(QuickWeightEditSheet.parseWeight("7,25") == 7.25)
        #expect(QuickWeightEditSheet.parseWeight("0") == nil)
        #expect(QuickWeightEditSheet.parseWeight("") == nil)
        #expect(QuickWeightEditSheet.parseWeight("   ") == nil)
        #expect(QuickWeightEditSheet.parseWeight("-5") == nil)

        #expect(QuickWeightEditSheet.formatWeightInput(12.5) == "12,5")
        #expect(QuickWeightEditSheet.formatWeightInput(60.0) == "60")
        #expect(QuickWeightEditSheet.formatWeightInput(nil) == "")
        #expect(QuickWeightEditSheet.formatWeightInput(0) == "")
    }
}
