import AppKit
import Combine
import WidgetKit

/// 读各个卷的容量，写进 App Group，再让小组件刷新。
/// 小组件扩展在沙盒里，读不了 /Volumes 下的卷，所以一律由这里读。
@MainActor
final class Sampler: ObservableObject {
    static let shared = Sampler()

    @Published private(set) var snapshot: Snapshot
    @Published var settings: WidgetSettings {
        didSet {
            guard settings != oldValue else { return }
            SharedStore.saveSettings(settings)
            if !dragging { reloadSoon() }
        }
    }

    /// 拖滑条时不刷新小组件（系统有刷新次数额度），松手再刷新
    var dragging = false {
        didSet { if !dragging { reloadSoon() } }
    }

    /// 是否已有辅助功能权限（读桌面小组件位置、做透明底要用）
    @Published private(set) var axTrusted = AXIsProcessTrusted()

    /// 弹系统的辅助功能授权提示
    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        axTrusted = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// 壁纸底图更新时 +1，设置里的预览跟着重读
    @Published private(set) var backdropVersion = 0 {
        didSet { backdropCache = [:] }
    }
    private var backdropCache: [String: NSImage] = [:]

    /// 设置预览用的壁纸底图；这个尺寸没有就借大号的
    func backdropImage(_ family: String) -> NSImage? {
        if let hit = backdropCache[family] { return hit }
        let data = SharedStore.anyBackdrop(aspect: family == "Small" ? 1 : 344.0 / 164.0)
        let image = data.flatMap(NSImage.init(data:))
        backdropCache[family] = image
        return image
    }

    private var reloadWork: DispatchWorkItem?
    private func reloadSoon() {
        reloadWork?.cancel()
        let work = DispatchWorkItem { WidgetCenter.shared.reloadAllTimelines() }
        reloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    /// 套用了勾选、顺序、自定义名字之后要显示的卷
    var display: [VolumeRecord] { SharedStore.display(snapshot: snapshot, settings: settings) }

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var sampling = false
    private var pending = false
    private var lastShown = ""

    private init() {
        snapshot = SharedStore.loadSnapshot()
        settings = SharedStore.loadSettings()
    }

    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification, NSWorkspace.didWakeNotification] {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // 刚挂上的网络卷要等一下才读得到容量
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.sample() }
            })
        }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
        timer?.tolerance = 1
        sample()
    }

    func sample() {
        if sampling { pending = true; return }
        sampling = true
        let previous = snapshot
        let screen = WallpaperBackdrop.Screen.current()
        let trusted = AXIsProcessTrusted()
        if trusted != axTrusted { axTrusted = trusted }
        DispatchQueue.global(qos: .utility).async {
            let next = VolumeReader.collect(previous: previous)
            let newBackdrop = screen.map { WallpaperBackdrop.refreshIfNeeded($0) } ?? false
            DispatchQueue.main.async {
                if newBackdrop {
                    self.backdropVersion += 1
                    WidgetCenter.shared.reloadAllTimelines()
                }
                self.apply(next)
                self.sampling = false
                if self.pending { self.pending = false; self.sample() }
            }
        }
    }

    private func apply(_ next: Snapshot) {
        var s = settings
        for v in next.volumes where !s.order.contains(v.id) { s.order.append(v.id) }
        if !s.configured {
            s.selected = next.volumes.filter(\.online).prefix(4).map(\.id)
            s.configured = !s.selected.isEmpty
        }
        snapshot = next
        if s != settings { settings = s }

        // 文件每次都写（带时间），小组件只在显示的字变了才刷新，省系统给的刷新额度
        SharedStore.saveSnapshot(next)
        let shown = next.volumes.map { "\($0.id)|\($0.online)|\(Fmt.bytes($0.available))|\(Fmt.bytes($0.total))|\($0.percentText)" }
            .joined(separator: "\n")
        if shown != lastShown {
            lastShown = shown
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: 设置里的操作

    func isSelected(_ id: String) -> Bool { settings.selected.contains(id) }

    func setSelected(_ id: String, _ on: Bool) {
        var s = settings
        s.selected.removeAll { $0 == id }
        if on { s.selected.append(id) }
        settings = s
    }

    func move(from: IndexSet, to: Int) {
        var s = settings
        s.order.move(fromOffsets: from, toOffset: to)
        settings = s
    }

    func rename(_ id: String, to name: String) {
        var s = settings
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        s.names[id] = trimmed.isEmpty ? nil : trimmed
        settings = s
    }

    /// 忘掉一个已经不在的卷
    func forget(_ id: String) {
        var snap = snapshot
        snap.volumes.removeAll { $0.id == id && !$0.online }
        snapshot = snap
        SharedStore.saveSnapshot(snap)
        var s = settings
        s.order.removeAll { $0 == id }
        s.selected.removeAll { $0 == id }
        s.names[id] = nil
        s.colors[id] = nil
        settings = s
    }

    /// 设置列表：按用户排的顺序列出所有见过的卷
    var known: [VolumeRecord] {
        let byID = Dictionary(snapshot.volumes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return settings.order.compactMap { id in
            guard var v = byID[id] else { return nil }
            if let custom = settings.names[id], !custom.isEmpty { v.name = custom }
            v.color = settings.colors[id] ?? settings.theme
            return v
        }
    }

    /// nil = 跟随主题色
    func setColor(_ id: String, _ name: String?) {
        var s = settings
        s.colors[id] = name
        settings = s
    }
}

/// 不碰界面的读取部分，在后台线程跑
enum VolumeReader {
    private struct Mount {
        var path: String
        var from: String
        var type: String
        var local: Bool
        var total: Int64
        var available: Int64
    }

    private static let lock = NSLock()
    /// 上次读取还卡着没返回的路径（NAS 断网时会卡很久），不再重复去读
    private static var stuck: Set<String> = []

    private static func string<T>(_ tuple: T) -> String {
        withUnsafePointer(to: tuple) {
            $0.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { String(cString: $0) }
        }
    }

    /// 用 MNT_NOWAIT 列出挂载点：只读内核里缓存的数据，网络卷断了也不会卡住
    private static func mounts() -> [Mount] {
        let count = getfsstat(nil, 0, MNT_NOWAIT)
        guard count > 0 else { return [] }
        let empty = statfs()
        var list = Array(repeating: empty, count: Int(count))
        let n = getfsstat(&list, Int32(MemoryLayout<statfs>.stride * list.count), MNT_NOWAIT)
        guard n > 0 else { return [] }
        var result: [Mount] = []
        for s in list.prefix(Int(n)) {
            let path = string(s.f_mntonname)
            let type = string(s.f_fstypename)
            let flags = Int32(bitPattern: s.f_flags)
            guard path == "/" || (path.hasPrefix("/Volumes/") && flags & MNT_DONTBROWSE == 0) else { continue }
            guard !["devfs", "autofs"].contains(type) else { continue }
            let block = Int64(s.f_bsize)
            result.append(Mount(path: path, from: string(s.f_mntfromname), type: type,
                                local: flags & MNT_LOCAL != 0,
                                total: Int64(s.f_blocks) * block, available: Int64(s.f_bavail) * block))
        }
        return result
    }

    /// 实时容量。可用空间优先取「重要用途可用」（和访达一致，含可清除空间）；exFAT、SMB 没有这个值，退回普通可用
    private static func capacity(_ path: String) -> (Int64, Int64)? {
        let url = URL(fileURLWithPath: path)
        if let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                                     .volumeAvailableCapacityForImportantUsageKey]),
           let total = v.volumeTotalCapacity, total > 0 {
            let important = v.volumeAvailableCapacityForImportantUsage ?? 0
            let plain = Int64(v.volumeAvailableCapacity ?? 0)
            return (Int64(total), important > 0 ? important : plain)
        }
        var s = statfs()
        guard statfs(path, &s) == 0, s.f_blocks > 0 else { return nil }
        return (Int64(s.f_blocks) * Int64(s.f_bsize), Int64(s.f_bavail) * Int64(s.f_bsize))
    }

    /// 最多等 4 秒。超时说明服务器没回应，按「未连接」处理
    private static func capacityWithTimeout(_ path: String) -> (Int64, Int64)? {
        lock.lock()
        let busy = stuck.contains(path)
        if !busy { stuck.insert(path) }
        lock.unlock()
        if busy { return nil }

        var result: (Int64, Int64)?
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            let r = capacity(path)
            lock.lock(); stuck.remove(path); lock.unlock()
            result = r
            done.signal()
        }
        return done.wait(timeout: .now() + 4) == .success ? result : nil
    }

    private static func identity(_ m: Mount) -> (id: String, name: String, kind: VolumeKind) {
        let url = URL(fileURLWithPath: m.path)
        if m.path == "/" {
            let name = (try? url.resourceValues(forKeys: [.volumeLocalizedNameKey]))?.volumeLocalizedName ?? "Macintosh HD"
            return ("system", name, .system)
        }
        if !m.local {
            // //用户@主机/共享 → 主机/共享。同一个共享挂了两次（名字带 -1）也算同一个
            var from = m.from
            if from.hasPrefix("//") { from.removeFirst(2) }
            if let at = from.firstIndex(of: "@") { from = String(from[from.index(after: at)...]) }
            let share = from.split(separator: "/").last.map(String.init) ?? url.lastPathComponent
            return ("net:" + from.lowercased(), share.removingPercentEncoding ?? share, .network)
        }
        let uuid = (try? url.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString
        let name = url.lastPathComponent
        return (uuid.map { "vol:" + $0 } ?? "name:" + name, name, .external)
    }

    static func collect(previous: Snapshot) -> Snapshot {
        let now = Date()
        var seen: [String: VolumeRecord] = [:]
        for m in mounts() {
            let who = identity(m)
            if seen[who.id]?.online == true { continue }
            let old = previous.volumes.first { $0.id == who.id }
            if let c = capacityWithTimeout(m.path) {
                seen[who.id] = VolumeRecord(id: who.id, name: who.name, path: m.path, kind: who.kind,
                                            total: c.0, available: c.1, online: true, updatedAt: now)
            } else if m.local, m.total > 0 {
                seen[who.id] = VolumeRecord(id: who.id, name: who.name, path: m.path, kind: who.kind,
                                            total: m.total, available: m.available, online: true, updatedAt: now)
            } else {
                // 挂着但没回应：保留上次的数，没有就用内核缓存的
                seen[who.id] = VolumeRecord(id: who.id, name: who.name, path: m.path, kind: who.kind,
                                            total: old?.total ?? m.total, available: old?.available ?? m.available,
                                            online: false, updatedAt: old?.updatedAt ?? now)
            }
        }
        var volumes: [VolumeRecord] = []
        for var old in previous.volumes {
            if let fresh = seen.removeValue(forKey: old.id) {
                volumes.append(fresh)
            } else {
                old.online = false
                volumes.append(old)
            }
        }
        volumes.append(contentsOf: seen.values.sorted { $0.path < $1.path })
        return Snapshot(volumes: volumes, updatedAt: now)
    }
}
