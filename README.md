# StatusBarNetSpeed

在 iOS 15 状态栏的信号图标下方显示实时网速（`0.0K/s` / `128.4K/s` / `1.2M/s`）。

## 实现

- 目标进程：SpringBoard（`Filter: Bundles = com.apple.springboard`）
- hook：`UIStatusBarSignalStrengthItemView -layoutSubviews`
- label 挂到 `_UIStatusBar` 根视图，水平居中于信号图标、垂直压在图标下沿
- 颜色从同一状态栏的字符串视图（时间/运营商/电量）取前景色，深浅壁纸自动适配
- 数据源：`sysctl(CTL_NET, PF_ROUTE, NET_RT_IFLIST2)`，1 秒采样，默认只统计下行
- 设置面板：启用、方向（下行/上行/上下行）、字号、向下偏移

## 构建

本仓库用 GitHub Actions 构建（macOS runner 的 Xcode 工具链能正确产出 arm64e）：

```bash
# 本地（macOS / Linux + theos toolchain）
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless ARCHS="arm64 arm64e"
```

CI 会额外产出一个 roothide 布局的包（Architecture: iphoneos-arm64e，去掉 /var/jb 前缀），供 roothide + Dopamine 环境直接安装。

## 产物

Release `latest` 下两张包：

- `com.jdev.statusspeed_<ver>_iphoneos-arm64.deb` —— rootless
- `com.jdev.statusspeed_<ver>-roothide_iphoneos-arm64e.deb` —— roothide（本机用这个）

## 注意

- 纯 arm64 的 dylib 在 roothide 的 arm64e SpringBoard 里会被 ElleKit 跳过，必须带 arm64e slice
- 状态栏在 App 内由各 App 进程绘制，本插件只注入 SpringBoard；要 App 内也显示需改 Filter 为 `Mode = Any`
- 原手机端编译（clang-14/ld64-609）产出的 arm64e 二进制会在 `%ctor` 崩溃，故改走 CI
