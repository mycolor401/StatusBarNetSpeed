# StatusBarNetSpeed

在 iOS 15 状态栏显示实时网速（`0.0K/s` / `128.4K/s` / `1.2M/s`），默认贴在信号柱下方，信号柱会轻微缩小上移给它腾位置。主屏、锁屏、App 内都生效。

当前版本：**1.1.8**

## 功能

- **位置**：默认自动跟随信号柱（水平居中、垂直在柱下方）；也可以填绝对坐标放到状态栏任意位置
- **颜色自取**：从同一状态栏的时间/运营商/电量文字取前景色，浅底黑字、深底白字；取不到时用上次成功颜色，不会突然变白
- **阴影自适应**：只有白字（深底）才加阴影，浅底黑字去掉阴影避免发糊
- **显示内容**：默认只下行，可切「只上行」/「上下行」（格式 `12.3K|1.0K`）
- **App 内显示**：`Filter: Mode = Any`，SpringBoard 与各 App 进程都注入
- **控制中心 / 通知中心不显示**：识别到对应上下文就隐藏，退出后 0.25 秒内恢复
- **稳定**：布局定稿后再算位置，换场景不漂移；文字变化不触发父视图重排，信号柱不闪

## 安装

```
https://github.com/mycolor401/StatusBarNetSpeed/releases/download/latest/com.jdev.statusspeed_1.1.8-roothide_iphoneos-arm64e.deb
```

- `*-roothide_iphoneos-arm64e.deb`：roothide / Dopamine 环境
- `*_iphoneos-arm64.deb`：标准 rootless（/var/jb）环境

装完 **respring**。

## 设置

设置 ▸ Tweaks ▸ 网速

| 分组 | 项目 | 默认 | 说明 |
|---|---|---|---|
| 网速显示 | 启用网速显示 | 开 | 总开关 |
| 显示内容 | 方向 | 只显示下行 | 下行 / 上行 / 上下行 |
| 位置 | 水平位置 | -1 | -1 = 自动居中于信号柱；0~430 = 绝对坐标（相对状态栏左边缘） |
| 位置 | 垂直位置 | -1 | -1 = 自动（信号柱下方）；0~60 = 绝对坐标（相对状态栏顶边） |
| 信号图标 | 缩放 | 0.9 | 0.7~1.0，1.0 = 不动 |
| 信号图标 | 上移 | 2.5 | 0~6，把信号柱往上挪 |
| 网速文字 | 字号 | 7.5 | 5~12（字重在字号小时差异不明显，可调大字再看） |
| 网速文字 | 字重 | 半粗 | 细 / 常规 / 中粗 / 半粗 / 粗 |
| 网速文字 | 垂直偏移 | -1 | 仅「自动位置」下生效；调大会向上盖住信号柱 |

所有设置 1 秒内生效，不需要 respring。

## 实现要点

```text
进程：SpringBoard + 各 App（Filter: Mode = Any）
hook：_UIStatusBar -layoutSubviews → dispatch_async 下一轮 runloop 再算位置
      _UIStatusBarCellularSignalView / WifiSignalView -layoutSubviews → 同帧补 transform
查找：递归找 _UIStatusBarCellularSignalView → WifiSignalView → 含 Signal 的视图
挂载：label 挂到 _UIStatusBar 上（避免被 _UIStatusBarForegroundView 裁剪）
宽度：固定 46pt 的自定义 UILabel 子类（文字变化不改变 intrinsicContentSize，父视图不重排）
定位：posX/posY >= 0 用绝对坐标，否则跟随信号柱
颜色：状态栏字符串视图前景色 → 缓存 → 白色兜底（不用 tintColor，那是系统默认着色会变蓝）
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

由 GitHub Actions 在 macOS runner 构建（Xcode 的 clang/ld64 才能产出正确的 arm64e）：

```bash
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless ARCHS="arm64 arm64e"
```

CI 额外转出 roothide 布局的包（`Architecture: iphoneos-arm64e`、去 `/var/jb` 前缀），并自动清理 Release 里的旧版本资产。

## 验证过的场景

- 主屏 / 锁屏 / 设置 / 微信 / 推特：位置稳定、无闪动
- 浅色与深色状态栏：颜色自动跟随，浅底不发糊
- 控制中心 / 通知中心：不显示，关闭后快速恢复

## 已知限制

- `Mode = Any` 会让所有 App 加载 dylib，个别游戏/银行若检测越狱可能异常，用 **Choicy** 对本插件在该 App 关闭
- 全屏视频、游戏隐藏状态栏时不会有网速
- 动态岛、iPad 双卡状态栏未适配

## 版本记录

- **1.1.8** 新增自由定位（水平/垂直位置，-1 = 自动跟随信号柱）；字重取值兼容数字索引
- **1.1.7** 新增字重设置；控制中心关闭后 0.25 秒内恢复显示
- **1.1.6** 去掉 tintColor 取色（会变蓝）；控制中心 / 通知中心不显示
- **1.1.5** 取色加缓存兜底；脱离窗口的 label 自动隐藏；阴影按亮度开关
- **1.1.4** 修复网速刷新时信号柱轻微闪动（固定尺寸 label 子类 + 同帧补 transform）
- **1.1.3** 位置改为布局定稿后计算，修复换场景时整体上下偏移
- **1.1.2** 图标 @1x/@2x/@3x 三份；固定宽度消除左右跳
- **1.1.1** 只在值变化时更新控件
- **1.1.0** 支持 App 内显示；修复长数字被截成 `...`
- **1.0.5** 信号柱可缩放/上移
- **1.0.4** 文字落在信号柱下方
- **1.0.3** hook 改到 `_UIStatusBar` + `_UIStatusBarCellularSignalView`；修复 entry.plist 缺 `entry` 包裹
- **1.0.0~1.0.2** 初始版本