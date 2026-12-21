import SwiftUI
import XCTest

@testable import No_Excuses

final class WorkoutLayoutTests: XCTestCase {
    @MainActor
    func testCompactWorkoutLayouts() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let parent = UIViewController()
        window.rootViewController = parent
        window.isHidden = false
        defer { window.isHidden = true }
        for landscape in [false, true] {
            for (rest, largeText) in [(false, false), (true, false), (false, true)] {
                let exercise = Exercise(
                    type: landscape ? .emom : .reps, name: landscape ? "EMOM" : "Squat con bilanciere",
                    sets: 4, reps: 12, weightKg: 50, emomRounds: 6,
                    subExercises: [SubExercise(name: "Affondi"), SubExercise(name: "Piegamenti")])
                let scheda = Scheda(idScheda: 1, nome: "Test", dataCreazione: "", exercises: [exercise, Exercise(name: "Plank")])
                let store = ActiveWorkoutStore(userId: "layout", scheda: scheda)
                store.isResting = rest
                store.restTotalSeconds = 90
                store.restRemainingSeconds = 72
                let voice = WorkoutVoiceCommandManager()
                let size = landscape ? CGSize(width: 678, height: 320) : CGSize(width: 375, height: 620)
                let view = Group {
                    if landscape {
                        ActiveWorkoutLandscapeView(
                            store: store, voiceCommands: voice, onExitTap: {}, onOverviewTap: {},
                            onNoteTap: {}, onRepCounterTap: {}, onInstructionTap: {})
                    } else {
                        ActiveWorkoutPortraitView(
                            store: store, voiceCommands: voice, onExitTap: {}, onOverviewTap: {},
                            onNoteTap: {}, onRepCounterTap: {}, onInstructionTap: {})
                    }
                }
                .environment(\.verticalSizeClass, landscape ? .compact : .regular)
                .environment(\.colorScheme, .dark)
                .environment(\.dynamicTypeSize, largeText ? .accessibility2 : .large)
                .tint(AppTheme.accent)
                .background(.black)
                let host = UIHostingController(rootView: view)
                host.safeAreaRegions = []
                parent.addChild(host)
                parent.view.addSubview(host.view)
                host.view.frame = CGRect(origin: CGPoint(x: 0, y: 80), size: size)
                host.didMove(toParent: parent)
                host.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(200))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                    XCTAssertTrue(host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true))
                }
                let filename = "layout-\(landscape)-\(rest)" + (largeText ? "-large" : "")
                let attachment = XCTAttachment(image: image)
                attachment.name = filename
                attachment.lifetime = .keepAlways
                add(attachment)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename + ".png")
                try image.pngData()?.write(to: url)
                print("LAYOUT", url.path)
                host.willMove(toParent: nil)
                host.view.removeFromSuperview()
                host.removeFromParent()
            }
        }
    }
}
