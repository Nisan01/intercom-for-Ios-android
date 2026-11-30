import SwiftUI
import UIKit

@main
struct IntercomApp: App {

    @StateObject private var engine = IntercomEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
                .preferredColorScheme(.dark)
                .onAppear {
                    engine.start()
                }
        }
    }
}
