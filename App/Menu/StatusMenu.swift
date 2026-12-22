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
    private var statusItem: NSStatusItem?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var highlightTask: Task<Void, Never>?
    private var settingsWindow: NSWindow?

    private enum Layout {
        static let highlightSize = CGSize(width: 48, height: 24)
        static let width: CGFloat = 288
        static let height: CGFloat = 224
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

    private lazy var highlight: NSPanel = {
        let window = NSPanel(contentRect: CGRect(origin: .zero, size: Layout.highlightSize),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.level = .popUpMenu
        window.collectionBehavior = panel.collectionBehavior
        window.setAccessibilityElement(false)
        return window
    }()

    init(overlay: OverlayController) {
        self.overlay = overlay
    }

    func install() {
        // macOS adds ten points of highlight on each side of the status item.
        let item = NSStatusBar.system.statusItem(withLength: Layout.highlightSize.width - 20)
        statusItem = item
        guard let button = item.button else { return }
        let icon = StatusIconHost(rootView: StatusButtonIcon(presentation: presentation))
        icon.frame = button.bounds
        icon.autoresizingMask = [.width, .height]
        button.addSubview(icon)
        button.toolTip = "cuttle"
        button.setAccessibilityLabel("cuttle")
        button.setAccessibilityValue("Collapsed")
        button.target = self
        button.action = #selector(toggle(_:))
        button.sendAction(on: .leftMouseDown)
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

        panel.setFrameOrigin(origin)
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        let darkBar = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let y = anchor.midY - 1
        highlight.setFrameOrigin(CGPoint(x: anchor.midX - Layout.highlightSize.width / 2,
                                         y: y - Layout.highlightSize.height / 2))
        highlight.contentView = NSHostingView(rootView: Capsule().fill((darkBar ? Color.white : .black).opacity(0.12)))
        // The menu bar draws its own highlight until the physical mouse button is released.
        highlight.alphaValue = 0
        highlight.orderFrontRegardless()
        highlightTask = Task { [weak self] in
            while NSEvent.pressedMouseButtons & 1 != 0 {
                do { try await Task.sleep(for: .milliseconds(5)) } catch { return }
            }
            guard !Task.isCancelled, let self, self.presentation.isVisible else { return }
            self.highlight.alphaValue = 1
        }
        button.setAccessibilityValue("Expanded")
        startMonitoring()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.28, 0.08, 0.18, 1, duration: 0.27)) {
            presentation.isVisible = true
        }
    }

    func close() {
        guard presentation.isVisible else { return }
        stopMonitoring()
        panel.ignoresMouseEvents = true
        highlightTask?.cancel()
        highlight.orderOut(nil)
        statusItem?.button?.setAccessibilityValue("Collapsed")
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let motion: Animation = reduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.25, 0.05, 0.18, 1, duration: 0.26)
        withAnimation(motion, completionCriteria: .removed) {
            presentation.isVisible = false
        } completion: { [weak self] in
            guard let self, !self.presentation.isVisible else { return }
            self.panel.orderOut(nil)
        }
    }

    private var pointerOverButton: Bool {
        guard let button = statusItem?.button, let window = button.window else { return false }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        return rect.insetBy(dx: -10, dy: -1).contains(NSEvent.mouseLocation)
    }

    func windowDidResignKey(_ notification: Notification) {
        // A press on the status item can take focus before its action is delivered.
        guard !pointerOverButton else { return }
        close()
    }

    private func perform(_ action: StatusAction) {
        guard action.isEnabled(overlay: overlay) else { return }
        close()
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
            } else if event.window === self.highlight {
                self.close()
                return nil
            } else if event.window !== self.panel, !self.pointerOverButton {
                self.close()
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: buttons) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.pointerOverButton else { return }
                self.close()
            }
        }
    }

    private func stopMonitoring() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
    }
}

private final class StatusIconHost: NSHostingView<StatusButtonIcon> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct StatusButtonIcon: View {
    @ObservedObject var presentation: StatusMenuPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = presentation.isVisible
        ZStack {
            CuttleMark(size: 21)
                .offset(y: open && !reduceMotion ? 20 : 0)
                .opacity(open ? 0 : 1)
            Image(systemName: "chevron.up")
                .font(.system(size: 10, weight: .semibold))
                .offset(y: open || reduceMotion ? 0 : -14)
                .opacity(open ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.primary)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

private struct TurningArrows: View, Animatable {
    var turns: Double
    var animatableData: Double {
        get { turns }
        set { turns = newValue }
    }

    var body: some View {
        // Sample along the arc of rotation. The two soft edges disappear at rest.
        let motion = abs(sin(turns * .pi))
        ZStack {
            CuttleMark(size: 24).rotationEffect(.degrees(-5 * motion)).opacity(0.20 * motion)
            CuttleMark(size: 24).opacity(1 - 0.32 * motion)
            CuttleMark(size: 24).rotationEffect(.degrees(5 * motion)).opacity(0.20 * motion)
        }
        .rotationEffect(.degrees(360 * turns))
        .blur(radius: 0.35 * motion)
    }
}

private struct StatusMenuView: View {
    @ObservedObject var overlay: OverlayController
    @ObservedObject var presentation: StatusMenuPresentation
    let perform: (StatusAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var turns = 0.0
    @AppStorage("surface") private var surface = "system"

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PanelChrome.large, style: .continuous)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TurningArrows(turns: turns)
                    .foregroundStyle(.primary.opacity(0.84))
                    .onChange(of: presentation.isVisible, initial: true) { _, open in
                        guard open, !reduceMotion else { return }
                        withAnimation(.timingCurve(0.38, 0.02, 0.16, 1, duration: 0.78).delay(0.06)) {
                            turns += 1
                        }
                    }
                Text("cuttle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(height: 32)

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
        .scaleEffect(presentation.isVisible || reduceMotion ? 1 : 0.32, anchor: .top)
        .opacity(presentation.isVisible ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.12) :
            .timingCurve(0.2, 0.76, 0.22, 1, duration: presentation.isVisible ? 0.34 : 0.22),
            value: presentation.isVisible)
        .allowsHitTesting(presentation.isVisible)
        .accessibilityHidden(!presentation.isVisible)
    }
}
