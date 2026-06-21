import Cocoa

// Renders the DMG background: dark LoliLand-purple gradient, title, and an arrow
// pointing from the app icon (left) toward the Applications shortcut (right).
let W = 640, H = 400
let rep0 = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                           isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep0)
let ctx = NSGraphicsContext.current!.cgContext

// Background gradient (deep violet → near-black)
let cs = CGColorSpaceCreateDeviceRGB()
let grad = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.10, green: 0.04, blue: 0.18, alpha: 1),
    CGColor(red: 0.04, green: 0.02, blue: 0.08, alpha: 1)
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])

// Soft purple glow behind the app icon spot
let glow = CGGradient(colorsSpace: cs, colors: [
    CGColor(red: 0.55, green: 0.20, blue: 0.85, alpha: 0.45),
    CGColor(red: 0.55, green: 0.20, blue: 0.85, alpha: 0.0)
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 170, y: 200), startRadius: 0,
                       endCenter: CGPoint(x: 170, y: 200), endRadius: 150, options: [])

// Title
let title = "LoliLand" as NSString
let tStyle = NSMutableParagraphStyle(); tStyle.alignment = .center
let tAttr: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 34, weight: .heavy),
    .foregroundColor: NSColor.white,
    .paragraphStyle: tStyle
]
title.draw(in: NSRect(x: 0, y: H - 70, width: W, height: 44), withAttributes: tAttr)

let sub = "Перетащите в Программы, чтобы установить" as NSString
let sStyle = NSMutableParagraphStyle(); sStyle.alignment = .center
let sAttr: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 14, weight: .medium),
    .foregroundColor: NSColor(white: 1, alpha: 0.70),
    .paragraphStyle: sStyle
]
sub.draw(in: NSRect(x: 0, y: H - 96, width: W, height: 20), withAttributes: sAttr)

// Arrow from ~ (250,180) to ~ (390,180)
let arrow = NSBezierPath()
arrow.lineWidth = 6
arrow.lineCapStyle = .round
arrow.move(to: NSPoint(x: 250, y: 188))
arrow.line(to: NSPoint(x: 388, y: 188))
NSColor(white: 1, alpha: 0.85).setStroke()
arrow.stroke()
let head = NSBezierPath()
head.lineWidth = 6
head.lineCapStyle = .round
head.lineJoinStyle = .round
head.move(to: NSPoint(x: 368, y: 206))
head.line(to: NSPoint(x: 392, y: 188))
head.line(to: NSPoint(x: 368, y: 170))
NSColor(white: 1, alpha: 0.85).setStroke()
head.stroke()

NSGraphicsContext.restoreGraphicsState()

let png = rep0.representation(using: .png, properties: [:])!
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "dmg-bg.png"
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
