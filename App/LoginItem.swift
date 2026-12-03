import Foundation
import ServiceManagement

/// 登录时在后台启动（带 --background，不弹设置窗口）。
/// 用 LaunchAgent 而不是 SMAppService.mainApp：后者分不清是开机启动还是用户双击。
enum LoginItem {
    private static let service = SMAppService.agent(plistName: "com.denis.spaceglance.agent.plist")

    static var isOn: Bool { service.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            NSLog("LoginItem: \(error.localizedDescription)")
        }
    }

    /// 第一次运行默认打开：App 不在后台跑，小组件的数字就不会更新
    static func enableOnFirstRun() {
        let key = "loginItemInitialized"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        set(true)
    }
}
