import SwiftUI
import WidgetKit

/// 小组件和 App 里的预览、菜单栏面板共用这一套视图
enum WidgetSize { case small, medium, large, extraLarge }

extension VolumeRecord {
    var symbol: String {
        switch kind {
        case .system: return "internaldrive.fill"
        case .external: return "externaldrive.fill"
        case .network: return "server.rack"
        }
    }

    var offlineSymbol: String {
        kind == .network ? "network.slash" : "externaldrive.badge.xmark"
    }

    /// 平时用系统强调色，快满时才换成系统的橙 / 红
    /// 警示优先于用户选的颜色：剩余 ≤ 20% 一律红，≤ 30% 一律橙；其余用选的颜色（单盘 > 主题 > 系统强调色）
    var tint: Color {
        if !online { return .secondary }
        let free = 1 - usedFraction
        if free <= 0.20 { return .red }
        if free <= 0.30 { return .orange }
        return Palette.color(color) ?? .accentColor
    }

    /// 把可用空间那个数字加粗、用主文字色，其余保持次要色
    func emphasized(_ s: String) -> Text {
        let key = Fmt.bytes(available)
        guard online, let r = s.range(of: key) else { return Text(verbatim: s).foregroundStyle(.secondary) }
        return Text(verbatim: String(s[..<r.lowerBound])).foregroundStyle(.secondary)
            + Text(verbatim: key).fontWeight(.semibold).foregroundStyle(.primary)
            + Text(verbatim: String(s[r.upperBound...])).foregroundStyle(.secondary)
    }

    var freeLabel: Text { emphasized(freeText) }
    var detailLabel: Text { emphasized(detailText) }
    var freeTotalLabel: Text { emphasized(freeTotalText) }
    var freeShortLabel: Text { emphasized(freeShort) }

    var percentText: String { Fmt.percent(usedFraction) }
    var freeShort: String { online ? Fmt.bytes(available) : String(localized: "未连接") }
    var freeText: String { online ? String(localized: "可用 \(Fmt.bytes(available))") : String(localized: "未连接") }

    /// 一行写全：已用、可用、总容量
    var detailText: String {
        if online {
            return String(localized: "已用 \(Fmt.bytes(used)) · 可用 \(Fmt.bytes(available)) · 共 \(Fmt.bytes(total))")
        }
        return total > 0 ? String(localized: "未连接 · 上次可用 \(Fmt.bytes(available))") : String(localized: "未连接")
    }

    var freeTotalText: String {
        if online { return String(localized: "可用 \(Fmt.bytes(available)) · 共 \(Fmt.bytes(total))") }
        return total > 0 ? String(localized: "未连接 · 上次可用 \(Fmt.bytes(available))") : String(localized: "未连接")
    }
}

extension Palette {
    static func color(_ name: String?) -> Color? {
        switch name {
        case "blue": return .blue
        case "indigo": return .indigo
        case "purple": return .purple
        case "pink": return .pink
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "mint": return .mint
        case "teal": return .teal
        case "cyan": return .cyan
        case "gray": return .gray
        default: return nil
        }
    }
}

/// 小组件底色：系统毛玻璃材质 + 一层可调浓度的窗口底色（亮暗自动）。
/// 桌面全彩模式下系统不让小组件透出壁纸，材质会画成带渐变的灰，这已是最接近原生的效果。
/// 底色：有模糊壁纸底图时用它（仿真透明），上面叠一层可调浓度的黑（浅色模式白）。
/// opacity：0 = 完全透出模糊壁纸，1 = 几乎不透明
struct WidgetBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let opacity: Double
    var image: NSImage? = nil
    /// App 里的预览：没有壁纸底图时，深色直接画桌面实测的灰（#434343 → #282828）
    var preview = false

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else if preview && scheme == .dark {
                Color(white: 0x43 / 255)
            } else {
                Rectangle().fill(.regularMaterial)
            }
            (scheme == .dark ? Color.black : Color.white).opacity(opacity * 0.85)
        }
    }
}

struct StorageView: View {
    let volumes: [VolumeRecord]
    let style: DisplayStyle
    let size: WidgetSize

    var body: some View {
        if volumes.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "externaldrive").font(.title2)
                Text("在 App 里选择磁盘").font(.caption)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Group {
                switch style {
                case .ring: RingLayout(vs: volumes, size: size)
                case .bar: BarLayout(vs: volumes, size: size)
                case .number: NumberLayout(vs: volumes, size: size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - 基础部件

struct RingGauge<Center: View>: View {
    let v: VolumeRecord
    let diameter: CGFloat
    let line: CGFloat
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, style: StrokeStyle(lineWidth: line, lineCap: .round, dash: v.online ? [] : [0.1, line * 1.9]))
            if v.online {
                Circle()
                    .trim(from: 0, to: max(0.004, v.usedFraction))
                    .stroke(v.tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
            }
            center()
        }
        .padding(line / 2)
        .frame(width: diameter, height: diameter)
    }
}

struct UsageBar: View {
    let v: VolumeRecord
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                if v.online {
                    Capsule().fill(v.tint)
                        .frame(width: max(height, g.size.width * v.usedFraction))
                        .widgetAccentable()
                }
            }
        }
        .frame(height: height)
    }
}

struct VolumeHeader: View {
    let v: VolumeRecord
    var font: Font = .caption.weight(.semibold)

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: v.symbol).imageScale(.small).foregroundStyle(.secondary)
            Text(v.name).lineLimit(1)
        }
        .font(font)
    }
}

/// 环里的字：在线显示百分比，离线显示断开图标
struct RingCenter: View {
    let v: VolumeRecord
    let fontSize: CGFloat
    var caption = false

    var body: some View {
        if v.online {
            VStack(spacing: -1) {
                Text(v.percentText)
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if caption {
                    Text("已用").font(.system(size: max(9, fontSize * 0.42))).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
        } else {
            Image(systemName: v.offlineSymbol)
                .font(.system(size: fontSize * 1.05))
                .foregroundStyle(.tertiary)
        }
    }
}

/// 三个数：已用 / 可用 / 总容量
struct StatBlocks: View {
    let v: VolumeRecord
    var valueFont: Font = .callout.weight(.semibold)

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            block(String(localized: "已用"), v.online ? Fmt.bytes(v.used) : "—")
            block(String(localized: "可用"), v.online || v.total > 0 ? Fmt.bytes(v.available) : "—")
            block(String(localized: "总容量"), v.total > 0 ? Fmt.bytes(v.total) : "—")
        }
    }

    private func block(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(valueFont).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .opacity(v.online ? 1 : 0.55)
    }
}

/// 可用空间的大数字 + 小一号的单位
struct FreeNumber: View {
    let v: VolumeRecord
    let size: CGFloat

    var body: some View {
        let p = Fmt.parts(v.available)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.08) {
            if v.online {
                Text(p.0).font(.system(size: size, weight: .semibold, design: .rounded))
                Text(p.1).font(.system(size: max(10, size * 0.42), weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            } else {
                Text(verbatim: "—").font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(.tertiary)
            }
        }
        .lineLimit(1)
    }
}

/// 特大尺寸：把行分成两栏
struct TwoColumns<Row: View>: View {
    let vs: [VolumeRecord]
    @ViewBuilder var row: (VolumeRecord) -> Row

    var body: some View {
        let half = (vs.count + 1) / 2
        HStack(alignment: .top, spacing: 28) {
            VStack(spacing: 0) {
                ForEach(vs.prefix(half)) { row($0).frame(maxHeight: .infinity) }
            }
            VStack(spacing: 0) {
                ForEach(vs.dropFirst(half)) { row($0).frame(maxHeight: .infinity) }
                if vs.count % 2 == 1 { Color.clear.frame(maxHeight: .infinity) }
            }
        }
    }
}

// MARK: - 圆环

struct RingLayout: View {
    let vs: [VolumeRecord]
    let size: WidgetSize

    var body: some View {
        switch size {
        case .small:
            if vs.count == 1 { smallSingle(vs[0]) } else { smallGrid(Array(vs.prefix(4))) }
        case .medium:
            if vs.count == 1 { side(vs[0], diameter: 104) } else {
                let list = Array(vs.prefix(4))
                HStack(alignment: .center, spacing: 4) {
                    ForEach(list) { column($0, diameter: [80, 80, 72, 66][list.count - 1]).frame(maxWidth: .infinity) }
                }
            }
        case .large:
            if vs.count == 1 { largeSingle(vs[0]) } else {
                let list = Array(vs.prefix(6))
                VStack(spacing: 0) {
                    ForEach(list) { row($0, diameter: list.count <= 3 ? 62 : (list.count <= 5 ? 50 : 42)).frame(maxHeight: .infinity) }
                }
            }
        case .extraLarge:
            let list = Array(vs.prefix(10))
            if list.count <= 3 {
                HStack(spacing: 12) { ForEach(list) { largeSingle($0).frame(maxWidth: .infinity) } }
            } else {
                TwoColumns(vs: list) { row($0, diameter: list.count <= 6 ? 62 : 50) }
            }
        }
    }

    private func smallSingle(_ v: VolumeRecord) -> some View {
        VStack(spacing: 5) {
            VolumeHeader(v: v).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            RingGauge(v: v, diameter: 82, line: 9) { RingCenter(v: v, fontSize: 21, caption: true) }
            Spacer(minLength: 0)
            v.freeLabel.font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func smallGrid(_ list: [VolumeRecord]) -> some View {
        let big = list.count <= 2
        let rows = big ? [list] : [Array(list.prefix(2)), Array(list.dropFirst(2))]
        return VStack(spacing: big ? 0 : 7) {
            ForEach(rows, id: \.self) { r in
                HStack(spacing: 6) {
                    ForEach(r) { v in
                        VStack(spacing: 3) {
                            RingGauge(v: v, diameter: big ? 58 : 44, line: big ? 6.5 : 5) {
                                RingCenter(v: v, fontSize: big ? 15 : 11.5)
                            }
                            Text(v.name).font(.system(size: 10, weight: .medium)).lineLimit(1)
                            if big {
                                v.freeShortLabel.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if r.count == 1 && !big { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
    }

    private func column(_ v: VolumeRecord, diameter: CGFloat) -> some View {
        VStack(spacing: 5) {
            RingGauge(v: v, diameter: diameter, line: diameter * 0.11) { RingCenter(v: v, fontSize: diameter * 0.25) }
            Text(v.name).font(.caption.weight(.semibold)).lineLimit(1)
            v.freeLabel.font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    /// 环在左，三行数字在右
    private func side(_ v: VolumeRecord, diameter: CGFloat) -> some View {
        let big = diameter > 80
        return HStack(spacing: big ? 18 : 9) {
            RingGauge(v: v, diameter: diameter, line: big ? 11 : 7.5) {
                RingCenter(v: v, fontSize: big ? 26 : 16, caption: big)
            }
            VStack(alignment: .leading, spacing: big ? 4 : 2) {
                VolumeHeader(v: v, font: big ? .headline : .caption.weight(.semibold))
                if v.online {
                    Group {
                        Text("已用 \(Fmt.bytes(v.used))")
                        v.freeLabel
                        Text("共 \(Fmt.bytes(v.total))")
                    }
                    .font(big ? .subheadline : .caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                } else {
                    Text(v.total > 0 ? String(localized: "未连接\n上次可用 \(Fmt.bytes(v.available))") : String(localized: "未连接"))
                        .font(big ? .subheadline : .caption2)
                        .foregroundStyle(.secondary)
                        .minimumScaleFactor(0.75)
                }
            }
            if big { Spacer(minLength: 0) }
        }
    }

    /// 大号的一行：左环、中间盘名和已用 / 总量、右边大字写可用空间，把宽度用满
    private func row(_ v: VolumeRecord, diameter: CGFloat) -> some View {
        let big = diameter >= 60
        return HStack(spacing: big ? 13 : 11) {
            RingGauge(v: v, diameter: diameter, line: diameter * 0.125) { RingCenter(v: v, fontSize: diameter * 0.27) }
            VStack(alignment: .leading, spacing: big ? 4 : 2) {
                VolumeHeader(v: v, font: .system(size: big ? 14 : 13, weight: .semibold))
                Text(v.online ? String(localized: "已用 \(Fmt.bytes(v.used)) · 共 \(Fmt.bytes(v.total))") : v.detailText)
                    .font(.system(size: big ? 11.5 : 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if v.online {
                VStack(alignment: .trailing, spacing: -1) {
                    FreeNumber(v: v, size: big ? 26 : (diameter >= 48 ? 22 : 20))
                    Text("可用").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .fixedSize()
            }
        }
    }

    private func largeSingle(_ v: VolumeRecord) -> some View {
        VStack(spacing: 10) {
            VolumeHeader(v: v, font: .headline).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            RingGauge(v: v, diameter: 168, line: 17) { RingCenter(v: v, fontSize: 42, caption: true) }
            Spacer(minLength: 0)
            if v.online || v.total > 0 {
                StatBlocks(v: v)
            }
            if !v.online {
                Text("未连接").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 条状

struct BarLayout: View {
    let vs: [VolumeRecord]
    let size: WidgetSize

    var body: some View {
        switch size {
        case .small:
            if vs.count == 1 { hero(vs[0], percentSize: 36, stats: false) } else {
                let list = Array(vs.prefix(4))
                VStack(spacing: 0) {
                    ForEach(list) { compactRow($0, footnote: list.count <= 3).frame(maxHeight: .infinity) }
                }
            }
        case .medium:
            if vs.count == 1 { hero(vs[0], percentSize: 40, stats: true) } else {
                CompactList(vs: Array(vs.prefix(vs.count > 3 ? 4 : 3)), header: vs.count <= 3)
            }
        case .large:
            if vs.count == 1 { hero(vs[0], percentSize: 64, stats: true) } else {
                CompactList(vs: Array(vs.prefix(7)), header: true, detail: vs.count <= 4)
            }
        case .extraLarge:
            let list = Array(vs.prefix(12))
            if list.count <= 5 {
                VStack(spacing: 0) { ForEach(list) { fullRow($0).frame(maxHeight: .infinity) } }
            } else {
                TwoColumns(vs: list) { fullRow($0) }
            }
        }
    }

    private func hero(_ v: VolumeRecord, percentSize: CGFloat, stats: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VolumeHeader(v: v, font: stats ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(v.online ? v.percentText : "—")
                    .font(.system(size: percentSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(v.online ? String(localized: "已用") : String(localized: "未连接"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            UsageBar(v: v, height: stats ? 10 : 8)
            if stats {
                StatBlocks(v: v).padding(.top, 4)
                if percentSize > 50 { Spacer(minLength: 0) }
            } else {
                Text(v.total > 0 ? String(localized: "可用 \(Fmt.bytes(v.available))") : " ")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func compactRow(_ v: VolumeRecord, footnote: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(v.name).font(.caption.weight(.medium)).lineLimit(1)
                Spacer(minLength: 2)
                if v.online {
                    Text(v.percentText).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            UsageBar(v: v, height: 6)
            if footnote {
                v.freeLabel.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func wideRow(_ v: VolumeRecord) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                VolumeHeader(v: v)
                Spacer(minLength: 4)
                v.freeTotalLabel.font(.caption2).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            UsageBar(v: v, height: 6)
        }
    }

    private func fullRow(_ v: VolumeRecord) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                VolumeHeader(v: v, font: .subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if v.online {
                    Text(v.percentText).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            UsageBar(v: v, height: 8)
            v.detailLabel.font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// 中号长条的紧凑列表（参考 Claude 用量小组件）：
/// 标题行（图标 + 「存储空间」｜更新时间），每个盘一行「盘名 ……… **77%** · 可用 115 GB」，下面一条细进度条
struct CompactList: View {
    let vs: [VolumeRecord]
    var header = true
    /// 大号空间够时，进度条下再加一行「已用 … · 共 …」
    var detail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if header {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.tint)
                        .widgetAccentable()
                    Text("存储空间").font(.system(size: 16, weight: .semibold))
                    Spacer(minLength: 6)
                    if let latest = vs.filter(\.online).map(\.updatedAt).max() {
                        Text(latest, style: .time)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .frame(maxHeight: detail ? 30 : .infinity, alignment: .top)
            }
            // 中号：各行贴底排紧；大号：各行在剩下的高度里均匀分布
            ForEach(vs) { v in
                row(v).frame(maxHeight: .infinity, alignment: detail ? .center : .bottom)
            }
        }
    }

    private func row(_ v: VolumeRecord) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(v.name)
                    .font(.system(size: 14))
                    .foregroundStyle(v.online ? .primary : .secondary)
                    .opacity(0.88)
                    .lineLimit(1)
                Spacer(minLength: 6)
                trailing(v).lineLimit(1).fixedSize()
            }
            ThinBar(v: v)
            if detail && v.online {
                Text("已用 \(Fmt.bytes(v.used)) · 共 \(Fmt.bytes(v.total))")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }

    /// **77%** · 可用 115 GB ——百分比最显眼，可用空间次之，其余淡
    private func trailing(_ v: VolumeRecord) -> Text {
        guard v.online else {
            return Text("未连接").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        return Text(v.percentText).font(.system(size: 13, weight: .bold)).foregroundStyle(.primary)
            + Text(verbatim: "  ·  ").font(.system(size: 12)).foregroundStyle(.tertiary)
            + Text("可用").font(.system(size: 12)).foregroundStyle(.secondary)
            + Text(verbatim: " ").font(.system(size: 12))
            + Text(Fmt.bytes(v.available)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.primary.opacity(0.85))
    }
}

/// 细进度条：轨道用同色的暗色（不是灰），已用部分用盘的颜色
struct ThinBar: View {
    let v: VolumeRecord
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(v.online ? v.tint.opacity(0.22) : Color.secondary.opacity(0.18))
                if v.online {
                    Capsule().fill(v.tint)
                        .frame(width: max(height, g.size.width * v.usedFraction))
                        .widgetAccentable()
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - 数字（突出可用空间）

struct NumberLayout: View {
    let vs: [VolumeRecord]
    let size: WidgetSize

    var body: some View {
        switch size {
        case .small:
            if vs.count == 1 { column(vs[0], numberSize: 40) } else {
                VStack(spacing: 0) {
                    ForEach(vs.prefix(4)) { compactRow($0).frame(maxHeight: .infinity) }
                }
            }
        case .medium:
            let list = Array(vs.prefix(4))
            HStack(alignment: .top, spacing: 14) {
                ForEach(list) { column($0, numberSize: [46, 36, 27, 21][list.count - 1]).frame(maxWidth: .infinity) }
            }
        case .large:
            let list = Array(vs.prefix(6))
            if list.count == 1 { column(list[0], numberSize: 72, stats: true) } else {
                VStack(spacing: 0) {
                    ForEach(list) { fullRow($0, numberSize: list.count <= 3 ? 30 : 22).frame(maxHeight: .infinity) }
                }
            }
        case .extraLarge:
            let list = Array(vs.prefix(12))
            if list.count <= 4 {
                HStack(alignment: .top, spacing: 20) {
                    ForEach(list) { column($0, numberSize: [72, 60, 48, 38][list.count - 1], stats: list.count <= 2).frame(maxWidth: .infinity) }
                }
            } else {
                TwoColumns(vs: list) { fullRow($0, numberSize: 26) }
            }
        }
    }

    private func number(_ v: VolumeRecord, size: CGFloat) -> some View {
        let p = Fmt.parts(v.available)
        return HStack(alignment: .firstTextBaseline, spacing: size * 0.08) {
            if v.online {
                Text(p.0).font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(p.1).font(.system(size: max(10, size * 0.42), weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            } else {
                Text("—").font(.system(size: size, weight: .semibold, design: .rounded)).foregroundStyle(.tertiary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    private func column(_ v: VolumeRecord, numberSize: CGFloat, stats: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            VolumeHeader(v: v, font: stats ? .headline : .caption.weight(.semibold))
            Spacer(minLength: 0)
            number(v, size: numberSize)
            Text(v.online ? String(localized: "可用") : String(localized: "未连接"))
                .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            UsageBar(v: v, height: stats ? 8 : 4)
            if stats {
                StatBlocks(v: v).padding(.top, 6)
            } else {
                Text(v.total > 0 ? String(localized: "共 \(Fmt.bytes(v.total))") : " ")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compactRow(_ v: VolumeRecord) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(v.name).font(.caption.weight(.medium)).lineLimit(1)
                Spacer(minLength: 2)
                if v.online {
                    Text(Fmt.bytes(v.available))
                        .font(.system(.footnote, design: .rounded).weight(.semibold)).monospacedDigit().lineLimit(1)
                        .layoutPriority(1)
                } else {
                    Text("未连接").font(.caption2).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1)
                }
            }
            UsageBar(v: v, height: 3)
        }
    }

    private func fullRow(_ v: VolumeRecord, numberSize: CGFloat) -> some View {
        VStack(spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    VolumeHeader(v: v, font: .subheadline.weight(.semibold))
                    Text(v.online ? String(localized: "已用 \(Fmt.bytes(v.used)) · 共 \(Fmt.bytes(v.total))") : v.detailText)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: -2) {
                    number(v, size: numberSize)
                    if v.online {
                        Text("可用").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .layoutPriority(1)
            }
            UsageBar(v: v, height: 4)
        }
    }
}
