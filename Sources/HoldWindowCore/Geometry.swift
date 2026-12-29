import CoreGraphics

/// Converts between AppKit global screen coordinates (bottom-left origin) and
/// Accessibility coordinates (top-left origin, anchored to the primary display).
public enum Coordinates {
    public static func toAX(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    public static func toAppKit(_ r: CGRect, primaryHeight: CGFloat) -> CGRect {
        // The flip is its own inverse.
        toAX(r, primaryHeight: primaryHeight)
    }
}

/// Geometry of a frame: a handle bar sitting directly on top of the content rect.
/// All rects are AppKit coordinates.
public enum FrameLayout {
    public static let handleBarHeight: CGFloat = 28

    public static func handleBarRect(forContent c: CGRect) -> CGRect {
        CGRect(x: c.minX, y: c.maxY, width: c.width, height: handleBarHeight)
    }

    public static func contentRect(handleBarOrigin o: CGPoint, contentSize s: CGSize) -> CGRect {
        CGRect(x: o.x, y: o.y - s.height, width: s.width, height: s.height)
    }

    /// Resizes `content` to `newSize` keeping its top-left corner fixed.
    public static func anchoredTop(_ content: CGRect, newSize: CGSize) -> CGRect {
        CGRect(x: content.minX, y: content.maxY - newSize.height,
               width: newSize.width, height: newSize.height)
    }
}
