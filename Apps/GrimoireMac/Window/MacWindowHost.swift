import AppKit

@MainActor
final class MacWindowHost {
    weak var window: NSWindow?
    var closeBridge: WindowCloseBridge?
}
