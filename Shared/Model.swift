import Foundation

enum AppGroup {
    /// macOS 的 App Group：团队号开头的不需要描述文件，Developer ID 签名即可用
    static let id = "D53PZCN22U.com.denis.spaceglance"
}

enum VolumeKind: String, Codable {
    case system, external, network
}

/// 一个卷最近一次读到的容量。离线后保留，供小组件显示「未连接」和上次数据
struct VolumeRecord: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var path: String
    var kind: VolumeKind
    var total: Int64
    var available: Int64
    var online: Bool
    var updatedAt: Date
    /// 显示时才填：这个盘用的颜色名（见 Palette），nil = 系统强调色
    var color: String? = nil

    var used: Int64 { max(0, total - available) }
    var usedFraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }
}

enum DisplayStyle: String, Codable, CaseIterable, Identifiable {
    case ring, bar, number
    var id: String { rawValue }
}

/// 菜单栏的样式，和小组件分开选。每种都带具体的可用空间数字
enum MenuBarStyle: String, Codable, CaseIterable, Identifiable {
    case ring, compact, detail, number
    var id: String { rawValue }
}

struct WidgetSettings: Codable, Equatable {
    /// 所有见过的卷的显示顺序
    var order: [String] = []
    /// 勾选要显示的卷
    var selected: [String] = []
    var style: DisplayStyle = .ring
    /// 用户改的名字
    var names: [String: String] = [:]
    /// 首次运行时自动勾选当前连接的卷，之后不再自动勾
    var configured = false
    /// 菜单栏模块（只有宿主 App 用）
    var menuBar = true
    var menuBarStyle: MenuBarStyle = .detail
    /// 菜单栏进度条长度（点），紧凑和详细各存一份：紧凑 = 短条长度，详细 = 每列宽度（窄了盘名会截短）
    var compactLength: Double = 28
    var detailLength: Double = 112
    /// 菜单栏进度条 / 圆环里「未用部分」的浓度 0…1
    var menuBarTrack: Double = 0.32
    /// 整体主题色（Palette 里的名字），nil = 系统强调色
    var theme: String?
    /// 单独给某个盘选的颜色，优先于主题色
    var colors: [String: String] = [:]
    /// 小组件底色的浓度 0…1（0 = 只有毛玻璃材质，1 = 不透明实色）
    var backgroundOpacity: Double = 0.25

    init() {}

    /// 以后加字段时，旧文件里缺的键用默认值
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        order = try c.decodeIfPresent([String].self, forKey: .order) ?? []
        selected = try c.decodeIfPresent([String].self, forKey: .selected) ?? []
        style = try c.decodeIfPresent(DisplayStyle.self, forKey: .style) ?? .ring
        names = try c.decodeIfPresent([String: String].self, forKey: .names) ?? [:]
        configured = try c.decodeIfPresent(Bool.self, forKey: .configured) ?? false
        menuBar = try c.decodeIfPresent(Bool.self, forKey: .menuBar) ?? true
        menuBarStyle = try c.decodeIfPresent(MenuBarStyle.self, forKey: .menuBarStyle) ?? .detail
        compactLength = try c.decodeIfPresent(Double.self, forKey: .compactLength) ?? 28
        detailLength = try c.decodeIfPresent(Double.self, forKey: .detailLength) ?? 112
        menuBarTrack = try c.decodeIfPresent(Double.self, forKey: .menuBarTrack) ?? 0.32
        theme = try c.decodeIfPresent(String.self, forKey: .theme)
        colors = try c.decodeIfPresent([String: String].self, forKey: .colors) ?? [:]
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 0.25
    }
}

struct Snapshot: Codable, Equatable {
    var volumes: [VolumeRecord] = []
    var updatedAt = Date.distantPast
}

/// 宿主 App 写、小组件读。两个 JSON 文件放在 App Group 容器里
enum SharedStore {
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
    }

    private static func url(_ name: String) -> URL? {
        directory?.appendingPathComponent(name)
    }

    private static func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let url = url(name), let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T, to name: String) {
        guard let dir = directory, let url = url(name) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// 底图按小组件尺寸命名，如 backdrop-344x164.png
    static func backdropKey(_ size: CGSize) -> String { "\(Int(size.width.rounded()))x\(Int(size.height.rounded()))" }

    /// 宿主 App 生成的模糊壁纸底图
    static func backdrop(for size: CGSize) -> Data? {
        guard let dir = directory else { return nil }
        return try? Data(contentsOf: dir.appendingPathComponent("backdrop-\(backdropKey(size)).png"))
    }

    /// 设置预览用：找一张比例最接近的底图
    static func anyBackdrop(aspect: CGFloat) -> Data? {
        guard let dir = directory,
              let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return nil }
        let best = files.filter { $0.hasPrefix("backdrop-") && $0.hasSuffix(".png") }.min { a, b in
            func diff(_ f: String) -> CGFloat {
                let p = f.dropFirst(9).dropLast(4).split(separator: "x").compactMap { Double($0) }
                return p.count == 2 && p[1] > 0 ? abs(CGFloat(p[0] / p[1]) - aspect) : 99
            }
            return diff(a) < diff(b)
        }
        return best.flatMap { try? Data(contentsOf: dir.appendingPathComponent($0)) }
    }

    static func loadSnapshot() -> Snapshot { load("snapshot.json", as: Snapshot.self) ?? Snapshot() }
    static func saveSnapshot(_ s: Snapshot) { save(s, to: "snapshot.json") }
    static func loadSettings() -> WidgetSettings { load("settings.json", as: WidgetSettings.self) ?? WidgetSettings() }
    static func saveSettings(_ s: WidgetSettings) { save(s, to: "settings.json") }

    /// 套用自定义名字和顺序。`only` 非空时只显示这些（小组件自己的配置）
    static func display(snapshot: Snapshot, settings: WidgetSettings, only: [String] = []) -> [VolumeRecord] {
        let byID = Dictionary(snapshot.volumes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ids: [String]
        if only.isEmpty {
            let chosen = Set(settings.selected)
            let ordered = settings.order.filter { chosen.contains($0) }
            ids = ordered + settings.selected.filter { !ordered.contains($0) }
        } else {
            ids = only
        }
        return ids.compactMap { id in
            guard var v = byID[id] else { return nil }
            if let custom = settings.names[id], !custom.isEmpty { v.name = custom }
            v.color = settings.colors[id] ?? settings.theme
            return v
        }
    }

    /// 小组件库里的示例
    static let sample: [VolumeRecord] = [
        VolumeRecord(id: "s1", name: "Macintosh HD", path: "/", kind: .system,
                     total: 494_000_000_000, available: 182_000_000_000, online: true, updatedAt: .now),
        VolumeRecord(id: "s2", name: "SSD", path: "/Volumes/SSD", kind: .external,
                     total: 2_000_000_000_000, available: 485_000_000_000, online: true, updatedAt: .now),
        VolumeRecord(id: "s3", name: "NAS", path: "/Volumes/NAS", kind: .network,
                     total: 8_000_000_000_000, available: 3_100_000_000_000, online: true, updatedAt: .now),
    ]
}

/// 可选的颜色，都是系统色（亮暗外观下系统会自动调）
enum Palette {
    static let names = ["blue", "indigo", "purple", "pink", "red", "orange", "yellow", "green", "mint", "teal", "cyan", "gray"]
}

enum Fmt {
    /// 和访达一样按 1000 进位。返回（数字, 单位）
    static func parts(_ bytes: Int64) -> (String, String) {
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var v = Double(max(0, bytes))
        var i = 0
        while v >= 999.5 && i < units.count - 1 { v /= 1000; i += 1 }
        let digits = (i <= 2 || v >= 99.95) ? 0 : (v >= 9.995 ? 1 : 2)
        return (v.formatted(.number.precision(.fractionLength(digits))), units[i])
    }

    static func bytes(_ bytes: Int64) -> String {
        let p = parts(bytes)
        return "\(p.0) \(p.1)"
    }

    /// 菜单栏里用的短写法，统一保留一位小数：46.2G、170.0G、3.0T。返回（数字, 单位）
    static func compactParts(_ bytes: Int64) -> (String, String) {
        let units = ["B", "K", "M", "G", "T", "P"]
        var v = Double(max(0, bytes))
        var i = 0
        while v >= 999.95 && i < units.count - 1 { v /= 1000; i += 1 }
        return (v.formatted(.number.precision(.fractionLength(1)).grouping(.never)), units[i])
    }

    static func compact(_ bytes: Int64) -> String {
        let p = compactParts(bytes)
        return p.0 + p.1
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
