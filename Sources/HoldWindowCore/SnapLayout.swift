import CoreGraphics

/// Preset places to put a frame on its screen: halves, quarters, thirds and fill.
/// `contentRect(in:)` takes the screen's visible frame (AppKit coordinates) and returns
/// the frame's content rect, leaving room for the handle bar above it.
public enum SnapLayout: CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centerThird, rightThird, leftTwoThirds, rightTwoThirds
    case fill

    public var title: String {
        switch self {
        case .leftHalf: "Left Half"
        case .rightHalf: "Right Half"
        case .topHalf: "Top Half"
        case .bottomHalf: "Bottom Half"
        case .topLeft: "Top Left Quarter"
        case .topRight: "Top Right Quarter"
        case .bottomLeft: "Bottom Left Quarter"
        case .bottomRight: "Bottom Right Quarter"
        case .leftThird: "Left Third"
        case .centerThird: "Center Third"
        case .rightThird: "Right Third"
        case .leftTwoThirds: "Left Two Thirds"
        case .rightTwoThirds: "Right Two Thirds"
        case .fill: "Fill Screen"
        }
    }

    /// The region as fractions of the screen: x from–to, y from–to (y measured from the bottom).
    private var fractions: (x0: CGFloat, x1: CGFloat, y0: CGFloat, y1: CGFloat) {
        switch self {
        case .leftHalf: (0, 1/2, 0, 1)
        case .rightHalf: (1/2, 1, 0, 1)
        case .topHalf: (0, 1, 1/2, 1)
        case .bottomHalf: (0, 1, 0, 1/2)
        case .topLeft: (0, 1/2, 1/2, 1)
        case .topRight: (1/2, 1, 1/2, 1)
        case .bottomLeft: (0, 1/2, 0, 1/2)
        case .bottomRight: (1/2, 1, 0, 1/2)
        case .leftThird: (0, 1/3, 0, 1)
        case .centerThird: (1/3, 2/3, 0, 1)
        case .rightThird: (2/3, 1, 0, 1)
        case .leftTwoThirds: (0, 2/3, 0, 1)
        case .rightTwoThirds: (1/3, 1, 0, 1)
        case .fill: (0, 1, 0, 1)
        }
    }

    public func contentRect(in visible: CGRect) -> CGRect {
        let f = fractions
        // Round each edge (not each size) so neighbouring layouts meet without gaps.
        let x0 = (visible.minX + visible.width * f.x0).rounded()
        let x1 = (visible.minX + visible.width * f.x1).rounded()
        let y0 = (visible.minY + visible.height * f.y0).rounded()
        let y1 = (visible.minY + visible.height * f.y1).rounded()
        return CGRect(x: x0, y: y0, width: x1 - x0,
                      height: max(0, y1 - y0 - FrameLayout.handleBarHeight))
    }
}
