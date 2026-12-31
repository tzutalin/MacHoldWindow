import AppKit
import CoreMedia
import ScreenCaptureKit

/// A live picture of a hosted window, floating above other apps while they cover it.
/// macOS won't let us raise another app's window over the active app, so a pinned
/// frame shows this mirror instead. Frames are only drawn on screen, never stored.
/// Needs the Screen Recording permission; without it `show` does nothing.
@MainActor
final class WindowMirror {
    /// The user clicked the mirror (they want the real window).
    var onClick: (() -> Void)?
    /// Called when the first frame appears, so the owner can keep its bar above the mirror.
    var onFirstFrame: (() -> Void)?

    private let panel = MirrorPanel()
    private var stream: SCStream?
    private var output: MirrorOutput?
    private var generation = 0

    init() { panel.onClick = { [weak self] in self?.onClick?() } }

    var isShowing: Bool { panel.isVisible }

    /// Starts mirroring `w` over `frame` (AppKit coordinates).
    func show(_ w: AXWindow, over frame: CGRect, level: NSWindow.Level) {
        hide()
        guard CGPreflightScreenCaptureAccess(), let id = WindowCatalog.windowID(of: w) else {
            log.info("mirror unavailable (screen recording off or window not found)")
            return
        }
        generation += 1
        let gen = generation
        panel.level = level
        panel.setFrame(frame, display: false)
        let scale = NSScreen.screens.first { $0.frame.intersects(frame) }?.backingScaleFactor ?? 2
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                guard gen == generation, let scw = content.windows.first(where: { $0.windowID == id }) else { return }
                let config = SCStreamConfiguration()
                config.width = Int(scw.frame.width * scale)
                config.height = Int(scw.frame.height * scale)
                config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
                config.showsCursor = false
                // Keep alpha so the window's rounded corners stay transparent.
                config.pixelFormat = kCVPixelFormatType_32BGRA
                config.backgroundColor = .clear
                config.queueDepth = 3
                let out = MirrorOutput { [weak self] surface in
                    guard let self, gen == generation else { return }
                    if panel.show(surface) { onFirstFrame?() }
                }
                let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: scw),
                                 configuration: config, delegate: nil)
                try s.addStreamOutput(out, type: .screen, sampleHandlerQueue: out.queue)
                try await s.startCapture()
                guard gen == generation else { try? await s.stopCapture(); return }
                stream = s
                output = out
            } catch {
                log.error("mirror failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    func setFrame(_ frame: CGRect) { if isShowing { panel.setFrame(frame, display: true) } }

    /// Keeps the mirror just under the bar.
    func orderFront() { if isShowing { panel.orderFrontRegardless() } }

    func hide() {
        generation += 1
        panel.orderOut(nil)
        panel.clear()
        if let s = stream { Task { try? await s.stopCapture() } }
        stream = nil
        output = nil
    }
}

/// Receives frames on its own queue and hands each IOSurface to the main thread.
private final class MirrorOutput: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "com.tzutalin.HoldWindow.mirror")
    private let deliver: @MainActor (IOSurface) -> Void

    init(deliver: @escaping @MainActor (IOSurface) -> Void) { self.deliver = deliver }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, buffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: raw) == .complete,
              let pixels = buffer.imageBuffer,
              let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue() else { return }
        nonisolated(unsafe) let s = surface
        DispatchQueue.main.async { [deliver] in MainActor.assumeIsolated { deliver(s) } }
    }
}

/// Borderless, nonactivating panel that draws the mirrored surface; a click asks for the real window.
@MainActor
private final class MirrorPanel: NSPanel {
    var onClick: (() -> Void)?
    private let view = MirrorView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.fullScreenAuxiliary]
        view.onClick = { [weak self] in self?.onClick?() }
        contentView = view
        HoverTip.attach(to: view) { L("Live view of the pinned window · Click to use it") }
    }

    /// Draws `surface`; returns true when this made the panel appear.
    func show(_ surface: IOSurface) -> Bool {
        view.layer?.contents = surface
        guard !isVisible else { return false }
        orderFrontRegardless()
        return true
    }

    func clear() { view.layer?.contents = nil }
}

private final class MirrorView: NSView {
    var onClick: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.isOpaque = false
        // macOS 26 windows round their corners at about 16pt; clip there so no
        // corner pixels outside the window's own shape show through.
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { HoverTip.dismiss() }
    override func mouseUp(with event: NSEvent) { onClick?() }
}
