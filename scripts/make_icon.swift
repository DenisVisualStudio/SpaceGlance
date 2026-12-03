// 生成 App 图标：swift scripts/make_icon.swift  →  Resources/Assets.xcassets/AppIcon.appiconset
import AppKit

let out = "Resources/Assets.xcassets/AppIcon.appiconset"
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext

// macOS 图标网格：824×824 圆角方块，留 100 边距
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor.black.setFill(); squircle.fill()
ctx.restoreGState()
ctx.saveGState()
squircle.addClip()
NSGradient(colors: [NSColor(calibratedRed: 0.15, green: 0.17, blue: 0.20, alpha: 1),
                    NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.06, alpha: 1)])!.draw(in: body, angle: -90)

// 圆环：底环 + 约 68% 的进度（中性银白，不用主题色）
let center = CGPoint(x: 512, y: 512), radius: CGFloat = 250, line: CGFloat = 78
let track = NSBezierPath()
track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
track.lineWidth = line
NSColor.white.withAlphaComponent(0.14).setStroke(); track.stroke()

let arc = NSBezierPath()
arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - 360 * 0.68, clockwise: true)
arc.lineWidth = line
arc.lineCapStyle = .round
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 40, color: NSColor.white.withAlphaComponent(0.35).cgColor)
NSColor(calibratedRed: 0.94, green: 0.96, blue: 0.98, alpha: 1).setStroke(); arc.stroke()
ctx.restoreGState()

// 中间一块硬盘
let drive = CGRect(x: 412, y: 462, width: 200, height: 100)
NSColor(calibratedWhite: 0.80, alpha: 1).setFill()
NSBezierPath(roundedRect: drive, xRadius: 26, yRadius: 26).fill()
NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
NSBezierPath(ovalIn: CGRect(x: 556, y: 498, width: 28, height: 28)).fill()
NSBezierPath(roundedRect: CGRect(x: 440, y: 505, width: 84, height: 14), xRadius: 7, yRadius: 7).fill()

// 顶部高光
NSGradient(colors: [NSColor.white.withAlphaComponent(0.10), NSColor.white.withAlphaComponent(0)])!
    .draw(in: CGRect(x: 100, y: 600, width: 824, height: 324), angle: -90)
ctx.restoreGState()
img.unlockFocus()

let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
let master = "\(out)/icon_1024.png"
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: master))

var images: [[String: String]] = []
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = pt * scale
    let name = "icon_\(pt)x\(pt)@\(scale)x.png"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
    p.arguments = ["-z", "\(px)", "\(px)", master, "--out", "\(out)/\(name)"]
    p.standardOutput = FileHandle.nullDevice
    try! p.run(); p.waitUntilExit()
    images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
}
try! FileManager.default.removeItem(atPath: master)
let json = try! JSONSerialization.data(withJSONObject: ["images": images, "info": ["author": "xcode", "version": 1]], options: [.prettyPrinted, .sortedKeys])
try! json.write(to: URL(fileURLWithPath: "\(out)/Contents.json"))
print("ok")
