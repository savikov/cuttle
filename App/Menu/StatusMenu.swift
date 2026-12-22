import AppKit
import SwiftUI

private enum StatusAction: String, CaseIterable {
    case openFiles = "o"
    case dropTarget
    case settings = ","
    case quit = "q"

    var symbol: String {
        switch self {
        case .openFiles: "folder"
        case .dropTarget: "square.dashed"
        case .settings: "gearshape"
        case .quit: "power"
        }
    }

    var shortcut: String? {
        self == .dropTarget ? nil : "⌘" + rawValue.uppercased()
    }

    func title(targetVisible: Bool) -> String {
        switch self {
        case .openFiles: "Open Files…"
        case .dropTarget: targetVisible ? "Hide Drop Target" : "Show Drop Target"
        case .settings: "Settings…"
        case .quit: "Quit cuttle"
        }
    }

    @MainActor func isEnabled(overlay: OverlayController) -> Bool {
        self == .openFiles ? !overlay.stage.isBusy : !overlay.isChoosingFiles
    }
}

@MainActor private final class StatusMenuPresentation: ObservableObject {
    @Published var isVisible = false
}

@MainActor final class StatusMenuController: NSObject, NSWindowDelegate {
    private let overlay: OverlayController
    private let presentation = StatusMenuPresentation()
    private let closedIcon = StatusMenuController.statusIcon(expanded: false)
    private let openIcon = StatusMenuController.statusIcon(expanded: true)
    private var statusItem: NSStatusItem?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var dismissal: Task<Void, Never>?
    private var settingsWindow: NSWindow?

    private enum Layout {
        static let width: CGFloat = 288
        static let height: CGFloat = 248
        static let shadow: CGFloat = 20
        static let gap: CGFloat = 6
        static let edge: CGFloat = 8
    }

    private lazy var panel: NSPanel = {
        let frame = CGRect(x: 0, y: 0, width: Layout.width + 2 * Layout.shadow,
                           height: Layout.height + Layout.shadow)
        let panel = DropPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: true)
        panel.delegate = self
        panel.dismiss = { [weak self] in self?.close() }
        panel.animationBehavior = .none
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.setAccessibilityTitle("cuttle menu")
        panel.contentView = NSHostingView(rootView: StatusMenuView(overlay: overlay, presentation: presentation,
                                                                  perform: { [weak self] in self?.perform($0) })
            .frame(width: Layout.width, height: Layout.height)
            .padding(.horizontal, Layout.shadow)
            .padding(.bottom, Layout.shadow))
        return panel
    }()

    init(overlay: OverlayController) {
        self.overlay = overlay
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: 36)
        statusItem = item
        guard let button = item.button else { return }
        button.image = closedIcon
        button.toolTip = "cuttle"
        button.setAccessibilityLabel("cuttle")
        button.setAccessibilityValue("Collapsed")
        button.target = self
        button.action = #selector(toggle(_:))
    }

    private static func statusIcon(expanded: Bool) -> NSImage {
        let icon = NSImage(size: NSSize(width: 34, height: 22), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            if expanded {
                let pill = rect.insetBy(dx: 1, dy: 1)
                context.setFillColor(NSColor.black.withAlphaComponent(0.18).cgColor)
                context.addPath(CGPath(roundedRect: pill, cornerWidth: pill.height / 2,
                                       cornerHeight: pill.height / 2, transform: nil))
                context.fillPath()
                context.setStrokeColor(NSColor.black.cgColor)
                context.setLineWidth(1.55)
                context.setLineCap(.round)
                context.setLineJoin(.round)
                context.move(to: CGPoint(x: rect.midX - 3.5, y: rect.midY + 1.5))
                context.addLine(to: CGPoint(x: rect.midX, y: rect.midY - 2))
                context.addLine(to: CGPoint(x: rect.midX + 3.5, y: rect.midY + 1.5))
                context.strokePath()
            } else {
                let mark = CGRect(x: rect.midX - 10.5, y: rect.midY - 10.5, width: 21, height: 21)
                context.setFillColor(NSColor.black.cgColor)
                context.addPath(ConversionArrows().path(in: mark).cgPath)
                context.fillPath()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }

    @objc private func toggle(_ button: NSStatusBarButton) {
        if presentation.isVisible {
            close()
            return
        }
        guard !overlay.isChoosingFiles, let window = button.window else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: anchor.midX, y: anchor.midY)) })
                ?? window.screen else { return }
        let available = screen.visibleFrame
        let left = min(max(anchor.midX - Layout.width / 2, available.minX + Layout.edge),
                       available.maxX - Layout.width - Layout.edge)
        let top = min(anchor.minY, available.maxY) - Layout.gap
        let origin = CGPoint(x: left - Layout.shadow, y: top - panel.frame.height)

        dismissal?.cancel()
        panel.setFrameOrigin(origin)
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        button.image = openIcon
        button.setAccessibilityValue("Expanded")
        startMonitoring()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .spring(duration: 0.35, bounce: 0.04)) {
            presentation.isVisible = true
        }
    }

    func close(animated: Bool = true) {
        guard presentation.isVisible else { return }
        stopMonitoring()
        panel.ignoresMouseEvents = true
        statusItem?.button?.image = closedIcon
        statusItem?.button?.setAccessibilityValue("Collapsed")
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.12 : 0.19
        if animated {
            withAnimation(.easeIn(duration: duration)) { presentation.isVisible = false }
            dismissal = Task { [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.panel.orderOut(nil)
            }
        } else {
            presentation.isVisible = false
            panel.orderOut(nil)
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    private func perform(_ action: StatusAction) {
        guard action.isEnabled(overlay: overlay) else { return }
        close(animated: false)
        switch action {
        case .openFiles: overlay.openFiles()
        case .dropTarget: overlay.toggleTarget()
        case .settings: showSettings()
        case .quit: NSApp.terminate(nil)
        }
    }

    private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 450, height: 490),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.title = "cuttle Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(overlay: overlay))
            window.contentMinSize = NSSize(width: 380, height: 340)
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func startMonitoring() {
        let buttons: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: buttons.union(.keyDown)) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                guard event.window === self.panel else { return event }
                if event.keyCode == 53 {
                    self.close()
                    return nil
                }
                let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                if modifiers == .command, let key = event.charactersIgnoringModifiers?.lowercased(),
                   let action = StatusAction(rawValue: key) {
                    self.perform(action)
                    return nil
                }
            } else if event.window !== self.panel, event.window !== self.statusItem?.button?.window {
                self.close()
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: buttons) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
    }

    private func stopMonitoring() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
    }
}

private struct StatusMenuView: View {
    @ObservedObject var overlay: OverlayController
    @ObservedObject var presentation: StatusMenuPresentation
    let perform: (StatusAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("surface") private var surface = "system"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PanelChrome.large, style: .continuous)
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                CuttleMark(size: 53)
                    .foregroundStyle(.primary)
                    .opacity(presentation.isVisible ? 0.18 : 0.80)
                    .scaleEffect(presentation.isVisible || reduceMotion ? 1 : 0.38)
                    .offset(y: presentation.isVisible || reduceMotion ? 15 : -23)
                Text("cuttle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .padding(.top, 5)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(height: 56, alignment: .top)

            VStack(spacing: 2) {
                ForEach(StatusAction.allCases, id: \.self) { action in
                    Button { perform(action) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: action.symbol)
                                .frame(width: 16)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            Text(action.title(targetVisible: overlay.stage == .target))
                                .foregroundStyle(.primary.opacity(0.90))
                            Spacer()
                            if let shortcut = action.shortcut {
                                Text(shortcut)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                        }
                        .font(.system(size: 13))
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PanelPressStyle(hoverRadius: PanelChrome.small))
                    .disabled(!action.isEnabled(overlay: overlay))
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(Surface(shape: shape, solid: surface == "solid" || reduceTransparency))
        .overlay { shape.strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false) }
        .background {
            shape.fill(.black.opacity(0.22))
                .blur(radius: 9).offset(y: 5)
                .allowsHitTesting(false)
        }
        .scaleEffect(presentation.isVisible || reduceMotion ? 1 : 0.62, anchor: .top)
        .opacity(presentation.isVisible ? 1 : 0)
        .allowsHitTesting(presentation.isVisible)
        .accessibilityHidden(!presentation.isVisible)
    }
}
