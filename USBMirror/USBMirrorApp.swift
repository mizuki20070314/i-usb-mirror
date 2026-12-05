import SwiftUI

@main
struct USBMirrorApp: App {
    @StateObject private var demoService = DemoStreamService()
    @Environment(\.scenePhase) private var scenePhase

    private var isDemoLaunch: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    var body: some Scene {
        WindowGroup {
            ContentView(demoService: demoService)
                .onAppear {
                    if isDemoLaunch {
                        demoService.start()
                    }
                }
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .background && !isDemoLaunch {
                        demoService.stop()
                    }
                }
        }
    }
}
