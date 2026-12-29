// Renders the HoldWindow app icon: `swift scripts/make-icon.swift <out.png>` (1024×1024).
// Motif: a dashed frame with its handle bar (pin + grip) holding a window.
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r/255, green: g/255, blue: b/255, alpha: a) }
func rr(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

// Tile (Apple grid: 824pt body inside 1024 canvas), with a soft drop shadow.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0, 0, 0, 0.35))
ctx.addPath(rr(tile, 186)); ctx.setFillColor(c(30, 40, 90)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(rr(tile, 186)); ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [c(64, 92, 230), c(28, 32, 96)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 200, y: 924), end: CGPoint(x: 824, y: 100), options: [])
// Subtle top sheen.
let sheen = CGGradient(colorsSpace: cs, colors: [c(255, 255, 255, 0.18), c(255, 255, 255, 0)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
ctx.restoreGState()

// Frame geometry.
let body = CGRect(x: 228, y: 230, width: 568, height: 420)
let bar = CGRect(x: body.minX, y: body.maxY + 14, width: body.width, height: 86)

// Handle bar: frosted pill.
ctx.addPath(rr(bar, 26)); ctx.setFillColor(c(255, 255, 255, 0.92)); ctx.fillPath()
// Pin (filled, accent) at the left of the bar.
let pinC = CGPoint(x: bar.minX + 58, y: bar.midY - 2)
ctx.setFillColor(c(255, 149, 0))
ctx.fillEllipse(in: CGRect(x: pinC.x - 20, y: pinC.y - 6, width: 40, height: 40))
ctx.setStrokeColor(c(255, 149, 0)); ctx.setLineWidth(9); ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: pinC.x, y: pinC.y - 4)); ctx.addLine(to: CGPoint(x: pinC.x, y: pinC.y - 34)); ctx.strokePath()
// Button dots, then grip lines at the right.
ctx.setFillColor(c(60, 72, 140, 0.55))
for i in 0..<3 { ctx.fillEllipse(in: CGRect(x: bar.minX + 120 + CGFloat(i) * 56, y: bar.midY - 13, width: 26, height: 26)) }
ctx.setStrokeColor(c(60, 72, 140, 0.55)); ctx.setLineWidth(8)
for i in 0..<3 {
    let x = bar.maxX - 48 - CGFloat(i) * 18
    ctx.move(to: CGPoint(x: x, y: bar.midY - 20)); ctx.addLine(to: CGPoint(x: x, y: bar.midY + 20))
}
ctx.strokePath()

// Dashed frame outline.
ctx.setStrokeColor(c(255, 255, 255, 0.9)); ctx.setLineWidth(12)
ctx.setLineDash(phase: 0, lengths: [38, 22])
ctx.addPath(rr(body, 22)); ctx.strokePath()
ctx.setLineDash(phase: 0, lengths: [])

// Hosted window, snapped inside the frame.
let win = body.insetBy(dx: 34, dy: 34)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 20, color: c(0, 0, 0, 0.35))
ctx.addPath(rr(win, 20)); ctx.setFillColor(c(250, 251, 255)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(rr(win, 20)); ctx.clip()
let titleBar = CGRect(x: win.minX, y: win.maxY - 62, width: win.width, height: 62)
ctx.setFillColor(c(226, 230, 242)); ctx.fill(titleBar)
for (i, col) in [c(255, 95, 87), c(254, 188, 46), c(40, 200, 64)].enumerated() {
    ctx.setFillColor(col)
    ctx.fillEllipse(in: CGRect(x: win.minX + 28 + CGFloat(i) * 40, y: titleBar.midY - 13, width: 26, height: 26))
}
// Content lines.
ctx.setFillColor(c(190, 198, 222))
for (i, w) in [0.78, 0.62, 0.7, 0.45].enumerated() {
    ctx.addPath(rr(CGRect(x: win.minX + 34, y: titleBar.minY - 52 - CGFloat(i) * 52, width: (win.width - 68) * w, height: 22), 11))
}
ctx.fillPath()
ctx.restoreGState()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
