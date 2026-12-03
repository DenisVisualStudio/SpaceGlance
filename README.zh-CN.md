<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="存储一览图标">
</p>

<h1 align="center">存储一览 SpaceGlance</h1>

<p align="center">
  <b>在桌面和菜单栏随时看到每块盘还剩多少空间：本机、外接硬盘、NAS 都在。</b><br>
  原生 WidgetKit 小组件，几秒刷新一次，快满之前先变色提醒。
</p>

<p align="center">
  <a href="https://github.com/DenisVisualStudio/SpaceGlance/releases/latest"><img src="https://img.shields.io/github/v/release/DenisVisualStudio/SpaceGlance?label=%E4%B8%8B%E8%BD%BD&color=0a84ff" alt="下载"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/%E4%BB%B7%E6%A0%BC-%E5%85%8D%E8%B4%B9-brightgreen" alt="免费">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/DenisVisualStudio/SpaceGlance" alt="MIT 许可"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · 简体中文
</p>

<p align="center">
  <img src="docs/images/hero-dark.png" alt="存储一览的桌面小组件和菜单栏（深色）">
</p>

## 为什么做它

拍视频、修照片、用 NAS 的人，硬盘空间总是悄悄用完，而且往往是在导入素材或导出成片的半路上。访达只有你去看的时候才告诉你。

存储一览把这些数字一直摆在眼前：桌面上是 iPhone 那样的小组件，菜单栏里是小条或小圆环。剩余空间不到 30% 变**橙色**，不到 20% 变**红色**，不管你给这块盘选的是什么颜色。

## 功能

- **桌面小组件**：小、中、大、特大四种尺寸，每种都有**圆环**、**条状**（像苹果自带小组件那样的紧凑列表）、**数字**三种样式。
- **你用的每一块盘**：Macintosh HD、外接硬盘（T7、SSD、SD 卡……）、网络共享（SMB / NAS）。自己选显示哪些、按什么顺序。
- **断开也不消失**：拔掉的硬盘、连不上的 NAS 显示「未连接」，同时保留上次的数字。
- **实时**：每 5 秒采样一次，插拔、唤醒时立刻更新。拷几个 GB，几秒内小组件就跟着变。
- **菜单栏模块**，四种样式：圆环、紧凑条、详细条（盘名 + 数字 + 进度条）、数字，都带具体数字（`182.0G`、`3.1T`）。条的长度、未用部分的亮度都能用滑块调。
- **颜色自己定**：一个主题色，或者每块盘单独选色。警示色永远优先。
- **亮色、暗色**都专门设计过，小组件背景浓淡可调。
- **安静**：不弹通知、不提醒，不联网、不收集数据、不用注册。
- **8 种语言**：简体中文、繁體中文、English、日本語、한국어、Deutsch、Français、Español。
- **免费开源**（MIT）。

<p align="center">
  <img src="docs/images/menubar-dark.png" width="484" alt="四种菜单栏样式">
</p>

## 安装

1. 从[最新版本](https://github.com/DenisVisualStudio/SpaceGlance/releases/latest)下载 `SpaceGlance.dmg`，已用 Developer ID 签名并经过苹果公证。
2. 打开后把 **SpaceGlance** 拖进「应用程序」，运行一次。以后它会开机自动启动，常驻菜单栏。
3. 在桌面上点右键 ›「编辑小组件…」，搜索 **SpaceGlance**，选喜欢的尺寸添加。

也可以用 [Homebrew](https://brew.sh) 安装：

```bash
brew tap DenisVisualStudio/tap && brew trust DenisVisualStudio/tap
brew install --cask spaceglance
```

需要 macOS 14 Sonoma 或更新版本。

> **提示：** 桌面不在前台时，macOS 会把桌面小组件淡化成单色。想一直看到颜色，把
>「系统设置 › 桌面与程序坞 › 小组件 › 淡化桌面上的小组件」设为**永不**。

<p align="center">
  <img src="docs/images/hero-light.png" alt="存储一览的桌面小组件和菜单栏（浅色）">
</p>

## 原理

- **为什么要一个宿主 App？** 小组件扩展运行在沙盒里，读不到 `/Volumes`。由一个菜单栏小程序读取容量（`URLResourceValues`，退回 `statfs`），写进 App Group 容器，小组件只读这个文件。
- **NAS 睡着也不会卡住**：用 `getfsstat(MNT_NOWAIT)` 只读内核缓存来列挂载点，每次读容量最多等 4 秒。没回应的共享显示「未连接」并保留上次的数字。
- **可用空间和访达一致**：支持的卷用 `volumeAvailableCapacityForImportantUsage`（包含可清除空间）。
- **省 WidgetKit 的刷新额度**：只有显示的文字真的变了才刷新时间线。
- **菜单栏**：在状态栏按钮自己的外观下画成彩色位图，亮暗菜单栏都清楚；内容不变就不重画。

## 从源码编译

```bash
brew install xcodegen
git clone https://github.com/DenisVisualStudio/SpaceGlance.git
cd SpaceGlance
python3 scripts/i18n/build_catalog.py
xcodegen generate
open SpaceGlance.xcodeproj
```

小组件通过 App Group 和主程序共享数据，所以必须用真实的 Apple 开发者团队签名。编译前把团队号 `D53PZCN22U` 换成你自己的：`project.yml` 里的 `DEVELOPMENT_TEAM`、两个 `.entitlements` 文件、`Shared/Model.swift` 里的 `AppGroup.id`；再把 `com.denis` 换成你自己的 Bundle ID 前缀。

## 关于

作者是多伦多的一名独立设计师、摄影师。长时间导素材时要同时盯着 MacBook、T7 移动硬盘和 NAS 的空间，就做了这个小工具。代码主要由 AI（Claude）编写，在真机上测试和打磨。

欢迎提 Issue 和 PR。如果它对你有用，点个 ⭐ 能让更多人看到。
