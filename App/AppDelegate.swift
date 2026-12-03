import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var menuBar: MenuBarController?
    private static let showNote = Notification.Name("com.denis.spaceglance.show")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        let background = args.contains("--background")

        // 自测：把各种样式 / 尺寸 / 亮暗渲染成图片
        if let i = args.firstIndex(of: "--showcase"), i + 1 < args.count {
            PreviewRenderer.showcase(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }
        if let i = args.firstIndex(of: "--render"), i + 1 < args.count {
            PreviewRenderer.render(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }

        // 已经有一份在跑（比如登录时后台启动的）：让它弹出设置，自己退出
        let me = NSRunningApplication.current
        func others() -> [NSRunningApplication] {
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
                .filter { $0.processIdentifier != me.processIdentifier && !$0.isTerminated }
        }
        // 另一份可能只是 `--render` 自测或正在退出的旧进程：等 2 秒再确认一次，对方还在才让位
        // （2026-12-02 安装后马上跑 --render，新启动的这份看到它就退出了，菜单栏图标消失）
        if !others().isEmpty {
            RunLoop.current.run(until: Date().addingTimeInterval(2))
        }
        if !others().isEmpty {
            if !background {
                DistributedNotificationCenter.default().postNotificationName(Self.showNote, object: nil, deliverImmediately: true)
            }
            exit(0)
        }

        NSApp.mainMenu = MainMenu.build(target: self)
        DistributedNotificationCenter.default().addObserver(forName: Self.showNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.showSettings() }
        }

        Sampler.shared.start()
        menuBar = MenuBarController(sampler: .shared, openSettings: { [weak self] in self?.showSettings() })
        LoginItem.enableOnFirstRun()
        if !background { showSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    /// 点小组件会打开 spaceglance://
    func application(_ application: NSApplication, open urls: [URL]) {
        showSettings()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func showSettings() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 640),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = String(localized: "存储一览")
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentViewController = NSHostingController(rootView: SettingsView().environmentObject(Sampler.shared))
            w.center()
            w.setFrameAutosaveName("SettingsWindow")
            window = w
        }
        // 第一次打开设置时请一次辅助功能权限（透明底要读小组件位置）
        if !AXIsProcessTrusted(), !UserDefaults.standard.bool(forKey: "axPrompted") {
            UserDefaults.standard.set(true, forKey: "axPrompted")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Sampler.shared.requestAccessibility() }
        }
        // 窗口开着时才有 Dock 图标
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

enum MainMenu {
    static func build(target: AppDelegate) -> NSMenu {
        let main = NSMenu()
        let name = String(localized: "存储一览")

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: String(localized: "关于\(name)"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = appMenu.addItem(withTitle: String(localized: "设置…"), action: #selector(AppDelegate.showSettings), keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "隐藏\(name)"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: String(localized: "退出\(name)"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        // 重命名输入框要用到的剪切 / 拷贝 / 粘贴
        let editItem = NSMenuItem()
        let edit = NSMenu(title: String(localized: "编辑"))
        edit.addItem(withTitle: String(localized: "撤销"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "剪切"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "拷贝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "粘贴"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "全选"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: String(localized: "窗口"))
        windowMenu.addItem(withTitle: String(localized: "关闭"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: String(localized: "最小化"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu
        return main
    }
}
