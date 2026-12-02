// Draws the 1024×1024 app icon. Usage: swift make_icon.swift out.png [bleed]
// "bleed" fills the whole square (for apple-touch-icon / maskable icons, where the OS rounds corners).
import AppKit

let S: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
func rgb(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}

let bleed = CommandLine.arguments.count > 2 && CommandLine.arguments[2] == "bleed"
if bleed { ctx.scaleBy(x: S / 824, y: S / 824); ctx.translateBy(x: -100, y: -100) }
// macOS icon grid: 824pt rounded square centred in 1024 canvas.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = bleed ? NSBezierPath(rect: tile) : NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgb(0x000000, 0.45).cgColor)
rgb(0x15161c).setFill(); shape.fill()
ctx.restoreGState()
shape.addClip()
NSGradient(starting: rgb(0x262833), ending: rgb(0x0d0e12))!.draw(in: tile, angle: -90)

// Waveform bars: the first few "unlocked" in coral, like the clip bar in the game.
let heights: [CGFloat] = [60, 110, 180, 130, 210, 160, 100, 190, 140, 80, 120, 60]
let barW: CGFloat = 38, gap: CGFloat = 20
let total = CGFloat(heights.count) * barW + CGFloat(heights.count - 1) * gap
var x = (S - total) / 2
let baseY: CGFloat = 285
for (i, h) in heights.enumerated() {
  let r = NSRect(x: x, y: baseY - h / 2, width: barW, height: h)
  (i < 4 ? rgb(0xff6b5a) : rgb(0x5a5e6b)).setFill()
  NSBezierPath(roundedRect: r, xRadius: barW / 2, yRadius: barW / 2).fill()
  x += barW + gap
}

// Big coral play button.
let c = CGPoint(x: S / 2, y: 625), R: CGFloat = 150
rgb(0xff6b5a, 0.18).setFill()
NSBezierPath(ovalIn: NSRect(x: c.x - R - 34, y: c.y - R - 34, width: 2 * (R + 34), height: 2 * (R + 34))).fill()
NSGradient(starting: rgb(0xff8a7a), ending: rgb(0xf0503f))!.draw(in: NSBezierPath(ovalIn: NSRect(x: c.x - R, y: c.y - R, width: 2 * R, height: 2 * R)), angle: -90)
let tri = NSBezierPath()
let tw: CGFloat = 112
tri.move(to: CGPoint(x: c.x - tw * 0.38, y: c.y + tw * 0.62))
tri.line(to: CGPoint(x: c.x - tw * 0.38, y: c.y - tw * 0.62))
tri.line(to: CGPoint(x: c.x + tw * 0.68, y: c.y))
tri.close()
rgb(0x1a0d0b).setFill(); tri.fill()

NSGraphicsContext.current?.flushGraphics()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
