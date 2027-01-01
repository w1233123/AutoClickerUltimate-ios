# 自动点击器终极版 · iOS 移植版（未越狱）

把安卓版 `自动点击器终极版`（`/sdcard/1/自动点击器终极版.apk`，源码 `/sdcard/1/dsh/_ios_port_src/AutoClicker`，交接文档 `HANDOVER.md`）的全部功能搬到 iOS 16+ 原生 SwiftUI App。

## 功能对照（安卓 → iOS）

| 安卓功能 | iOS 实现 |
|---|---|
| 无障碍手势 8 种：点击/滑动/双击/长按/长按10秒/主页/返回/通知栏 | 模型 + 引擎 + 画布涟漪模拟 + XCTest 跨 App 驱动（`ScriptRunnerTests`）全部 8 种 |
| 悬浮条（白底 80% 不透明、最小化/展开、长按拖动） | `FloatingBar`：▽ ▶/‖ ＋ － ⚙ 👁 ⏱ ✕ + 状态文字，可拖动/最小化 |
| 悬浮标记（拖动定位，运行时不可触摸） | `CanvasLayer` 点位圆点，`allowsHitTesting(!running \|\| paused)`，拖动实时改坐标 |
| 长按标记弹点位设置面板（类型循环切换/次数/间隔/滑动时长/随机偏移/删除/点面板外关闭） | `OpPanel`（全屏遮罩点击关闭） |
| 存档 / 未保存存档 / 编辑 / 加载 / 运行 / 删除全部未保存存档 | `ArchiveView(showUnsaved:)` 双向一致 |
| 未保存存档页不显示「保存」「另存为」 | 同（`if !showUnsaved`） |
| 0 个操作不生成新的未保存存档 | `saveUnsaved()` 有 `totalStepCount == 0` 守卫 |
| 名字空/仍为「未保存」→「未命名存档」 | `saveCurrent()` 同 |
| 存档保存/加载恢复 runTimeEnabled、目标时刻、时间源 | `saveCurrent/doSaveAs` 写入，`load()` 恢复并 `targetEpochMs = 0` |
| 定时运行：时:分:秒.毫秒 + 4 个网络时间源 + 延迟修正（3 次取最小 RTT，RTT/2） | `TimeSource`（timeapi.io→苏宁回退 / 拼多多 / 淘宝 mtop / 京东 Date 头）+ `TimerSettingView` |
| 定时启用时点 ▶ 一律按设定时刻重新倒计时，不续用旧倒计时 | `RunEngine.onPlayPauseClicked()` 定时分支完全同构 |
| 倒计时暂停/继续不重置 | `toggleCountdownPause()` |
| 全局设置：次数 / 间隔 / 点击时长(ms) / 随机偏移量(px)，保存后覆盖所有操作；>500 压到 500、<10 提到 10；单独改动提示 | `GlobalSettingsView` + `AppState.overrideNotices` |
| 计数、间隔、随机偏移、暂停/恢复 | `RunEngine`（generation 代号防旧线程污染、暂停 30ms 轮询等待） |
| 锁屏自动暂停 | `scenePhase != .active` → `pauseScript()` |
| 无限循环规则：script.loop 或任一操作 count<=0 | 同 |
| 分组：折叠/展开、重命名、删除、repeatCount 循环 | `EditView` + `Group` |
| 点位超出当前屏幕提示 | `outOfScreenCount()` |
| 诊断日志 autoclicker.log | `Log`（Documents/自动点击器终极版/autoclicker.log，含毫秒时间戳） |
| 存档路径 `/sdcard/1/自动点击器终极版/` | iOS 沙盒：`Documents/自动点击器终极版/scripts.json`（开文件共享，可在「文件」App 里看；与安卓同 JSON 格式，可直接互拷） |

## iOS 侧无法照搬的部分（系统限制）

- 未越狱 iOS **不允许任何 App 往别的 App 注入触摸**（无 `TYPE_APPLICATION_OVERLAY` 等价物），所以：
  - App 内的「运行」用画布涟漪 + 日志 + 计数模拟，验证脚本逻辑；
  - 真实跨 App 点击走 `ExportView` 导出的 **XCUITest 驱动**（Mac + 数据线，`xcodebuild test`）；
  - 或 `ExportView` 导出的 **Safari 页面 JS**（快捷指令「在网页上运行 JavaScript」），点网页内的元素。
- 没有「后台服务保活/开机自启/闹钟广播」：iOS 只在 App 前台时运行引擎，切后台即暂停（与原版「锁屏暂停」一致）。

## 工程结构

```
AutoClickerUltimate/
├── project.yml                      XcodeGen 定义（App + UI 测试 target，iOS 16+）
├── AutoClicker/
│   ├── App.swift                    @main + RootView（画布/悬浮条/倒计时/面板/Sheet 路由）
│   ├── Models.swift                 Operation / Group / Script（与安卓 JSON 同 key）
│   ├── Store.swift                  存档读写 + 校验 + 日志（枚举 Store / Log）
│   ├── AppState.swift               全局状态 + 目标时刻计算 + 单点改动提示
│   ├── TimeSource.swift             4 个网络时间源 + 延迟修正
│   ├── RunEngine.swift              运行/暂停/停止/倒计时/分组循环/涟漪
│   ├── FloatingBar.swift            悬浮条、添加菜单、倒计时窗、点位画布、点位面板
│   ├── HomeView.swift               首页（开始/结束/编辑/存档/全局/定时/导出）
│   ├── EditView.swift               脚本编辑 + OpEditSheet
│   ├── ArchiveView.swift            存档页 / 未保存存档页
│   ├── GlobalSettingsView.swift     全局设置
│   ├── TimerSettingView.swift       设置运行时间（网络时间显示 + 预览）
│   └── ExportView.swift             base64 计划 + xcodebuild 命令 + Safari JS
└── AutoClickerUITests/
    └── ScriptRunnerTests.swift      跨 App XCUITest 执行器（8 种手势全支持）
```

## 构建

```
brew install xcodegen
cd AutoClickerUltimate
xcodegen generate
open AutoClicker.xcodeproj      # Signing 选自己的 Team，选 iPhone 运行
```

没有 xcodegen：Xcode 新建 iOS App（名 AutoClicker，SwiftUI，iOS 16）→ App target 拖入 `AutoClicker/*.swift`；新建 UI Testing Bundle（AutoClickerUITests），拖入 `AutoClickerUITests/ScriptRunnerTests.swift` 和 `AutoClicker/Models.swift`，并把 `TEST_TARGET_NAME` 设为 AutoClicker。

## 跨 App 运行（Mac + 数据线）

1. App 内点「导出 / 跨 App 运行」→「复制 xcodebuild 命令」。
2. 手机解锁、目标 App 已打开并停在要点的界面。
3. 在 Mac 上执行（`TEST_RUNNER_` 前缀的环境变量会进测试进程）：

```
xcodebuild test -project AutoClicker.xcodeproj -scheme AutoClicker \
  -destination 'platform=iOS,id=设备UDID' \
  -only-testing:AutoClickerUITests/ScriptRunnerTests/testRunPlan \
  TEST_RUNNER_TAP_PLAN_B64='<App 复制的 base64>' \
  TEST_RUNNER_TAP_SCRIPT='拼多多5' \
  TEST_RUNNER_TAP_TARGET=com.apple.springboard
```

可选：`TEST_RUNNER_TAP_SCREEN_W/H`（屏幕点尺寸）、`TEST_RUNNER_TAP_SECONDS`（默认 3600，0=不限）。

## 与安卓版互通

- 把安卓的 `scripts.json` 拷到 iOS「文件」App → 我的 iPhone → 自动点击器终极版 → 覆盖 `scripts.json`，即被 iOS 版读取（坐标是安卓像素，会触发「点位超出屏幕」提示，需要重新拖点位或用 `TEST_RUNNER_TAP_SCREEN_W/H` 指定安卓屏幕尺寸给 XCTest 用）。
- iOS 版写的 `scripts.json` 回拷到安卓 `/sdcard/1/自动点击器终极版/scripts.json` 也能读（多出的 `expanded` 键安卓忽略）。

## 没有 Mac（Windows）怎么装

1. 把本文件夹（含 `.github` 目录）推到 GitHub（公有/私有都行，Actions 免费额度足够）。
2. GitHub 仓库 → Actions → **Build unsigned IPA** → Run workflow。
3. 等约 5 分钟，在该次运行页面下载 artifact `AutoClicker-unsigned`（里面是 `AutoClicker-unsigned.ipa`）。
4. Windows 装 [Sideloadly](https://sideloadly.io)：连接 iPhone → 拖入 IPA → 填自己的 Apple ID → Start。
5. 手机：设置 → 通用 → VPN与设备管理 信任开发者证书；iOS 16+ 还需 设置 → 隐私与安全性 → 开发者模式 打开并重启。
6. 免费账号签名 7 天有效，到期用 Sideloadly 重新安装一次即可。

跨 App 的 XCUITest 驱动无法在 Windows 上运行（`xcodebuild test` 要 Mac 且真机 USB 连接）。无 Mac 时用：系统「切换控制」配方（零安装，可直接点别的 App）、Safari 快捷指令 JS（导出页复制 JS）、或借一台 Mac 跑一次第 5 节的命令。
