import AppKit
import CoreImage
let a = CommandLine.arguments
let src = CIImage(contentsOf: URL(fileURLWithPath: a[1]))!
let W: CGFloat = 1280, H: CGFloat = 640
let s = 560 / src.extent.height
let fg = src.transformed(by: .init(scaleX: s, y: s))
let fx = (W - fg.extent.width) / 2, fy = (H - fg.extent.height) / 2
let r = CGRect(x: fx, y: fy, width: fg.extent.width, height: fg.extent.height)
let mask = CIFilter(name: "CIRoundedRectangleGenerator", parameters: ["inputExtent": CIVector(cgRect: r.insetBy(dx: 2, dy: 2)), "inputRadius": 18, "inputColor": CIColor.white])!.outputImage!
let shadow = CIFilter(name: "CIRoundedRectangleGenerator", parameters: ["inputExtent": CIVector(cgRect: r.offsetBy(dx: 0, dy: -6)), "inputRadius": 18, "inputColor": CIColor(red: 0, green: 0, blue: 0, alpha: 0.22)])!.outputImage!.applyingGaussianBlur(sigma: 14)
// 背景：把原图拉伸铺满再大幅模糊，边缘自然过渡
let bg = src.transformed(by: .init(scaleX: W / src.extent.width * 1.2, y: H / src.extent.height * 1.2))
  .transformed(by: .init(translationX: -W * 0.1, y: -H * 0.1))
  .clampedToExtent().applyingGaussianBlur(sigma: 40)
  .cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
let placed = fg.transformed(by: .init(translationX: fx, y: fy))
let base = shadow.composited(over: bg)
let out = placed.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: base, kCIInputMaskImageKey: mask]).cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
let ctx = CIContext()
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
try! ctx.writePNGRepresentation(of: out, to: URL(fileURLWithPath: a[2]), format: .RGBA8, colorSpace: cs)
