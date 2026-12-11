import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        ExternalOpens.shared.prepareTermination() ? .terminateNow : .terminateCancel
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        ExternalOpens.shared.finishLaunching()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        ExternalOpens.shared.open(urls)
    }
}
