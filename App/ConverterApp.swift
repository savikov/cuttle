import AppKit

@main @MainActor struct ConverterApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = ConverterDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor final class ConverterDelegate: NSObject, NSApplicationDelegate {
    private let overlay = OverlayController()
    private lazy var statusMenu = StatusMenuController(overlay: overlay)
    private lazy var monitor = FileDragMonitor(show: { [weak self] in
        self?.overlay.revealForDrag() ?? false
    }, hide: { [weak self] in self?.overlay.endDrag() })

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        overlay.layout()
        statusMenu.close()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay.onDismiss = { [weak self] in self?.monitor.reset() }
        statusMenu.install()
        monitor.start()
    }
}
