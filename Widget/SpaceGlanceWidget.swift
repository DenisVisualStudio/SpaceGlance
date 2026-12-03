import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 每个小组件自己的配置（右键 ›「编辑小组件」）

enum StyleOption: String, AppEnum {
    case app, ring, bar, number

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "样式"
    static let caseDisplayRepresentations: [StyleOption: DisplayRepresentation] = [
        .app: "跟随 App 设置",
        .ring: "圆环",
        .bar: "条状",
        .number: "数字",
    ]
}

struct DiskEntity: AppEntity {
    let id: String
    let name: String

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "磁盘"
    static let defaultQuery = DiskQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DiskQuery: EntityQuery {
    private func all() -> [DiskEntity] {
        let snapshot = SharedStore.loadSnapshot()
        let settings = SharedStore.loadSettings()
        let ids = settings.order + snapshot.volumes.map(\.id).filter { !settings.order.contains($0) }
        return SharedStore.display(snapshot: snapshot, settings: settings, only: ids)
            .map { DiskEntity(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [DiskEntity] {
        let list = all()
        return identifiers.compactMap { id in list.first { $0.id == id } }
    }

    func suggestedEntities() async throws -> [DiskEntity] { all() }
}

struct StorageIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "存储空间"
    static let description = IntentDescription("查看磁盘的已用和可用空间。")

    @Parameter(title: "样式", default: .app)
    var style: StyleOption

    /// 留空 = 用 App 里勾选的磁盘
    @Parameter(title: "磁盘")
    var disks: [DiskEntity]?
}

// MARK: - 时间线

struct StorageEntry: TimelineEntry {
    let date: Date
    let volumes: [VolumeRecord]
    let style: DisplayStyle
    var opacity: Double = 0.25
    var backdrop: Data? = nil
}

struct StorageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StorageEntry {
        StorageEntry(date: .now, volumes: SharedStore.sample, style: .ring)
    }

    func snapshot(for configuration: StorageIntent, in context: Context) async -> StorageEntry {
        let entry = current(configuration, context)
        // 小组件库里还没数据时给个示例
        return entry.volumes.isEmpty && context.isPreview
            ? StorageEntry(date: .now, volumes: SharedStore.sample, style: entry.style) : entry
    }

    func timeline(for configuration: StorageIntent, in context: Context) async -> Timeline<StorageEntry> {
        // 数据变了宿主 App 会主动叫刷新；这里只是兜底
        Timeline(entries: [current(configuration, context)], policy: .after(.now.addingTimeInterval(15 * 60)))
    }

    private func current(_ configuration: StorageIntent, _ context: Context) -> StorageEntry {
        var entry = current(configuration)
        entry.backdrop = SharedStore.backdrop(for: context.displaySize)
        return entry
    }

    private func current(_ configuration: StorageIntent) -> StorageEntry {
        let settings = SharedStore.loadSettings()
        let volumes = SharedStore.display(snapshot: SharedStore.loadSnapshot(), settings: settings,
                                          only: configuration.disks?.map(\.id) ?? [])
        let style: DisplayStyle
        switch configuration.style {
        case .app: style = settings.style
        case .ring: style = .ring
        case .bar: style = .bar
        case .number: style = .number
        }
        return StorageEntry(date: .now, volumes: volumes, style: style,
                            opacity: settings.backgroundOpacity)
    }
}

// MARK: - 小组件

struct StorageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StorageEntry

    var body: some View {
        StorageView(volumes: entry.volumes, style: entry.style, size: size)
            .containerBackground(for: .widget) { WidgetBackdrop(opacity: entry.opacity, image: entry.backdrop.flatMap(NSImage.init(data:))) }
            .widgetURL(URL(string: "spaceglance://open"))
    }

    private var size: WidgetSize {
        switch family {
        case .systemSmall: return .small
        case .systemMedium: return .medium
        case .systemExtraLarge: return .extraLarge
        default: return .large
        }
    }
}

struct StorageWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "StorageWidget", intent: StorageIntent.self, provider: StorageProvider()) { entry in
            StorageWidgetView(entry: entry)
        }
        .configurationDisplayName("存储空间")
        .description("查看磁盘的已用和可用空间。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

@main
struct SpaceGlanceWidgets: WidgetBundle {
    var body: some Widget {
        StorageWidget()
    }
}
