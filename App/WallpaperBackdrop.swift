import AppKit
import CoreImage
import ImageIO

/// 仿真透明：macOS 全彩桌面小组件不让透出壁纸，所以由宿主 App 取当前壁纸，
/// 按小组件在桌面上的位置（辅助功能读）裁出那一块、模糊，存进 App Group，小组件按自己的尺寸取图当底。
enum WallpaperBackdrop {
    /// 主屏信息，要在主线程取
    struct Screen {
        var frame: CGRect
        var wallpaper: URL?

        @MainActor static func current() -> Screen? {
            guard let s = NSScreen.screens.first else { return nil }
            return Screen(frame: s.frame, wallpaper: NSWorkspace.shared.desktopImageURL(for: s))
        }
    }

    private static var lastSignature = ""
    /// 读小组件位置要用辅助功能逐层问通知中心，最多 30 秒一次（壁纸 / 深浅色变了立刻重读）
    private static var lastRectsAt = Date.distantPast
    private static var lastRects: [CGRect] = []
    private static var lastBase = ""

    /// 每次采样时在后台线程调用：壁纸、深浅色、小组件位置有变化才重新生成。返回是否生成了新图
    static func refreshIfNeeded(_ screen: Screen) -> Bool {
        guard let wallpaper = screen.wallpaper, let dir = SharedStore.directory else { return false }
        let dark = isDark()
        let base = [wallpaper.path, modDate(wallpaper), dark ? "d" : "l", "\(screen.frame)"].joined(separator: "|")
        if base != lastBase || Date().timeIntervalSince(lastRectsAt) > 30 {
            lastRects = widgetRects(screen: screen)
            lastRectsAt = Date()
            lastBase = base
        }
        let rects = lastRects
        let signature = ([wallpaper.path, modDate(wallpaper), dark ? "d" : "l", "\(screen.frame)"]
                         + rects.map { "\($0)" }).joined(separator: "|")
        guard signature != lastSignature else { return false }
        lastSignature = signature

        guard !rects.isEmpty, let image = loadWallpaper(wallpaper, dark: dark) else { return false }
        let filled = fill(image, into: screen.frame.size)
        var done = Set<String>()
        for rect in rects {
            let key = SharedStore.backdropKey(rect.size)
            // 同样大小的放了好几个时，只能按第一个对齐（小组件扩展不知道自己是哪一个）
            guard !done.contains(key),
                  let crop = blurredCrop(filled, rect: rect, screenHeight: screen.frame.height) else { continue }
            done.insert(key)
            write(crop, to: dir.appendingPathComponent("backdrop-\(key).png"))
        }
        return true
    }

    // MARK: - 小组件在屏幕上的位置（辅助功能）

    /// 桌面小组件由 Notification Centre 画，辅助功能里每个小组件是一个 AXGroup，标题是 App 名。
    /// 需要用户给 SpaceGlance 开「辅助功能」权限。返回左上原点的屏幕坐标（点），按从上到下、从左到右排。
    static func widgetRects(screen: Screen) -> [CGRect] {
        guard AXIsProcessTrusted(),
              let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        else { return [] }
        let names = appNames()
        var result: [CGRect] = []
        let app = AXUIElementCreateApplication(nc.processIdentifier)
        for window in children(app) where role(window) == kAXWindowRole {
            for container in children(window) {
                for group in children(container) {
                    guard names.contains(title(group)), let rect = frame(group),
                          screen.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) else { continue }
                    result.append(rect)
                }
            }
        }
        return result.sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
    }

    /// 辅助功能里显示的是按系统语言本地化后的 App 名
    private static func appNames() -> Set<String> {
        var names: Set<String> = ["SpaceGlance", "存储一览", "儲存空間一覽"]
        for dict in [Bundle.main.localizedInfoDictionary, Bundle.main.infoDictionary] {
            if let n = dict?["CFBundleDisplayName"] as? String { names.insert(n) }
        }
        return names
    }

    private static func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success ? value : nil
    }
    private static func children(_ e: AXUIElement) -> [AXUIElement] { attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    private static func role(_ e: AXUIElement) -> String { attr(e, kAXRoleAttribute) as? String ?? "" }
    private static func title(_ e: AXUIElement) -> String {
        (attr(e, kAXTitleAttribute) as? String) ?? (attr(e, kAXDescriptionAttribute) as? String) ?? ""
    }
    private static func frame(_ e: AXUIElement) -> CGRect? {
        guard let p = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute) else { return nil }
        var pos = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pos)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return size.width > 40 ? CGRect(origin: pos, size: size) : nil
    }

    // MARK: - 壁纸

    private static func isDark() -> Bool {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark"
    }

    /// 动态壁纸（heic）里有浅色 / 深色两张，按 XMP 的 apple_desktop:apr 选
    private static func loadWallpaper(_ url: URL, dark: Bool) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var index = 0
        if CGImageSourceGetCount(src) > 1, let meta = CGImageSourceCopyMetadataAtIndex(src, 0, nil),
           let tag = CGImageMetadataCopyTagWithPath(meta, nil, "apple_desktop:apr" as CFString),
           let b64 = CGImageMetadataTagCopyValue(tag) as? String, let data = Data(base64Encoded: b64),
           let apr = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            index = (dark ? apr["d"] : apr["l"]) as? Int ?? 0
        }
        // 壁纸很大（6016²），按 3000 像素缩略图读，够用且快
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 3000,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(src, index, opts as CFDictionary)
    }

    /// 按「填满屏幕」缩放、居中裁切，得到和屏幕一样比例的图（像素 = 点 × 2）
    private static func fill(_ image: CGImage, into size: CGSize) -> CIImage {
        let ci = CIImage(cgImage: image)
        let target = CGSize(width: size.width * 2, height: size.height * 2)
        let scale = max(target.width / ci.extent.width, target.height / ci.extent.height)
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (scaled.extent.width - target.width) / 2, dy = (scaled.extent.height - target.height) / 2
        return scaled.transformed(by: CGAffineTransform(translationX: -dx, y: -dy))
            .cropped(to: CGRect(origin: .zero, size: target))
    }

    /// 裁出小组件那块、模糊、稍提饱和度
    private static func blurredCrop(_ screenImage: CIImage, rect: CGRect, screenHeight: CGFloat) -> CGImage? {
        // CIImage 原点在左下，rect 是左上原点的点坐标；全屏图按 2 倍像素
        let r = CGRect(x: rect.minX * 2, y: (screenHeight - rect.maxY) * 2, width: rect.width * 2, height: rect.height * 2)
        let blurred = screenImage.clampedToExtent()
            .applyingGaussianBlur(sigma: 40)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.25])
            .cropped(to: r)
            .transformed(by: CGAffineTransform(translationX: -r.minX, y: -r.minY))
        return CIContext().createCGImage(blurred, from: CGRect(origin: .zero, size: r.size))
    }

    private static func write(_ image: CGImage, to url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }

    private static func modDate(_ url: URL) -> String {
        let d = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        return d.map { "\($0.timeIntervalSince1970)" } ?? "-"
    }
}
