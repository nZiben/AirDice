import SwiftUI

@main
struct AirDiceApp: App {
    @State private var model = AirDiceModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some Scene {
        WindowGroup {
            BoardView(model: model)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        model.setActive(true)
                    } else if phase == .background {
                        model.setActive(false)
                    }
                }
                .onChange(of: reduceMotion, initial: true) { _, value in
                    model.reduceMotion = value
                }
        }
    }
}

extension Color {
    static let airAccent = Color(red: 0.76, green: 0.98, blue: 0.54)
    static let airBackground = Color(red: 0.035, green: 0.059, blue: 0.080)
    static let airPanel = Color(red: 0.059, green: 0.094, blue: 0.126)
}
