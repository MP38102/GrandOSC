import SwiftUI

@main
struct GrandOSCApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ConsoleView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}
