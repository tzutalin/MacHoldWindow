import AppKit
import ApplicationServices

/// Ensures the app is trusted for Accessibility. Until it is, shows a setup guide
/// that takes the user to the right System Settings page and walks them through it.
@MainActor
enum PermissionGate {
    private static var guide: PermissionGuideWindow?
    private static var timer: Timer?
    private static var pending: [@MainActor () -> Void] = []
    /// Set by the app: "Create First Holder" on the finished guide.
    static var onCreateFrame: (@MainActor () -> Void)?

    static var isTrusted: Bool { AXIsProcessTrusted() }
    /// Optional: lets pinned frames show a live view of their window when it is covered.
    static var canMirror: Bool { CGPreflightScreenCaptureAccess() }
    private static var suggestedMirror = false

    /// Called when the user pins a frame: without Screen Recording, opens the guide
    /// (once per launch) so they can turn it on. Pinning is a click on our bar, so
    /// bringing the guide forward doesn't steal focus from another app.
    static func suggestMirrorIfNeeded() {
        guard isTrusted, !canMirror, !suggestedMirror else { return }
        suggestedMirror = true
        showGuide()
    }

    /// Adds HoldWindow to the Screen Recording list and opens that Settings page.
    static func openScreenRecordingSettings() {
        _ = CGRequestScreenCaptureAccess()
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    static func ensureTrusted(then: @escaping @MainActor () -> Void) {
        if isTrusted { then(); return }
        pending.append(then)
        showGuide()
    }

    /// Opens the guide whether or not access is granted (menu: "Permissions Guide…").
    static func showGuide() {
        let g = guide ?? PermissionGuideWindow()
        guide = g
        g.update(trusted: isTrusted, mirror: canMirror)
        g.show()
        startPolling()
    }

    /// Adds HoldWindow to the Accessibility list (switched off) so the user only has to
    /// flip its switch, then opens that Settings page.
    static func openAccessibilitySettings() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    /// Test hook (`--render-guide <dir>`): writes guide-waiting.png and guide-ready.png.
    static func renderGuide(to dir: String) {
        let g = PermissionGuideWindow()
        for (trusted, name) in [(false, "guide-waiting"), (true, "guide-ready")] {
            g.update(trusted: trusted, mirror: false)
            g.render(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    fileprivate static func guideClosed() {
        guide = nil
        if pending.isEmpty { timer?.invalidate(); timer = nil }
    }

    private static func startPolling() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { poll() }
        }
    }

    private static func poll() {
        let trusted = isTrusted
        guide?.update(trusted: trusted, mirror: canMirror)
        guard trusted else { return }
        // Keep polling while the guide is open so the Screen Recording status stays current.
        if guide == nil { timer?.invalidate(); timer = nil }
        let callbacks = pending; pending = []
        callbacks.forEach { $0() }
        // Granted while the user was in System Settings: bring them back to the next step.
        if !callbacks.isEmpty { guide?.show() }
    }
}

/// The setup guide window.
@MainActor
private final class PermissionGuideWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let settingsButton = NSButton(title: L("Open System Settings"), target: nil, action: nil)
    private let createButton = NSButton(title: L("Create First Holder"), target: nil, action: nil)
    private let doneButton = NSButton(title: L("Done"), target: nil, action: nil)
    private let revealButton = NSButton(title: L("Show HoldWindow.app"), target: nil, action: nil)
    private let steps = NSStackView()
    private let help = NSStackView()
    private let preview = SettingsPreview()
    private let nextStep = NSTextField(labelWithString: "")
    private let iconHint = NSTextField(wrappingLabelWithString: L("Can't see the icon in the menu bar? Open HoldWindow again to show its menu."))
    private let titleLabel = NSTextField(labelWithString: "")
    private let mirrorSection = NSStackView()
    private let mirrorIcon = NSImageView()
    private let mirrorLabel = NSTextField(wrappingLabelWithString: "")
    private let mirrorButton = NSButton(title: L("Allow Screen Recording"), target: nil, action: nil)
    /// The app the user was in when the guide opened; it gets focus back on close.
    private var previousApp: NSRunningApplication?

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 10),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = L("Set Up HoldWindow")
        window.isReleasedWhenClosed = false
        window.level = .modalPanel   // above pinned holders (.floating), which would otherwise cover it
        window.delegate = self
        window.contentView = buildContent()
        applyLayoutDirection(window.contentView!)
        window.center()
    }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        if !window.isVisible, front != .current { previousApp = front }
        window.makeKeyAndOrderFront(nil)
        // activate() is cooperative and loses to the app the user just dragged from,
        // so put the guide in front even while we stay inactive.
        window.orderFrontRegardless()
        NSApp.activate()
    }

    func close() { window.close() }

    func render(to url: URL) {
        // Lay the window out on screen-less coordinates far off any display, then snapshot it.
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFrontRegardless()
        window.displayIfNeeded()
        guard let view = window.contentView else { return }
        let scale = window.backingScaleFactor
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * scale),
                                   pixelsHigh: Int(view.bounds.height * scale), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = view.bounds.size
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor.windowBackgroundColor.setFill()
        view.bounds.fill()
        view.layer?.render(in: ctx.cgContext) ?? view.displayIgnoringOpacity(view.bounds, in: ctx)
        NSGraphicsContext.restoreGraphicsState()
        window.orderOut(nil)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    func windowWillClose(_ notification: Notification) {
        PermissionGate.guideClosed()
        // Hand focus back to where the user was (the other allowed use of activate, besides
        // clicking a holder's bar or mirror). Skipped if they already moved on.
        let previous = previousApp
        previousApp = nil
        guard NSApp.isActive, let previous, !previous.isTerminated else { return }
        previous.activate()
    }

    func update(trusted: Bool, mirror: Bool) {
        mirrorSection.isHidden = !trusted
        mirrorIcon.image = NSImage(systemSymbolName: mirror ? "checkmark.circle.fill" : "circle",
                                   accessibilityDescription: nil)
        mirrorIcon.contentTintColor = mirror ? .systemGreen : .tertiaryLabelColor
        mirrorLabel.stringValue = mirror
            ? L("Screen Recording is on.")
            : L("Off. After you turn it on, choose Quit & Reopen when macOS asks.")
        mirrorButton.isHidden = mirror
        let symbol = trusted ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        statusIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        statusIcon.contentTintColor = trusted ? .systemGreen : .systemOrange
        statusLabel.stringValue = trusted
            ? L("Accessibility is on. HoldWindow is ready.")
            : L("Waiting for you to turn on HoldWindow. This updates by itself.")
        preview.isOn = trusted
        titleLabel.stringValue = trusted ? L("You're all set") : L("Allow HoldWindow to move your windows")
        steps.isHidden = trusted
        help.isHidden = trusted
        nextStep.isHidden = !trusted
        iconHint.isHidden = !trusted
        settingsButton.isHidden = trusted
        revealButton.isHidden = trusted
        createButton.isHidden = !trusted
        doneButton.isHidden = !trusted
        settingsButton.keyEquivalent = trusted ? "" : "\r"
        createButton.keyEquivalent = trusted ? "\r" : ""
        window.contentView?.layoutSubtreeIfNeeded()
        window.setContentSize(window.contentView?.fittingSize ?? window.frame.size)
    }

    // MARK: - Layout

    private func buildContent() -> NSView {
        let title = titleLabel
        title.font = .boldSystemFont(ofSize: 16)

        let why = wrapping(L("HoldWindow keeps a window snapped inside a holder by moving and resizing it for you. macOS only lets apps do that after you turn them on under Accessibility. This is the one permission HoldWindow needs. It never reads what you type."))

        let mirrorTitle = NSTextField(labelWithString: L("Optional: keep pinned windows in view"))
        mirrorTitle.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        mirrorIcon.symbolConfiguration = .init(pointSize: 14, weight: .regular)
        let mirrorStatus = NSStackView(views: [mirrorIcon, mirrorLabel])
        mirrorStatus.spacing = 6
        mirrorButton.target = self; mirrorButton.action = #selector(openScreenRecording)
        mirrorSection.setViews([
            mirrorTitle,
            wrapping(L("macOS doesn't let one app float another app's window. When something covers a pinned window, HoldWindow shows a live view of it on top instead; click the view to use the window. That needs Screen Recording. The view is only drawn on your screen: nothing is recorded, saved or sent anywhere.")),
            mirrorStatus,
            mirrorButton,
        ], in: .top)
        mirrorSection.orientation = .vertical
        mirrorSection.alignment = .leading
        mirrorSection.spacing = 8

        // A sandboxed (App Store) build is not added to the Accessibility list when it asks;
        // the user has to add it with "+".
        let sandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        let first = sandboxed
            ? L("Click Open System Settings. It opens Privacy & Security › Accessibility. Click + below the list, choose HoldWindow in Applications and click Open.")
            : L("Click Open System Settings. It opens Privacy & Security › Accessibility, with HoldWindow already in the list. If macOS shows its own request first, choose Open System Settings there.")
        for (i, text) in [
            first,
            L("Turn on the switch next to HoldWindow, like the picture above. macOS may ask for your password or Touch ID."),
            L("Come back here. This window turns green on its own; there's nothing to restart."),
        ].enumerated() { steps.addArrangedSubview(step(i + 1, text)) }
        steps.orientation = .vertical
        steps.alignment = .leading
        steps.spacing = 8

        let helpTitle = NSTextField(labelWithString: L("Having trouble?"))
        helpTitle.font = .boldSystemFont(ofSize: NSFont.smallSystemFontSize)
        help.setViews([
            helpTitle,
            small(L("• HoldWindow isn't in the list: click + below the list and choose HoldWindow.app (Show HoldWindow.app opens its folder).")),
            small(L("• The switch is already on but this still says waiting: select HoldWindow, remove it with −, then add it again with + and turn it on. This happens after the app is updated.")),
        ], in: .top)
        help.orientation = .vertical
        help.alignment = .leading
        help.spacing = 4

        nextStep.stringValue = L("Next: create a holder, then drag any app's window onto it. You can always make more from the HoldWindow icon in the menu bar.")
        nextStep.lineBreakMode = .byWordWrapping
        nextStep.maximumNumberOfLines = 0
        nextStep.preferredMaxLayoutWidth = 496
        iconHint.preferredMaxLayoutWidth = 496
        iconHint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        iconHint.textColor = .secondaryLabelColor

        statusIcon.symbolConfiguration = .init(pointSize: 16, weight: .regular)
        let status = NSStackView(views: [statusIcon, statusLabel])
        status.spacing = 6

        settingsButton.target = self; settingsButton.action = #selector(openSettings)
        revealButton.target = self; revealButton.action = #selector(revealApp)
        createButton.target = self; createButton.action = #selector(createFrame)
        doneButton.target = self; doneButton.action = #selector(done)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [revealButton, spacer, doneButton, settingsButton, createButton])

        let stack = NSStackView(views: [title, why, preview, steps, help, nextStep, iconHint, status, mirrorSection, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.setCustomSpacing(18, after: preview)
        stack.setCustomSpacing(22, after: status)
        // Margins come from the container, not stack.edgeInsets: a right-to-left stack
        // applies its insets to the wrong side.
        let root = NSView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: 540),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -22),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
            preview.widthAnchor.constraint(equalTo: stack.widthAnchor),
            mirrorSection.widthAnchor.constraint(equalTo: stack.widthAnchor),
            mirrorLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 470),
        ])
        return root
    }

    private func wrapping(_ text: String, width: CGFloat = 496) -> NSTextField {
        let f = NSTextField(wrappingLabelWithString: text)
        f.preferredMaxLayoutWidth = width
        return f
    }

    private func small(_ text: String) -> NSTextField {
        let f = wrapping(text)
        f.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        f.textColor = .secondaryLabelColor
        return f
    }

    private func step(_ n: Int, _ text: String) -> NSView {
        let num = NSTextField(labelWithString: "\(n).")
        num.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        num.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [num, wrapping(text, width: 470)])
        row.alignment = .firstBaseline
        row.spacing = 6
        return row
    }

    // MARK: - Actions

    @objc private func openSettings() { PermissionGate.openAccessibilitySettings() }

    @objc private func openScreenRecording() { PermissionGate.openScreenRecordingSettings() }

    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    @objc private func createFrame() {
        close()
        PermissionGate.onCreateFrame?()
    }

    @objc private func done() { close() }
}

/// A small picture of the System Settings row the user has to switch on.
private final class SettingsPreview: NSView {
    var isOn = false { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 84) }

    override func draw(_ dirtyRect: NSRect) {
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        // Laid out left to right; in a right-to-left language every rect is mirrored
        // across the box, so the row reads like System Settings does there.
        func m(_ r: NSRect) -> NSRect {
            isRightToLeft ? NSRect(x: box.minX + box.maxX - r.maxX, y: r.minY, width: r.width, height: r.height) : r
        }
        func text(_ s: NSString, x: CGFloat, y: CGFloat, _ attrs: [NSAttributedString.Key: Any]) {
            let size = s.size(withAttributes: attrs)
            s.draw(at: m(NSRect(x: x, y: y, width: size.width, height: size.height)).origin, withAttributes: attrs)
        }
        let bg = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        NSColor.controlBackgroundColor.setFill(); bg.fill()
        NSColor.separatorColor.setStroke(); bg.stroke()

        text(L("System Settings  ›  Privacy & Security  ›  Accessibility") as NSString, x: 14, y: box.maxY - 26, [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
        ])
        NSColor.separatorColor.setFill()
        NSRect(x: 14, y: box.maxY - 34, width: box.width - 28, height: 1).fill()

        // Row: app icon, name, switch.
        let rowMidY = (box.maxY - 34) / 2
        let icon = NSApp.applicationIconImage ?? NSImage()
        icon.draw(in: m(NSRect(x: 14, y: rowMidY - 14, width: 28, height: 28)))
        text("HoldWindow", x: 52, y: rowMidY - 9, [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.labelColor,
        ])
        let sw = NSRect(x: box.maxX - 14 - 44, y: rowMidY - 12, width: 44, height: 24)
        let track = NSBezierPath(roundedRect: m(sw), xRadius: 12, yRadius: 12)
        (isOn ? NSColor.controlAccentColor : NSColor.systemGray.withAlphaComponent(0.4)).setFill()
        track.fill()
        // "On" puts the knob at the trailing end, which is the left end right to left.
        let knob = NSRect(x: isOn ? sw.maxX - 22 : sw.minX + 2, y: sw.minY + 2, width: 20, height: 20)
        NSColor.white.setFill(); NSBezierPath(ovalIn: m(knob)).fill()

        // Arrow pointing at the switch while it still needs turning on.
        if !isOn {
            let label = L("Turn this on") as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold),
                .foregroundColor: NSColor.systemOrange,
            ]
            let size = label.size(withAttributes: attrs)
            text(label, x: sw.minX - 30 - size.width, y: rowMidY - size.height / 2, attrs)
            func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint { isRightToLeft ? NSPoint(x: box.minX + box.maxX - x, y: y) : NSPoint(x: x, y: y) }
            let arrow = NSBezierPath()
            arrow.move(to: pt(sw.minX - 26, rowMidY))
            arrow.line(to: pt(sw.minX - 6, rowMidY))
            arrow.move(to: pt(sw.minX - 12, rowMidY + 5))
            arrow.line(to: pt(sw.minX - 6, rowMidY))
            arrow.line(to: pt(sw.minX - 12, rowMidY - 5))
            arrow.lineWidth = 2
            NSColor.systemOrange.setStroke(); arrow.stroke()
        }
    }
}
