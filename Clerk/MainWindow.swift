import AppKit
import SwiftUI

/// Clerk's one window: a sidebar with the meetings, and the prep or a meeting's notes. For a meeting it becomes a small panel: on top of other windows, under the
/// camera (so you look at the camera when you read it), and hidden from screen sharing. After the
/// meeting it is a normal window again. The normal window and the panel each keep their own place.
@MainActor
final class MainWindow {
    static let panelWidth: CGFloat = 360
    static let panelHeightWithTalkingPoints: CGFloat = 300

    private static let normalStyle: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    private static let autosaveName = "MainWindow"
    private static let panelFrameKey = "MeetingPanelFrame"
    private static let cameraGap: CGFloat = 8

    private let window: NSWindow
    private let meeting: Meeting
    private var normalFrame: NSRect?

    init(meeting: Meeting, prep: Prep) {
        self.meeting = meeting
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
            styleMask: Self.normalStyle,
            backing: .buffered,
            defer: false
        )
        window.title = "Clerk"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 720, height: 400)
        let root = ContentView(meeting: meeting, prep: prep) { [weak self] isMeeting in self?.setMeetingMode(isMeeting) }
        let host = NSHostingController(rootView: root)
        // Never `.preferredContentSize`: on macOS 26 it can recurse and crash.
        host.sizingOptions = []
        window.contentViewController = host
        // Setting the view controller sizes the window to its smallest size: set the first size again.
        window.setContentSize(NSSize(width: 900, height: 620))
        if !window.setFrameUsingName(Self.autosaveName) { window.center() }
        window.setFrameAutosaveName(Self.autosaveName)
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    func setMeetingMode(_ isMeeting: Bool) {
        if isMeeting {
            normalFrame = window.frame
            // While it is a panel, the window must not save its place as the normal window's place.
            window.setFrameAutosaveName("")
            window.styleMask = [.borderless]
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.sharingType = .none
            window.isMovableByWindowBackground = true
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.setFrame(panelFrame, display: true)
            window.orderFrontRegardless()
        } else {
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.panelFrameKey)
            window.styleMask = Self.normalStyle
            window.level = .normal
            window.collectionBehavior = []
            window.sharingType = .readOnly
            window.isMovableByWindowBackground = false
            window.backgroundColor = .windowBackgroundColor
            window.isOpaque = true
            window.title = "Clerk"
            if let normalFrame { window.setFrame(normalFrame, display: true) }
            window.setFrameAutosaveName(Self.autosaveName)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }

    /// The panel keeps its top centre: its last place if that is still on a screen, else the top centre
    /// of the main screen (the built-in screen has the camera), just under the menu bar. Its height
    /// changes with its contents, and the top centre keeps it centred under the camera.
    private var panelFrame: NSRect {
        // Measure a copy of the view: the window's own view can still show the prep screen.
        let size = NSHostingView(rootView: MeetingView(meeting: meeting)).fittingSize
        let visible = NSScreen.screens.first?.visibleFrame ?? .zero
        var topCentre = NSPoint(x: visible.midX, y: visible.maxY - Self.cameraGap)
        if let string = UserDefaults.standard.string(forKey: Self.panelFrameKey) {
            let saved = NSRectFromString(string)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(saved) }) {
                topCentre = NSPoint(x: saved.midX, y: saved.maxY)
            }
        }
        return NSRect(x: topCentre.x - size.width / 2, y: topCentre.y - size.height, width: size.width, height: size.height)
    }
}
