import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var sampler: Sampler
    @State private var loginItem = LoginItem.isOn
    @State private var renaming: VolumeRecord?
    @State private var newName = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                WidgetPreview(volumes: sampler.display, style: sampler.settings.style, size: .small,
                              opacity: sampler.settings.backgroundOpacity, backdrop: sampler.backdropImage("Small"))
                WidgetPreview(volumes: sampler.display, style: sampler.settings.style, size: .medium,
                              opacity: sampler.settings.backgroundOpacity, backdrop: sampler.backdropImage("Medium"))
            }
            .padding(.top, 44)
            .padding(.bottom, 4)

            Form {
                Section {
                    Picker(String(localized: "样式"), selection: $sampler.settings.style) {
                        Text("圆环").tag(DisplayStyle.ring)
                        Text("条状").tag(DisplayStyle.bar)
                        Text("数字").tag(DisplayStyle.number)
                    }
                    .pickerStyle(.segmented)
                    LabeledContent(String(localized: "颜色")) {
                        Swatches(selection: $sampler.settings.theme)
                    }
                    LabeledContent(String(localized: "背景")) {
                        HStack(spacing: 8) {
                            Image(systemName: "circle.dotted").foregroundStyle(.secondary)
                            Slider(value: $sampler.settings.backgroundOpacity, in: 0...1) { editing in
                                sampler.dragging = editing
                            }
                            .frame(width: 220)
                            Image(systemName: "circle.fill").foregroundStyle(.secondary)
                        }
                    }
                    if !sampler.axTrusted {
                        LabeledContent(String(localized: "透出桌面壁纸")) {
                            Button(String(localized: "开启…")) { sampler.requestAccessibility() }
                        }
                    }
                }

                Section(String(localized: "磁盘")) {
                    ForEach(sampler.known) { v in
                        // 一行里：图标 + 名字 | 色点 + 开关，全部垂直居中
                        HStack(spacing: 12) {
                            Label {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(v.name)
                                    Text(v.freeTotalText).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: v.symbol).foregroundStyle(v.online ? .primary : .tertiary)
                            }
                            Spacer(minLength: 8)
                            ColorDot(color: Palette.color(v.color) ?? .accentColor,
                                     selection: Binding(get: { sampler.settings.colors[v.id] },
                                                        set: { sampler.setColor(v.id, $0) }))
                            Toggle(v.name, isOn: Binding(get: { sampler.isSelected(v.id) },
                                                         set: { sampler.setSelected(v.id, $0) }))
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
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
                    .onMove { sampler.move(from: $0, to: $1) }
                }

                Section {
                    Toggle(String(localized: "在菜单栏显示"), isOn: $sampler.settings.menuBar)
                    if sampler.settings.menuBar {
                        Picker(String(localized: "菜单栏样式"), selection: $sampler.settings.menuBarStyle) {
                            Text("圆环").tag(MenuBarStyle.ring)
                            Text("紧凑").tag(MenuBarStyle.compact)
                            Text("详细").tag(MenuBarStyle.detail)
                            Text("数字").tag(MenuBarStyle.number)
                        }
                        .pickerStyle(.segmented)
                        if sampler.settings.menuBarStyle == .compact {
                            LabeledContent(String(localized: "条长度")) {
                                SliderRow(value: $sampler.settings.compactLength, range: 12...90,
                                          low: "minus", high: "plus", dragging: $sampler.dragging)
                            }
                        } else if sampler.settings.menuBarStyle == .detail {
                            LabeledContent(String(localized: "条长度")) {
                                SliderRow(value: $sampler.settings.detailLength, range: 50...180,
                                          low: "minus", high: "plus", dragging: $sampler.dragging)
                            }
                        }
                        if sampler.settings.menuBarStyle != .number {
                            LabeledContent(String(localized: "未用部分")) {
                                SliderRow(value: $sampler.settings.menuBarTrack, range: 0.08...0.8,
                                          low: "circle.dotted", high: "circle.fill", dragging: $sampler.dragging)
                            }
                        }
                    }
                    Toggle(String(localized: "登录时打开"), isOn: Binding(get: { loginItem }, set: {
                        LoginItem.set($0)
                        loginItem = LoginItem.isOn
                    }))
                } footer: {
                    Text("在桌面上点按右键，选取「编辑小组件」来添加。")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
        .frame(width: 580)
        .frame(height: 700)
        .alert(String(localized: "重命名"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(String(localized: "名称"), text: $newName)
            Button(String(localized: "好")) {
                if let v = renaming { sampler.rename(v.id, to: newName) }
                renaming = nil
            }
            Button(String(localized: "取消"), role: .cancel) { renaming = nil }
        }
    }
}

/// 和「背景」同一种滑块行：两端小图标 + 220 宽滑块，拖动时不刷新小组件
struct SliderRow: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let low: String
    let high: String
    @Binding var dragging: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: low).foregroundStyle(.secondary)
            Slider(value: $value, in: range) { dragging = $0 }
                .frame(width: 220)
            Image(systemName: high).foregroundStyle(.secondary)
        }
    }
}

/// 一排色块。第一个是「自动」：主题色里 = 系统强调色，单盘里 = 跟随主题
struct Swatches: View {
    @Binding var selection: String?
    var size: CGFloat = 16
    var spacing: CGFloat = 7

    var body: some View {
        HStack(spacing: spacing) {
            swatch(nil, Color.accentColor)
            ForEach(Palette.names, id: \.self) { swatch($0, Palette.color($0) ?? .accentColor) }
        }
    }

    private func swatch(_ name: String?, _ color: Color) -> some View {
        Button { selection = name } label: {
            ZStack {
                Circle().fill(color)
                if name == nil {
                    Text(verbatim: "A").font(.system(size: size * 0.56, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
                Circle().strokeBorder(.primary.opacity(selection == name ? 0.9 : 0), lineWidth: 2).padding(-3.5)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name ?? String(localized: "自动"))
    }
}

/// 磁盘行里的小色点，点开选这个盘自己的颜色
struct ColorDot: View {
    let color: Color
    @Binding var selection: String?
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Circle().fill(color).frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
                .contentShape(Rectangle().inset(by: -5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "颜色"))
        .popover(isPresented: $open, arrowEdge: .bottom) {
            Swatches(selection: $selection).padding(14)
        }
    }
}

/// 设置窗口顶部的实时预览，尺寸和桌面小组件一致
struct WidgetPreview: View {
    let volumes: [VolumeRecord]
    let style: DisplayStyle
    let size: WidgetSize
    var opacity: Double = 0.25
    var backdrop: NSImage? = nil

    static func dimensions(_ size: WidgetSize) -> CGSize {
        switch size {
        case .small: return CGSize(width: 164, height: 164)
        case .medium: return CGSize(width: 344, height: 164)
        case .large: return CGSize(width: 344, height: 360)
        case .extraLarge: return CGSize(width: 716, height: 360)
        }
    }

    var body: some View {
        let d = Self.dimensions(size)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        StorageView(volumes: volumes, style: style, size: size)
            .padding(16)
            .frame(width: d.width, height: d.height)
            .background { WidgetBackdrop(opacity: opacity, image: backdrop, preview: true).clipShape(shape) }
            .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

/// 自测用：`SpaceGlance --render <目录>` 把每种样式 / 尺寸 / 数量 / 亮暗渲染成 PNG
@MainActor
enum PreviewRenderer {
    static func render(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var real = SharedStore.display(snapshot: SharedStore.loadSnapshot(), settings: SharedStore.loadSettings())
        if real.isEmpty { real = SharedStore.sample }
        var offline = VolumeRecord(id: "off", name: "NAS", path: "", kind: .network,
                                   total: 7_200_000_000_000, available: 2_900_000_000_000, online: false, updatedAt: .now)
        let full = VolumeRecord(id: "full", name: "Backup", path: "", kind: .external,
                                total: 1_000_000_000_000, available: 21_000_000_000, online: true, updatedAt: .now)
        var pool = real + [offline, full]
        offline.id = "off2"; offline.kind = .external; offline.name = "Card"; offline.total = 0; offline.available = 0
        pool += [offline] + SharedStore.sample
        func take(_ n: Int) -> [VolumeRecord] { Array(pool.prefix(n)) }

        for scheme in [ColorScheme.light, .dark] {
            let name = scheme == .light ? "light" : "dark"
            for style in DisplayStyle.allCases {
                let sheet = VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 16) {
                        ForEach([1, 2, 3, 4], id: \.self) { tile(take($0), style, .small) }
                    }
                    HStack(spacing: 16) {
                        ForEach([1, 2], id: \.self) { tile(take($0), style, .medium) }
                    }
                    HStack(spacing: 16) {
                        ForEach([3, 4], id: \.self) { tile(take($0), style, .medium) }
                    }
                    HStack(spacing: 16) {
                        ForEach([1, 3], id: \.self) { tile(take($0), style, .large) }
                    }
                    HStack(spacing: 16) {
                        ForEach([5, 6], id: \.self) { tile(take($0), style, .large) }
                    }
                    tile(take(3), style, .extraLarge)
                    tile(take(8), style, .extraLarge)
                }
                .padding(24)
                .background(scheme == .light ? Color(white: 0.86) : Color(white: 0.12))
                .environment(\.colorScheme, scheme)
                write(sheet, to: dir.appendingPathComponent("\(style.rawValue)-\(name).png"))
            }
        }
        // 菜单栏图标
        for style in MenuBarStyle.allCases {
            for (look, bg) in [(NSAppearance.Name.aqua, Color(white: 0.93)), (.darkAqua, Color(white: 0.16))] {
                let image = MenuBarImage.make(volumes: take(3), style: style, appearance: NSAppearance(named: look))
                let view = Image(nsImage: image).padding(.horizontal, 10).frame(height: 24).background(bg)
                write(view, to: dir.appendingPathComponent("menubar-\(style.rawValue)-\(look == .aqua ? "light" : "dark").png"))
            }
        }
    }

    /// README 宣传图：只用示例数据（不出现用户自己的盘名），桌面渐变底 + 菜单栏 + 几个小组件，亮暗各一张
    static func showcase(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var demo = SharedStore.sample
        demo[0].color = "blue"; demo[1].color = "purple"; demo[2].color = "teal"
        var ext = demo[1]; ext.id = "s4"; ext.name = "Backup"; ext.total = 4_000_000_000_000
        ext.available = 640_000_000_000; ext.color = "pink"; ext.kind = .external
        let four = demo + [ext]
        for scheme in [ColorScheme.light, .dark] {
            let dark = scheme == .dark
            let menu = MenuBarImage.make(volumes: demo, style: .detail, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            let card: (AnyView, CGSize) -> AnyView = { view, size in
                AnyView(view.padding(16).frame(width: size.width, height: size.height)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(dark ? Color(white: 0.11).opacity(0.82) : Color.white.opacity(0.78)))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(dark ? 0.10 : 0.5), lineWidth: 0.5))
                    .shadow(color: .black.opacity(dark ? 0.35 : 0.12), radius: 18, y: 8))
            }
            let m = WidgetPreview.dimensions(.medium), sm = WidgetPreview.dimensions(.small)
            let sheet = ZStack(alignment: .top) {
                LinearGradient(colors: dark
                               ? [Color(red: 0.07, green: 0.09, blue: 0.20), Color(red: 0.22, green: 0.12, blue: 0.30), Color(red: 0.05, green: 0.16, blue: 0.22)]
                               : [Color(red: 0.72, green: 0.84, blue: 0.97), Color(red: 0.96, green: 0.86, blue: 0.84), Color(red: 0.80, green: 0.92, blue: 0.90)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        Image(systemName: "apple.logo").font(.system(size: 14, weight: .semibold))
                        Text(verbatim: "Finder").font(.system(size: 13, weight: .bold))
                        Spacer()
                        Image(nsImage: menu)
                        Image(systemName: "wifi").font(.system(size: 13, weight: .semibold))
                        Text(verbatim: "Wed 9:41").font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(dark ? Color.white : Color.black)
                    .padding(.horizontal, 18)
                    .frame(height: 30)
                    .background(dark ? Color.black.opacity(0.35) : Color.white.opacity(0.45))
                    HStack(alignment: .top, spacing: 22) {
                        VStack(spacing: 22) {
                            card(AnyView(StorageView(volumes: demo, style: .bar, size: .medium)), m)
                            card(AnyView(StorageView(volumes: four, style: .bar, size: .medium)), m)
                        }
                        VStack(spacing: 22) {
                            card(AnyView(StorageView(volumes: demo, style: .ring, size: .medium)), m)
                            HStack(spacing: 16) {
                                card(AnyView(StorageView(volumes: Array(demo.prefix(1)), style: .ring, size: .small)), sm)
                                card(AnyView(StorageView(volumes: Array(demo.prefix(2)), style: .number, size: .small)), sm)
                            }
                        }
                    }
                    .padding(.top, 40)
                }
            }
            .frame(width: 820, height: 470)
            .environment(\.colorScheme, scheme)
            write(sheet, to: dir.appendingPathComponent("hero-\(dark ? "dark" : "light").png"))

            // 四种菜单栏样式
            let rows = VStack(alignment: .leading, spacing: 10) {
                ForEach(MenuBarStyle.allCases) { style in
                    HStack(spacing: 14) {
                        Text(verbatim: ["ring": "Rings", "compact": "Compact", "detail": "Detailed", "number": "Numbers"][style.rawValue] ?? "")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                            .frame(width: 70, alignment: .leading)
                        Image(nsImage: MenuBarImage.make(volumes: demo, style: style,
                                                         appearance: NSAppearance(named: dark ? .darkAqua : .aqua)))
                    }
                    .frame(height: 26)
                }
            }
            .padding(20)
            .background(dark ? Color(white: 0.12) : Color(white: 0.95))
            .environment(\.colorScheme, scheme)
            write(rows, to: dir.appendingPathComponent("menubar-\(dark ? "dark" : "light").png"))
        }
    }

    private static func tile(_ vs: [VolumeRecord], _ style: DisplayStyle, _ size: WidgetSize) -> some View {
        let d = WidgetPreview.dimensions(size)
        return StorageView(volumes: vs, style: style, size: size)
            .padding(16)
            .frame(width: d.width, height: d.height)
            .background(.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private static func write(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let cg = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: cg)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
