import AppKit

/// The empty-frame placeholder: translucent, resizable, highlights while a drop hovers.
final class BodyPanel: NSPanel {
    static let minSize = NSSize(width: 160, height: 120)
    private let body = BodyView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .resizable, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        minSize = Self.minSize
        contentView = body
    }

    var isHighlighted: Bool {
        get { body.highlighted }
        set { body.highlighted = newValue }
    }

    func showMessage(_ text: String?) { body.message = text }
}

private final class BodyView: NSView {
    var highlighted = false { didSet { needsDisplay = true } }
    var message: String? { didSet { label.stringValue = message ?? L("Drag a window here") } }
    private let label = NSTextField(labelWithString: L("Drag a window here"))

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        (highlighted ? NSColor.controlAccentColor.withAlphaComponent(0.25)
                     : NSColor.windowBackgroundColor.withAlphaComponent(0.55)).setFill()
        path.fill()
        if highlighted {
            NSColor.controlAccentColor.setStroke()
            path.lineWidth = 3
        } else {
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1.5
            path.setLineDash([6, 4], count: 2, phase: 0)
        }
        path.stroke()
    }
}
