import SwiftUI

@main
struct PeelDemoApp: App {
    var body: some Scene {
        WindowGroup {
            DemoView()
                .preferredColorScheme(.light)
        }
    }
}
