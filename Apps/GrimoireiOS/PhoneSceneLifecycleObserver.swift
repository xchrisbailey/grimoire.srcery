import GrimoireShell
import SwiftUI
import UIKit

/// Coordinates scene background suspension and active-foreground resume with `PhoneLibraryController`.
struct PhoneSceneLifecycleObserver: ViewModifier {
    let controller: PhoneLibraryController
    let window: WindowState

    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase) { _, phase in
                controller.handleScenePhase(phase, for: window)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                controller.handleDidEnterBackground(for: window)
            }
    }
}
