import SwiftUI

@main
struct USBMirrorApp: App {
    @StateObject private var demoService = DemoStreamService()

    var body: some Scene {
        WindowGroup {
            ContentView(demoService: demoService)
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("-demo") {
                        demoService.start()
                    }
                }
        }
    }
}
