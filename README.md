# StatusBarNetSpeed

在 iOS 15 状态栏的信号柱下方显示实时网速（`0.0K/s` / `128.4K/s` / `1.2M/s`），主屏、锁屏、App 内都生效。

当前版本：**1.1.4**

## 功能

- 网速文字贴在信号柱下方，不重叠；信号柱可选缩小 + 上移，给文字腾空间
- 颜色每次布局重取，跟随状态栏前景色（浅色壁纸黑字、深色白字、App 内跟随各自导航栏）
- 默认只显示下行，可切「只上行」/「上下行」（格式 `12.3K|1.0K`）
- 每秒采样，`sysctl(NET_RT_IFLIST2)` 直接读网卡计数
- App 内同样显示（状态栏在 App 进程里绘制，需注入所有进程）
- 位置稳定：布局定稿后再计算（`dispatch_async` 下一轮 runloop），换场景不漂移
- 不闪：label 用固定尺寸子类（文字变化不触发父视图重排），信号柱在自己的 layoutSubviews 里同帧补 transform

## 安装

```
https://github.com/mycolor401/StatusBarNetSpeed/releases/download/latest/com.jdev.statusspeed_1.1.4-roothide_iphoneos-arm64e.deb
```

- `*-roothide_iphoneos-arm64e.deb` —— roothide / Dopamine 环境
- `*_iphoneos-arm64.deb` —— 标准 rootless（/var/jb）环境

## 设置

设置 ▸ Tweaks ▸ 网速

| 项目 | 默认 | 说明 |
|---|---|---|
| 启用网速显示 | 开 | 总开关 |
| 方向 | 只显示下行 | 下行 / 上行 / 上下行 |
| 缩放（信号柱） | 0.9 | 0.7~1.0，1.0 = 不动 |
| 上移（信号柱） | 2.5 | 0~6，把信号柱往上挪 |
| 字号 | 7.5 | 5~12 |
| 垂直偏移 | -1 | 文字相对信号柱底部的位置；调大会向上盖住信号柱 |

所有设置 1 秒内生效，不需要 respring。

## 实现要点

```text
进程：SpringBoard + 各 App（Filter: Mode = Any）
hook：_UIStatusBar -layoutSubviews → dispatch_async 到下一轮 runloop 再算位置
      _UIStatusBarCellularSignalView / WifiSignalView -layoutSubviews → 同帧补 transform
查找：递归找 _UIStatusBarCellularSignalView → _UIStatusBarWifiSignalView → 含 Signal 的视图
挂载：label 挂到 _UIStatusBar 上，水平居中于信号柱中心，垂直在柱下方
宽度：固定 46pt（文字长短不影响位置，避免左右跳）
颜色：从同一状态栏的字符串视图（时间/运营商/电量）取前景色
采样：sysctl(CTL_NET, PF_ROUTE, NET_RT_IFLIST2)，每秒一次，只统计非 lo0 接口
```

### iOS 15 状态栏结构（实测）

```text
UIStatusBar_Modern
  _UIStatusBar
    _UIStatusBarForegroundView
      _UIStatusBarCellularSignalView   ← 信号柱（真正的目标）
      _UIStatusBarWifiSignalView
      _UIStatusBarStringView
```

注意：`UIStatusBarSignalStrengthItemView` 在 iOS 15 里虽然还存在，但**已不被实例化**，hook 它不会有任何效果。

## 构建

```bash
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless ARCHS="arm64 arm64e"
```

CI 额外转出 roothide 布局的包（`Architecture: iphoneos-arm64e`、去 `/var/jb` 前缀），并自动清理 Release 里的旧版本资产。

## 验证过的场景

- 主屏 / 锁屏 / 设置 / 微信 / 推特：位置稳定，网速刷新时无闪动
- 浅色与深色状态栏：颜色自动跟随

## 已知限制

- `Mode = Any` 会让所有 App 都加载 dylib。若某个 App 闪退或检测越狱，用 **Choicy** 对本插件在该 App 里关闭
- 部分 App 隐藏状态栏（全屏视频、游戏）时不会有网速，属正常
- 动态岛、iPad 双卡状态栏未适配

## 版本记录

- **1.1.4** 修复网速刷新时信号柱轻微闪动（固定尺寸 label 子类 + 信号柱 layout 后同帧补 transform + 关闭隐式动画）
- **1.1.3** 位置改为布局定稿后计算（`dispatch_async` 下一轮），修复换场景时信号+网速整体上下偏移
- **1.1.2** 图标改为 @1x/@2x/@3x 三份（修尺寸过大）；固定宽度消除左右跳
- **1.1.1** 只在值变化时更新控件（流畅度）
- **1.1.0** 支持 App 内显示（Mode = Any）；修复长数字被截成 `...`；颜色每次布局重取
- **1.0.5** 信号柱可选缩放/上移（transform 实现）
- **1.0.4** 文字改为落在信号柱下方（默认偏移 -1）
- **1.0.3** hook 改到 `_UIStatusBar` 并定位 `_UIStatusBarCellularSignalView`；修复入口 plist 缺 `entry` 包裹
- **1.0.0~1.0.2** 初始版本（CI 起步：修 SDK 选择、GITHUB_TOKEN 权限、诊断）
