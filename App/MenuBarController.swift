import AppKit
import Combine
import SwiftUI

/// 菜单栏模块：跟着设置里的样式画小圆环 / 小条 / 数字，点开是详细面板。
/// 关掉时直接移除 NSStatusItem——不能用 isVisible = false（macOS 26 会把它存下来，之后再也显示不出来）。
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let sampler: Sampler
    private let openSettings: () -> Void
    private var item: NSStatusItem?
    private var popover: NSPopover?
    /// 弹窗的锚点：打开时放在图标位置的透明小窗。直接挂在状态栏按钮上的话，面板里改菜单栏样式会让图标变宽变窄，弹窗跟着跳
    private var anchor: NSPanel?
    private var outsideMonitor: Any?
    private var bag: Set<AnyCancellable> = []
    private var appearanceWatch: NSKeyValueObservation?
    /// 上次画图用的内容，相同就不再 setImage——setImage 会让按钮重新布局并再次触发 effectiveAppearance 的 KVO，形成死循环（CPU 100%，还会拖慢全系统的焦点切换）
    private var lastKey = ""

    init(sampler: Sampler, openSettings: @escaping () -> Void) {
        self.sampler = sampler
        self.openSettings = openSettings
        super.init()
        sampler.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
        refresh()
    }

    private func refresh() {
        guard sampler.settings.menuBar else {
            if let item {
                closePopover()
                NSStatusBar.system.removeStatusItem(item)
                self.item = nil
                appearanceWatch = nil
                lastKey = ""
            }
            return
        }
        if item == nil {
            let new = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            new.button?.target = self
            new.button?.action = #selector(clicked(_:))
            new.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
            new.button?.setAccessibilityLabel(String(localized: "存储一览"))
            item = new
            appearanceWatch = new.button?.observe(\.effectiveAppearance) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        guard let button = item?.button else { return }
        let appearance = button.effectiveAppearance
        let list = sampler.display
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let look = MenuBarImage.Look(compact: sampler.settings.compactLength, detail: sampler.settings.detailLength,
                                     track: sampler.settings.menuBarTrack)
        let key = ([sampler.settings.menuBarStyle.rawValue, dark ? "d" : "l", "\(Int(look.compact))-\(Int(look.detail))", "\(Int(look.track * 100))"]
                   + list.map { "\($0.id)|\($0.name)|\($0.color ?? "")|\($0.online)|\(Fmt.compact($0.available))|\(Int($0.usedFraction * 100))" })
            .joined(separator: ";")
        guard key != lastKey else { return }
        lastKey = key
        button.image = MenuBarImage.make(volumes: list, style: sampler.settings.menuBarStyle, look: look, appearance: appearance)
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closePopover()
            let menu = NSMenu()
            let settings = menu.addItem(withTitle: String(localized: "设置…"), action: #selector(settingsFromMenu), keyEquivalent: ",")
            settings.target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: String(localized: "退出"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            item?.menu = menu
            sender.performClick(nil)
            item?.menu = nil
            return
        }
        if popover?.isShown == true { closePopover() } else { showPopover(from: sender) }
    }

    @objc private func settingsFromMenu() { openSettings() }

    private func showPopover(from button: NSStatusBarButton) {
        let p = NSPopover()
        p.behavior = .transient
        p.delegate = self
        let host = NSHostingController(rootView:
            MenuBarPanel(openSettings: { [weak self] in
                self?.closePopover()
                self?.openSettings()
            })
            .environmentObject(sampler))
        // 弹出前先按内容算好真实大小：否则系统先按一个偏高的默认高度定位，
        // 内容缩回后窗口从顶上往下缩，面板离菜单栏空出一大截（2026-12-03 用户发现）
        host.sizingOptions = [.preferredContentSize]
        host.view.layoutSubtreeIfNeeded()
        p.contentSize = host.view.fittingSize
        p.contentViewController = host
        if let window = button.window {
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            let a = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            a.isOpaque = false
            a.backgroundColor = .clear
            a.hasShadow = false
            a.ignoresMouseEvents = true
            a.level = .statusBar
            a.isReleasedWhenClosed = false
            a.orderFrontRegardless()
            anchor = a
            p.show(relativeTo: a.contentView!.bounds, of: a.contentView!, preferredEdge: .minY)
        } else {
            p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        popover = p
        // 菜单栏 App 常常没真正激活，系统的 transient 不一定会关，自己监听面板外的点击
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.closePopover() }
        }
    }

    private func closePopover() {
        popover?.performClose(nil)
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
        outsideMonitor = nil
        popover = nil
        anchor?.orderOut(nil)
        anchor = nil
    }
}

/// 点菜单栏图标弹出的面板
struct MenuBarPanel: View {
    @EnvironmentObject var sampler: Sampler
    let openSettings: () -> Void

    var body: some View {
        let list = sampler.display
        // 面板专用的紧凑列表：行高按内容，不再借用大号小组件撑满固定高度（2026-12-03 用户嫌太长、排版怪）
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tint)
                Text("存储空间").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 6)
            }
            VStack(alignment: .leading, spacing: 11) {
                ForEach(list) { v in PanelRow(v: v) }
            }
            // 设置直接摆在存储列表下面，不用再点一步（2026-12-03 用户要求）
            Divider().padding(.vertical, 2)
            PanelSettings()
        }
        .padding(14)
        .frame(width: 310)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 面板里的设置：小组件 / 磁盘 / 菜单栏 / 登录时打开，一列紧凑排开
private struct PanelSettings: View {
    @EnvironmentObject var sampler: Sampler
    @State private var loginItem = LoginItem.isOn
    @State private var renaming: VolumeRecord?
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            header(String(localized: "小组件"))
            Picker(String(localized: "样式"), selection: $sampler.settings.style) {
                Text("圆环").tag(DisplayStyle.ring)
                Text("条状").tag(DisplayStyle.bar)
                Text("数字").tag(DisplayStyle.number)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)
            // 13 个色块整行排开（带标签放不下，会把面板撑宽）
            Swatches(selection: $sampler.settings.theme, size: 14, spacing: 7)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 2)
            row(String(localized: "背景")) {
                slider($sampler.settings.backgroundOpacity, 0...1, "circle.dotted", "circle.fill")
            }
            if !sampler.axTrusted {
                row(String(localized: "透出桌面壁纸")) {
                    Button(String(localized: "开启…")) { sampler.requestAccessibility() }
                }
            }

            header(String(localized: "磁盘")).padding(.top, 6)
            // 只列已连接或已勾选的盘；没连接又没勾选的旧盘去设置窗口里管
            ForEach(sampler.known.filter { $0.online || sampler.isSelected($0.id) }) { v in
                HStack(spacing: 8) {
                    Image(systemName: v.symbol)
                        .font(.system(size: 11))
                        .foregroundStyle(v.online ? .secondary : .tertiary)
                        .frame(width: 16)
                    Text(v.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 6)
                    ColorDot(color: Palette.color(v.color) ?? .accentColor,
                             selection: Binding(get: { sampler.settings.colors[v.id] },
                                                set: { sampler.setColor(v.id, $0) }))
                    Toggle(v.name, isOn: Binding(get: { sampler.isSelected(v.id) },
                                                 set: { sampler.setSelected(v.id, $0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                .contentShape(Rectangle())
                .contextMenu {
                    Button(String(localized: "重命名…")) {
                        newName = v.name
                        renaming = v
                    }
                    if !v.online {
                        Button(String(localized: "移除"), role: .destructive) { sampler.forget(v.id) }
                    }
                }
            }

            header(String(localized: "菜单栏")).padding(.top, 6)
            Picker(String(localized: "菜单栏样式"), selection: $sampler.settings.menuBarStyle) {
                Text("圆环").tag(MenuBarStyle.ring)
                Text("紧凑").tag(MenuBarStyle.compact)
                Text("详细").tag(MenuBarStyle.detail)
                Text("数字").tag(MenuBarStyle.number)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)
            if sampler.settings.menuBarStyle == .compact {
                row(String(localized: "条长度")) {
                    slider($sampler.settings.compactLength, 12...90, "minus", "plus")
                }
            } else if sampler.settings.menuBarStyle == .detail {
                row(String(localized: "条长度")) {
                    slider($sampler.settings.detailLength, 50...180, "minus", "plus")
                }
            }
            if sampler.settings.menuBarStyle != .number {
                row(String(localized: "未用部分")) {
                    slider($sampler.settings.menuBarTrack, 0.08...0.8, "circle.dotted", "circle.fill")
                }
            }
            row(String(localized: "登录时打开")) {
                Toggle(String(localized: "登录时打开"), isOn: Binding(get: { loginItem }, set: {
                    LoginItem.set($0)
                    loginItem = LoginItem.isOn
                }))
                .labelsHidden()
                .toggleStyle(.switch)
            }
            .padding(.top, 4)
        }
        .controlSize(.small)
        .alert(String(localized: "重命名"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(String(localized: "名称"), text: $newName)
            Button(String(localized: "好")) {
                if let v = renaming { sampler.rename(v.id, to: newName) }
                renaming = nil
            }
            Button(String(localized: "取消"), role: .cancel) { renaming = nil }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
    }

    /// 左边标签、右边控件，控件右边缘对齐
    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 8)
            control()
        }
    }

    private func slider(_ value: Binding<Double>, _ range: ClosedRange<Double>, _ low: String, _ high: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: low).font(.system(size: 9)).foregroundStyle(.secondary)
            Slider(value: value, in: range) { sampler.dragging = $0 }
                .frame(width: 150)
            Image(systemName: high).font(.system(size: 9)).foregroundStyle(.secondary)
        }
    }
}

/// 面板里的一行：盘名 …… **56%** · 可用 **219 GB**，下面细进度条和一行小字「已用 … · 共 …」
private struct PanelRow: View {
    let v: VolumeRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(v.name)
                    .font(.system(size: 13))
                    .foregroundStyle(v.online ? .primary : .secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                if v.online {
                    // 百分比、可用空间各占固定宽度的列，几行上下对齐
                    Text(v.percentText)
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                    available.lineLimit(1)
                        .frame(width: 104, alignment: .trailing)
                } else {
                    Text("未连接").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            ThinBar(v: v, height: 4)
            if v.online {
                Text("已用 \(Fmt.bytes(v.used)) · 共 \(Fmt.bytes(v.total))")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var available: Text {
        Text("可用").font(.system(size: 11)).foregroundStyle(.secondary)
            + Text(verbatim: " ").font(.system(size: 11))
            + Text(Fmt.bytes(v.available)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary.opacity(0.85))
    }
}

/// macOS 26 起用玻璃按钮，低版本用系统默认
struct GlassButtons: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content
        }
    }
}

/// 菜单栏图标：彩色（每个盘用自己的颜色，快满时红 / 橙），灰色底环和文字跟随菜单栏亮暗
enum MenuBarImage {
    /// 用户可调：条长度、未用部分浓度
    struct Look {
        var compact: Double = 28
        var detail: Double = 112
        var track: Double = 0.32
    }
    nonisolated(unsafe) private static var look = Look()

    static func make(volumes: [VolumeRecord], style: MenuBarStyle, look: Look = Look(), appearance: NSAppearance?) -> NSImage {
        Self.look = look
        let list = Array(volumes.prefix(4))
        guard !list.isEmpty else {
            let image = NSImage(systemSymbolName: "internaldrive", accessibilityDescription: nil) ?? NSImage()
            image.isTemplate = true
            return image
        }
        let draw: () -> NSImage
        switch style {
        case .ring: draw = { rings(list) }
        case .compact: draw = { compactBars(list) }
        case .detail: draw = { detailBars(list) }
        case .number: draw = { numbers(list) }
        }
        // 先在菜单栏的外观下画成位图：亮菜单栏用深灰底环 / 黑字，暗菜单栏用浅灰 / 白字
        var image = NSImage()
        (appearance ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance {
            let vector = draw()
            let bitmap = NSImage(size: vector.size)
            bitmap.lockFocus()
            vector.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            bitmap.unlockFocus()
            image = bitmap
        }
        image.isTemplate = false
        return image
    }

    /// 和小组件同一套规则：剩余 ≤ 20% 红、≤ 30% 橙，其余用选的颜色
    static func tint(_ v: VolumeRecord) -> NSColor {
        if !v.online { return .tertiaryLabelColor }
        let free = 1 - v.usedFraction
        if free <= 0.20 { return .systemRed }
        if free <= 0.30 { return .systemOrange }
        switch v.color {
        case "blue": return .systemBlue
        case "indigo": return .systemIndigo
        case "purple": return .systemPurple
        case "pink": return .systemPink
        case "red": return .systemRed
        case "orange": return .systemOrange
        case "yellow": return .systemYellow
        case "green": return .systemGreen
        case "mint": return .systemMint
        case "teal": return .systemTeal
        case "cyan": return .systemCyan
        case "gray": return .systemGray
        default: return .controlAccentColor
        }
    }

    private static func warning(_ v: VolumeRecord) -> Bool { v.online && 1 - v.usedFraction <= 0.30 }

    private static let height: CGFloat = 22

    /// 未用部分：正文色按用户选的浓度（亮菜单栏是灰黑、暗菜单栏是灰白）
    private static var trackColor: NSColor { NSColor.labelColor.withAlphaComponent(look.track) }

    /// 可用空间：数字（一位小数）用正文色，快满时变红 / 橙；单位字母小一号、普通灰白色；离线显示「—」
    private static func amount(_ v: VolumeRecord, size: CGFloat) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        guard v.online else {
            return NSAttributedString(string: "—", attributes: [.font: font, .foregroundColor: NSColor.tertiaryLabelColor])
        }
        let (number, unit) = Fmt.compactParts(v.available)
        let out = NSMutableAttributedString(string: number, attributes: [
            .font: font, .foregroundColor: warning(v) ? tint(v) : NSColor.labelColor])
        out.append(NSAttributedString(string: unit, attributes: [
            .font: NSFont.systemFont(ofSize: size - 1.5, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor]))
        return out
    }

    /// 让文字的基线落在 y 上（不同字号也能对齐）
    private static func drawText(_ t: NSAttributedString, x: CGFloat, baseline y: CGFloat) {
        guard t.length > 0, let font = t.attribute(.font, at: 0, effectiveRange: nil) as? NSFont else { return }
        t.draw(at: CGPoint(x: x, y: y + font.descender))
    }

    /// 一行文字在 22 点高里垂直居中时的基线
    private static func centeredBaseline(_ size: CGFloat) -> CGFloat {
        let f = NSFont.systemFont(ofSize: size, weight: .semibold)
        return (height - f.capHeight) / 2
    }

    /// 横向排几组，每组宽度不同，组间留 gap
    private static func strip(_ widths: [CGFloat], gap: CGFloat, _ draw: (Int, CGFloat) -> Void) -> NSImage {
        let width = widths.reduce(0, +) + CGFloat(widths.count - 1) * gap
        let image = NSImage(size: NSSize(width: ceil(width), height: height))
        image.lockFocus()
        var x: CGFloat = 0
        for (i, w) in widths.enumerated() {
            draw(i, x)
            x += w + gap
        }
        image.unlockFocus()
        return image
    }

    private static func ring(_ v: VolumeRecord, center: CGPoint, diameter d: CGFloat, line: CGFloat) {
        let r = (d - line) / 2
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: r, startAngle: 0, endAngle: 360)
        track.lineWidth = line
        if !v.online { track.setLineDash([1.5, 2.2], count: 2, phase: 0) }
        trackColor.setStroke()
        track.stroke()
        guard v.online else { return }
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: r, startAngle: 90,
                      endAngle: 90 - 360 * max(0.01, v.usedFraction), clockwise: true)
        arc.lineWidth = line
        arc.lineCapStyle = .round
        tint(v).setStroke()
        arc.stroke()
    }

    private static func bar(_ v: VolumeRecord, in rect: NSRect) {
        let r = rect.height / 2
        trackColor.setFill()
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
        guard v.online else { return }
        var fill = rect
        fill.size.width = max(rect.height, rect.width * v.usedFraction)
        tint(v).setFill()
        NSBezierPath(roundedRect: fill, xRadius: r, yRadius: r).fill()
    }

    /// 圆环：小圆环 + 右边可用空间
    private static func rings(_ list: [VolumeRecord]) -> NSImage {
        let d: CGFloat = 15, inner: CGFloat = 4
        let texts = list.map { amount($0, size: 12) }
        let widths = texts.map { d + inner + ceil($0.size().width) }
        return strip(widths, gap: 10) { i, x in
            ring(list[i], center: CGPoint(x: x + d / 2, y: height / 2), diameter: d, line: 2.6)
            drawText(texts[i], x: x + d + inner, baseline: centeredBaseline(12))
        }
    }

    /// 紧凑：一根短条 + 右边可用空间，一行搞定
    private static func compactBars(_ list: [VolumeRecord]) -> NSImage {
        let w = CGFloat(look.compact), h: CGFloat = 6, inner: CGFloat = 4
        let texts = list.map { amount($0, size: 12) }
        let widths = texts.map { w + inner + ceil($0.size().width) }
        return strip(widths, gap: 10) { i, x in
            bar(list[i], in: NSRect(x: x, y: (height - h) / 2, width: w, height: h))
            drawText(texts[i], x: x + w + inner, baseline: centeredBaseline(12))
        }
    }

    /// 详细：上行「盘名 … 可用」同一条基线，下行整宽进度条。各列等宽（由滑块定），窄了把盘名截短
    private static func detailBars(_ list: [VolumeRecord]) -> NSImage {
        let nameFont = NSFont.systemFont(ofSize: 9.5, weight: .medium)
        let texts = list.map { amount($0, size: 10.5) }
        let widest = texts.map { ceil($0.size().width) }.max() ?? 0
        let w = max(CGFloat(look.detail), widest + 22)
        let names = list.indices.map { i -> NSAttributedString in
            let room = w - ceil(texts[i].size().width) - 6
            let attrs: [NSAttributedString.Key: Any] = [.font: nameFont, .foregroundColor: NSColor.secondaryLabelColor]
            var name = list[i].name
            var out = NSAttributedString(string: name, attributes: attrs)
            while out.size().width > room, name.count > 1 {
                name.removeLast()
                name = name.trimmingCharacters(in: .whitespaces)
                out = NSAttributedString(string: name + "…", attributes: attrs)
            }
            return out.size().width > room ? NSAttributedString() : out
        }
        let baseline: CGFloat = 10
        return strip(Array(repeating: w, count: list.count), gap: 12) { i, x in
            bar(list[i], in: NSRect(x: x, y: 3, width: w, height: 3.5))
            drawText(names[i], x: x, baseline: baseline)
            drawText(texts[i], x: x + w - ceil(texts[i].size().width), baseline: baseline)
        }
    }

    /// 每个盘：彩色类型图标 + 可用空间（快满时数字也变红 / 橙）
    private static func numbers(_ list: [VolumeRecord]) -> NSImage {
        let symbol = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        let cells: [(NSImage?, NSAttributedString)] = list.map { v in
            let icon = NSImage(systemSymbolName: v.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(symbol.applying(.init(paletteColors: [tint(v)])))
            return (icon, amount(v, size: 12))
        }
        let inner: CGFloat = 3, gap: CGFloat = 8
        let widths = cells.map { ceil(($0.0?.size.width ?? 0) + inner + $0.1.size().width) }
        let width = widths.reduce(0, +) + CGFloat(cells.count - 1) * gap
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()
        var x: CGFloat = 0
        for (i, cell) in cells.enumerated() {
            if let icon = cell.0 {
                icon.draw(in: NSRect(x: x, y: (height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height))
                drawText(cell.1, x: x + icon.size.width + inner, baseline: centeredBaseline(12))
            }
            x += widths[i] + gap
        }
        image.unlockFocus()
        return image
    }
}
