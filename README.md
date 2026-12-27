# 小石记

每天捡一块小石头。

「小石记」是一个纯离线的原生 iOS 小应用：一天给你一句原创的简体中文语录，
你可以把它收进石匣、随手涂两笔、写两句随感，隔些日子再回头看看。
界面走的是手绘草图风：暖白的纸、歪歪的手描边框、一块会有表情的小石头「阿砾」。

---

## 核心功能

1. **每日一句**
   按日期从语录库里取当天那一句（同一套映射在主 App 和桌面上都用），
   所以离线、跨天、改时区都不会错位。

2. **阿砾**
   一块会用 Canvas 画出来的小石头，有五张脸（心气、歇息、自洽、动手、得意），
   会自己眨眼、呼吸；点一下会有反应，说一句应景的话。

3. **石匣**
   把喜欢的句子收进来，按分类筛选、按关键字搜；同一个分类里还能按「慢看」来回翻。

4. **随感**
   每块石头都能写几句自己的话，自动存在本地。

5. **手绘涂鸦**
   用 PencilKit 在今日这一块上随手画、换笔、换暖色墨水、撤销重做、清空；
   画过的石头在石匣里带「已涂鸦」标记，点开还能接着改。

6. **分享卡片与 6 尺寸可换色小组件**
   把这一天印成一张 4:5 的竖版手写小卡片（10 套纸张主题，可带上涂鸦和随感），
   分享给朋友或存进相册；小组件基于 `AppIntentConfiguration` 支持 **6 种尺寸**
   （桌面 `.systemSmall` / `.systemMedium` / `.systemLarge` 大留白涂鸦组件，以及锁屏
   `.accessoryRectangular` / `.accessoryCircular` / `.accessoryInline`），
   每个小组件均可独立换纸色并开关当日涂鸦预览，点一下跳回今日页。

另外还有一个可选的**每日提醒**：用系统的本地通知，在你自己设的钟点（默认 08:30）
响一声；一次排好未来两周，回到 App 就自动重排。通知权限被拒时，设置页会说明原因并
给一个「去系统设置」的按钮。

---

## 离线与数据

- **全部离线**：没有账号、没有网络请求、没有统计埋点。语录库是编译进包里的静态数据。
- **本地存储**：
  - SwiftData 存每一块石头的记录（随感、涂鸦数据、收藏）。
  - `UserDefaults`（App Group 内）存偏好：纸面外观、提醒开关与时间、画笔粗细等。
  - 提醒是本地通知（`UNUserNotificationCenter`），不经过任何服务器。
- **App Group**：主 App 与小组件通过同一个 App Group 读同一份偏好、语录库与轻量化涂鸦缩略图，
  所以桌面上显示的就是今天这一句与今天的涂鸦。

## 设计理念：Grug 手绘极简

- **一张纸**：纯色纸面加极细纸粒（`PaperBackground`），提供 9 套高对比纸色（含松林、晴空、薄荷、夜海、晨黄、暖陶等）。
- **手写字体（Yozai-Medium-SC）**：内置基于 **Yozai Medium（悠哉字体 Medium）** 构建的简体常用字全覆盖子集 `Resources/Fonts/Yozai-Medium-SC.ttf`（**SIL Open Font License 1.1**，见 `Resources/Fonts/LICENSE-OFL.txt`），经双 `Info.plist` 的 `UIAppFonts` 与共享排版体系 `GrugFont.swift` 驱动，主 App、手绘状态栏与 6 尺寸小组件全量统一手写质感，并支持 Dynamic Type 与缺失安全回退。
- **手绘动效双引擎（Lottie）**：内置 5 支单色手绘 Bodymovin JSON（`Resources/Lottie/grug_*.json`：阿砾待机、日出开屏、收藏星芒、涂鸦引导、加载圆环），由 `LottieAnimationView.swift` 驱动：
  - **默认零外部依赖**：纯 SwiftUI `TimelineView` + `Canvas` 内置 Bodymovin 矢量引擎，离线即享 60fps 播放与动态纸墨换色，自动尊重「减弱动态效果」。
  - **可选原生 Lottie SDK**：如需切换官方渲染器，在 Xcode 中通过 *File → Add Package Dependencies…* 一键添加 `https://github.com/airbnb/lottie-spm` 并链接至 **XiaoShiJi** target（小组件保持轻量不接入），代码通过 `#if canImport(Lottie)` 自动切换为原生 `Lottie.LottieAnimationView`。
- **手绘状态栏与自定义控件**：顶部自绘极简手绘状态栏（`GrugStatusBar`：左侧手写实时时间、中央避让灵动岛/刘海、右侧手绘电量框），搭配全手绘开关/按压反馈/轻提示/中文朗读（`GrugControls`）与整页可涂鸦的手绘日出欢迎页（`GrugWelcomeView`）。
- **手描的线**：卡片、按钮、输入框的边框都是抖动的（`SketchFrame` / `SketchBorder`），
  下划线是手划的一道（`SketchUnderline`），每处用一个固定的随机种子，
  所以它「看着歪」，但每次画出来都一样，不会闪。
- **一块石头**：所有情绪都由阿砾来承担，界面其他地方尽量少说话。

手绘层与排版层（`Sources/Shared/Support/Theme.swift`、`GrugFont.swift`、`GrugIcons.swift`）只用 SwiftUI，不引 PencilKit、SwiftData 或 UIKit。

---

## 目录结构

```
shidun-ios/
├─ XiaoShiJi.xcodeproj               可直接打开的 Xcode 工程
├─ project.yml                       XcodeGen 工程描述（生成 XiaoShiJi.xcodeproj）
├─ README.md                         这一份
├─ PrivacyInfo.xcprivacy             隐私清单
├─ Sources/
│  ├─ Shared/                        主 App 与小组件按需共用
│  │  ├─ Content/                    语录库、每日映射（DailyWisdom / WisdomLibrary）
│  │  ├─ Data/                       SwiftData 模型与仓库、偏好（Preferences）
│  │  └─ Support/                    主题与手绘层（Theme）、手写字体（GrugFont）、手绘图标（GrugIcons）、日期文案、App Group
│  ├─ XiaoShiJi/                     主 App 的界面与逻辑
│  │  ├─ RootView.swift              主框架 + 手绘状态栏与底栏
│  │  ├─ GrugWelcomeView.swift       可即时手绘的日出欢迎页
│  │  ├─ GrugStatusBar.swift         极简手绘状态栏（实时时间 + 手绘电池）
│  │  ├─ GrugControls.swift          手绘开关、按压反馈、轻提示与中文朗读
│  │  ├─ LottieAnimationView.swift   双引擎 Lottie 手绘动效视图
│  │  ├─ TodayScreen.swift           今日页（阿砾、涂鸦、随感、分享、提醒入口）
│  │  ├─ ShelfScreen.swift           石匣（筛选、搜索、列表）
│  │  ├─ StoneDetailView.swift       石匣里某一块石头
│  │  ├─ Aliyi.swift                 吉祥物阿砾（Canvas 手绘）
│  │  ├─ Doodle*.swift               PencilKit 涂鸦（墨水、画布、画板）
│  │  ├─ ShareCard*.swift            分享卡片（渲染 + 弹窗）
│  │  └─ Reminder*.swift             每日提醒（调度 + 设置）
│  └─ XiaoShiJiWidget/               6 尺寸桌面与锁屏小组件（WidgetKit + AppIntents）
├─ Resources/
│  ├─ Fonts/                         Yozai-Medium-SC.ttf 与 SIL OFL 1.1 协议
│  ├─ Lottie/                        5 支 Bodymovin 手绘单色动效 JSON
│  └─ *.plist / Assets / zh-Hans     双 Target Info.plist、色彩资产与本地化
└─ Checks/verify.py                  静态自检脚本（不编译，查语录、资产、pbxproj 与小组件一致性）
```

---

## 在 Xcode 里本地编译

前置：macOS、Xcode 15.4 或更新（已内含 `XiaoShiJi.xcodeproj`，也可按需用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 从 `project.yml` 重新生成）。

```bash
open XiaoShiJi.xcodeproj
# 如修改了 project.yml，再执行：
# brew install xcodegen && xcodegen generate && open XiaoShiJi.xcodeproj
```

在 Xcode 里：

1. 选中 **XiaoShiJi** 这个 target，进 *Signing & Capabilities*：
   - Team 选你自己的 Apple ID；
   - 把 Bundle Identifier 改成你自己的（例如 `com.yourname.xiaoshiji`）；
   - `XiaoShiJiWidget` target 也要改成同一个前缀（`com.yourname.xiaoshiji.widget`）。
2. **App Group**：两个 target 都要有 *App Groups* 这个能力，并且用同一个组名。
   现在 `project.yml` 与 `Sources/Shared/Support/AppGroup.swift` 里写的是
   `group.com.example.xiaoshiji` —— 真机签名时换成你自己的（免费 Personal Team 调试时可临时在两处移除 App Group 能力，代码已内置本地退化）。
3. （可选）如需使用官方 Lottie SDK：在 Xcode 中 *File → Add Package Dependencies…* 输入 `https://github.com/airbnb/lottie-spm`，仅勾选添加到 **XiaoShiJi** target 即可自动切换；不添加时默认使用内置纯 SwiftUI Bodymovin 引擎，零外部依赖即可直接编译运行。
4. 选一台模拟器或真机，Run（⌘R）。
5. 想加桌面/锁屏小组件：长按桌面或锁屏 → 加号 → 搜「小石记」（支持小号、中号、大号涂鸦组件与锁屏矩形/圆形/内联共 6 种尺寸；长按小组件选「编辑小组件」可独立换纸色与开关涂鸦）。

真机首次运行不弹窗要权限，只在你打开「每日提醒」开关时才向系统申请通知权限。

---

## 自检

```bash
python3 -B Checks/verify.py
```

它是**静态**检查，不编译、不跑 App：核对语录库与每日映射算法、手写字体与双 `Info.plist` 的 `UIAppFonts`、
5 支 Lottie Bodymovin JSON、6 尺寸小组件与 `AppIntentConfiguration`、
`project.pbxproj` 括号平衡/零悬空 UUID/双 Target 归属及磁盘 Swift 文件 100% 对齐、
所有 Swift 文件括号配平等。全过时最后会打印「全部通过。」，退出码为 0；有不通过的项目会逐条列出来。
