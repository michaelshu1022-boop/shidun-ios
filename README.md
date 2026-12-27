# 小石记

每天捡一块小石头。

「小石记」是一个纯离线的原生 iOS 每日手帐小应用：每天给你一句精修原创的简体中文小话，
在一张安静的手绘纸面上贴几张照片、随手涂两笔、写两句随感，借底部的横向手绘日历条随时翻回过往每一天。
界面走的是 Grug 手绘极简风：10 套高对比纸色（含薰衣草淡紫）、非拟人天然叠石形象与有机手描线条。

---

## 核心功能

1. **每日一句（精修 112 条）**
   重新打磨的 112 条日常手帐感原创简体中文短句（每字每标点 100% 被内置手写字库覆盖），
   按确定性日期全排列算法映射到每一天（主 App 与小组件共用），离线、跨天、改时区都不会错位。

2. **360–440pt 大创作舞台与清晰「涂鸦 | 摆图」切换 & 物理照片堆叠引擎**
   - **自适应大画布舞台与直觉双态切换**：主屏创作舞台随屏幕高度自适应伸展至 **360–440pt**，左下角提供极简手绘双态切换胶囊（**「涂鸦 | 摆图」**）：
     - **摆图态**：手指落照片直接拖拽、快滑断开堆叠并物理散落、靠近另一张照片时真实磁吸成叠，拖拽时自动锁住外层滚屏防抢占；轻点空白纸面即可带轻触觉切入涂鸦态。
     - **涂鸦态**：整张宽敞纸面直接落笔（PencilKit 换笔、撤销、清空），已贴照片柔和压平锁定在底层不挡笔，也支持随时补贴新照片并自动回切摆图态。
   - **物理照片堆叠（`PhotoStackView` / `JournalPhotoStore`）**：原生相册多选贴图，以微倾手绘拍立得边框与半透明和纸胶带（`SketchTape`）默认成叠；支持轻点翻叠、双指张开查看大图、快滑物理散落、自由拖拽捏持扭矩与橡皮筋边缘阻尼轻弹、真实磁吸成叠，布局坐标与分组通过 `PhotoCanvasPlacement` 自动持久化至本地 `layout.json`。

3. **16 种每日随机手绘图标与手绘日历体系**
   - **每日随机手绘图标（`GrugDailyDoodleKind` / `GrugDailyDoodleIcon`）**：内置篝火、叠石、石缝小芽、弯月、小太阳、软云朵、热茶杯、树叶、星芒、水波、小山丘、雨伞、纸风筝、暖烛火、飞鸟、野小花共 **16 枚**圆头单线手绘小图章，按确定性 16 日洗牌袋算法映射到每一天（相邻两天绝不重复），贯通底部横向手绘日历条、手绘全月历与桌面/锁屏双小组件。
   - **底部横向日历 Menu Bar 与手绘全月历（`GrugCalendarSheet`）**：当前选中日以标志性波浪手绘框（`SketchWavyCapsule`）居中呈现并一键做成分享卡片，右侧以「明天日出再见」收尾；点左下角「全部」展开 7 列手绘月历网格（全手绘数字 + 自然手写倾角），并收拢 10 套纸色快切、手绘状态栏开关、每日提醒与重温开头动画入口。

4. **定制三态应用图标、天然叠石与慢节奏动效**
   - **定制 1024×1024 浅色 / 深色 / 色调应用图标（iOS 18）**：承袭非拟人禅意叠石与暖白纸/暖墨/朱砂视觉基因，内置 `AppIcon.png`（浅色暖白纸）、`AppIcon-Dark.png`（暗洞深色）与 `AppIcon-Tinted.png`（纯中性灰度色调版），全系 1024×1024 高清绘制，自然适配 iOS 18 桌面外观。
   - **舒缓慢节奏动效**：天然禅意叠石（`Aliyi.swift`）、5 支手绘 Bodymovin Lottie 动效（`LottieAnimationView` 慢速防抖单调时钟）与多阶段入场的可涂鸦日出欢迎页（`GrugWelcomeView`）统一打磨为安静缓慢的手帐节奏，自动尊重系统「减弱动态效果」。

5. **无框随感与分享卡片**
   语录下方紧接无边框随感写作，自动离线保存；可将当日印成 4:5 竖版 `@3x` 手写分享卡片
   （11 套纸张主题，支持照片 + 涂鸦同台拼贴与随感），原生分享或存入相册。

6. **双小组件：「今日小石」（支持手帐照片）+「小石日历」**
   - **今日小石（`XiaoShiJiWidget`）**：基于 `AppIntentConfiguration` 支持 **6 种尺寸**
     （桌面 `.systemSmall` / `.systemMedium` / `.systemLarge` 与锁屏 `.accessoryRectangular` / `.accessoryCircular` / `.accessoryInline`），
     保留纯纸面、手写语录与极简落款，可独立换 10 套纸色并开关「展示当日涂鸦与照片」：
     - **桌面展示当日手帐照片**：主 App 贴图或调整照片顺序后，通过 `WidgetPhotoCache` 自动降采样（最长边 `≤ 480px`、`< 80KB`）同步至 App Group，并在桌面中号 / 大号小组件中以微倾手绘拍立得与半透明和纸胶带（`WidgetPolaroidPhoto`）直接呈现，与单色涂鸦智能拼贴组合，点按直达今日页（`xiaoshiji://today`）。
   - **小石日历（`XiaoShiJiCalendarWidget`）**：手绘风格桌面月历小组件，支持 **小 / 中 / 大 3 种桌面尺寸**
     与独立 10 套纸色，通过 App Group 共享索引以全手绘数字、双层手绘墨圈与每日随机手绘小图章一眼看清本月留痕，点按直达手绘月历（`xiaoshiji://calendar`）。

另外还内置可选的**每日提醒**：使用系统本地通知，在你设定的钟点（默认 08:30）轻响一声，
一次排好未来两周并在回到 App 时自动续排；权限被拒时会给出前往系统设置的快捷入口。

---

## 离线与数据

- **全部离线**：没有账号、没有网络请求、没有统计埋点。语录库是编译进包里的静态数据。
- **本地存储**：
  - SwiftData 存每一天的记录（随感、涂鸦数据、照片文件名列表）。
  - `Application Support/JournalPhotos` 本地磁盘目录存降采样后的手帐照片（配合 `NSCache` 内存缓存）与当日画布物理摆放布局（`layout.json`）。
  - `UserDefaults`（App Group 内）存偏好：10 套纸面外观、手绘状态栏开关、提醒开关与时间、画笔粗细等。
  - 提醒是本地通知（`UNUserNotificationCenter`），不经过任何服务器。
- **App Group**：主 App 与双小组件通过同一个 App Group 共享偏好、语录库、轻量化涂鸦缩略图、
  当日封面照片缓存（`WidgetPhotos/`）与 `JournalCalendarIndex` 月历索引，保证桌面与锁屏始终同步今天这一页与本月记录。

## 设计理念：Grug 手绘极简

- **一张纸（10 套纸色）**：纯色纸面加极细纸粒（`PaperBackground`），提供包含**薰衣草淡紫（`lavender`）**、暖白纸、暗洞、松林、晴空、薄荷、夜海、晨黄、暖陶与随系统共 **10 套**高对比纸色；点主屏右上角手绘涂黑圆点（`SketchScribbledDot`）即可一键展开切换。
- **强手绘融合字体与全手绘数字（`GrugHandSC`）**：内置基于 **小赖字体（Xiaolai-Regular）** 简体中文手写基底与 **Gaegu-Bold** 高瘦略歪手绘拉丁/数字深度融合构建的 `Resources/Fonts/GrugHandSC.ttf`（PostScript 名 `GrugHandSC-Regular`，**SIL Open Font License 1.1**，见 `Resources/Fonts/LICENSE-OFL.txt`），覆盖 9,984 码位（《通用规范汉字表》与 112 条精修语录 100% 命中 `cmap` 表）；经双 `Info.plist` 的 `UIAppFonts` 与 `GrugFont.registerIfNeeded()` 驱动，全仓严格禁用 `.monospacedDigit()` 防止 SwiftUI 数字静默退回系统字体，主 App、手绘状态栏时钟/电量、日历与双小组件 100% 统一强手绘质感并支持 Dynamic Type。
- **手绘动效双引擎（Lottie）**：内置 5 支单色手绘 Bodymovin JSON（`Resources/Lottie/grug_*.json`：非拟人叠石待机、多层次日出开屏、双层星芒、回环涂鸦引导、双环加载），由 `LottieAnimationView.swift` 驱动：
  - **默认零外部依赖**：纯 SwiftUI `TimelineView` + `Canvas` 内置 Bodymovin 矢量引擎，慢速播放丝滑防抖、离线即享动态纸墨换色，自动尊重「减弱动态效果」。
  - **可选原生 Lottie SDK**：如需切换官方渲染器，在 Xcode 中通过 *File → Add Package Dependencies…* 一键添加 `https://github.com/airbnb/lottie-spm` 并链接至 **XiaoShiJi** target（小组件保持轻量不接入），代码通过 `#if canImport(Lottie)` 自动切换为原生 `Lottie.LottieAnimationView`。
- **手绘状态栏与自定义控件**：顶部自绘极简手绘状态栏（`GrugStatusBar`：左侧手写实时时间、中央避让灵动岛/刘海、右侧手绘电量框），搭配全手绘开关/按压反馈/轻提示/中文朗读（`GrugControls`）与整页可涂鸦的手绘日出欢迎页（`GrugWelcomeView`）。
- **手描的线**：提供确定性随机种子的手绘形状家族（`SketchFrame`、`SketchUnderline`、`SketchWavyCapsule`、`SketchScribbledDot`、`SketchTape`），每次绘制稳定自然、不闪烁。
- **天然叠石**：非拟人禅意叠石替代人脸表情，安静陪在一旁，把整张纸留给你自己的照片、笔迹与短句。

手绘层与排版层（`Sources/Shared/Support/Theme.swift`、`GrugFont.swift`、`GrugIcons.swift`、`AppGroup.swift`）只用 SwiftUI / Foundation / CoreText，不引 PencilKit、SwiftData 或 UIKit。

---

## 目录结构

```
shidun-ios/
├─ XiaoShiJi.xcodeproj               可直接打开的 Xcode 工程（39 个 Swift 文件全量注册，显式链接 WidgetKit / SwiftUI / AppIntents）
├─ project.yml                       XcodeGen 工程描述（生成 XiaoShiJi.xcodeproj）
├─ README.md                         这一份
├─ PrivacyInfo.xcprivacy             隐私清单
├─ Sources/
│  ├─ Shared/                        主 App 与小组件按需共用
│  │  ├─ Content/                    精修 112 条语录库与每日映射（DailyWisdom / WisdomLibrary）
│  │  ├─ Data/                       SwiftData 模型与仓库、10 套纸色偏好（Preferences）
│  │  └─ Support/                    主题与手绘形状（Theme）、强手绘字体（GrugFont）、16 枚每日手绘图标（GrugIcons）、日期文案、App Group（含小组件照片路径与日历索引）
│  ├─ XiaoShiJi/                     主 App 的界面与逻辑
│  │  ├─ RootView.swift              单纸面主框架 + 深链路由 + 手绘状态栏
│  │  ├─ TodayScreen.swift           每日手帐主屏（360–440pt 大创作舞台、「涂鸦 | 摆图」切换、语录、随感、底部随机图标手绘日历条）
│  │  ├─ PhotoStackView.swift        物理照片堆叠引擎（快滑散落、自由拖拽轻弹、真实磁吸成叠、双指查看大图）
│  │  ├─ JournalPhotoStore.swift     手帐照片降采样磁盘存储、画布摆放持久化与小组件封面缓存（WidgetPhotoCache）
│  │  ├─ GrugCalendarSheet.swift     手绘全月日历（16 枚小图章 + 全手绘数字）与轻量化设置弹窗
│  │  ├─ GrugWelcomeView.swift       慢节奏多阶段入场的可涂鸦日出欢迎页
│  │  ├─ GrugStatusBar.swift         极简手绘状态栏（全手绘实时时间 + 手绘电池）
│  │  ├─ GrugControls.swift          手绘开关、按压反馈、轻提示与中文朗读
│  │  ├─ LottieAnimationView.swift   双引擎 Lottie 手绘动效视图（慢速平滑单调时钟）
│  │  ├─ Aliyi.swift                 非拟人天然禅意叠石（Canvas 手绘慢呼吸）
│  │  ├─ Doodle*.swift               PencilKit 涂鸦（墨水、画布、无边框透明画板）
│  │  ├─ ShareCard*.swift            分享卡片（渲染 + 弹窗，支持照片与涂鸦同台拼贴）
│  │  └─ Reminder*.swift             每日提醒（调度 + 设置）
│  └─ XiaoShiJiWidget/               双小组件（「今日小石」6 尺寸 + 手帐照片拍立得拼贴、「小石日历」3 尺寸，WidgetKit + AppIntents）
├─ Resources/
│  ├─ Assets.xcassets/               AppIcon（浅 / 深 / 色调 3 套 1024×1024 定制图标）与主 App 色彩资产
│  ├─ Fonts/                         GrugHandSC.ttf（小赖 + Gaegu 融合）与 SIL OFL 1.1 协议
│  ├─ Lottie/                        5 支 Bodymovin 手绘单色动效 JSON
│  └─ *.plist / WidgetAssets / lproj 双 Target Info.plist、小组件色彩资产与本地化
└─ Checks/verify.py                  静态自检脚本（语录、字库 cmap、AppIcon、Lottie、pbxproj/xcscheme、双小组件与全仓防回归红线）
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

1. **双 Target 同步修改 Bundle ID 与 Team（务必同步）**：
   - 选中 **XiaoShiJi** target → *Signing & Capabilities*：Team 选你的 Apple ID，将 Bundle Identifier 改为你自己的（例如 `com.yourname.xiaoshiji`）；
   - 选中 **XiaoShiJiWidget** target → *Signing & Capabilities*：选择**同一个 Team**，并把 Bundle Identifier **同步**改为 `<主AppID>.widget`（例如 `com.yourname.xiaoshiji.widget`）。
2. **App Groups 能力配置**：
   - 工程默认占位组名为 `group.com.example.xiaoshiji`（见 `Resources/XiaoShiJi.entitlements` 与 `Sources/Shared/Support/AppGroup.swift`）。
   - **付费 Apple Developer 账号**：在两个 Target 中同时勾选你自己的合法 App Group，并把 `Sources/Shared/Support/AppGroup.swift` 里的 `AppGroup.identifier` 改成同一组名，即可开启主 App ↔ 小组件的涂鸦、手帐照片与月历记录同步。
   - **个人免费 Apple ID（Personal Team）**：免费个人账号**不支持** `App Groups` capability。真机调试时，请在 **XiaoShiJi** 与 **XiaoShiJiWidget** 两个 Target 的 *Signing & Capabilities* 中**同时点 `-` 移除 `App Groups`**（代码已内置本地退化，桌面小组件仍会正常显示每日语录与手绘月历）。
3. （可选）如需使用官方 Lottie SDK：在 Xcode 中 *File → Add Package Dependencies…* 输入 `https://github.com/airbnb/lottie-spm`，仅勾选添加到 **XiaoShiJi** target 即可自动切换；不添加时默认使用内置纯 SwiftUI Bodymovin 引擎，零外部依赖即可直接编译运行。
4. 选一台 iPhone 模拟器或真机，Run（⌘R）。

### 真机桌面小组件配置与排障要点

如果安装到真机后长按桌面点「+」没搜到「小石记」小组件，请按以下 4 步逐一核对：

1. **检查双 Target 的 Bundle ID 与 Team 是否一致**：小组件的 Bundle ID 必须是主 App 的严格子前缀（`<主AppID>.widget`）且同属一个 Team；若只改了主 App 没改 `XiaoShiJiWidget`，系统 `installd` 会拒载 `.appex` 或跳过嵌入。
2. **检查个人免费 Apple ID 是否移除了 App Groups**：用免费 Personal Team 签名时，若两个 Target 仍保留着 `App Groups` capability，扩展签名会失败或无法随主 App 安装；在两个 Target 中都移除 `App Groups` 后重新 Clean Build（⇧⌘K）再 Run 即可。
3. **安装后先打开一次 App，或单独 Run 一次 `XiaoShiJiWidget` scheme**：
   - 首次装上后先点开一次「小石记」再退回桌面（主 App 启动及回前台都会主动调用 `WidgetCenter.shared.reloadAllTimelines()` 唤醒系统 `chronod` 索引）；
   - 如仍未立即刷新，可在 Xcode 顶部切换 Scheme 为 **`XiaoShiJiWidget`** 直接 Run 一次到真机，再回桌面长按点「+」搜 **「小石记」**，即可看到 **「今日小石」**（6 尺寸）与 **「小石日历」**（3 尺寸）。
4. **设备范围说明**：当前工程配置 `TARGETED_DEVICE_FAMILY = "1"`（仅面向 iPhone）；如需在 iPad 上原生安装测试，请在双 Target 的 Build Settings 中调整 `TARGETED_DEVICE_FAMILY`。

真机首次运行不弹窗要权限，只在你打开「每日提醒」开关时才向系统申请通知权限。

---

## 自检

```bash
python3 -B Checks/verify.py
```

它是**静态**检查，不编译、不跑 App：核对 112 条语录库与每日映射算法、
`GrugHandSC.ttf`（`GrugHandSC-Regular`）的 `cmap` 表 100% 字符覆盖与双 `Info.plist` 的 `UIAppFonts`、
`AppIcon.appiconset` 浅/深/色调 3 套 `1024×1024` 图标（浅/深无 Alpha）与 `Contents.json`、
5 支 Lottie Bodymovin JSON、双小组件（`XiaoShiJiWidget` + `XiaoShiJiCalendarWidget`）与照片同步链路（`widgetPhotoURL` / `WidgetPhotoCache` / `WidgetPolaroidPhoto`）、
`XiaoShiJiWidget-Info.plist` 显示名（`小石记`）与 `XiaoShiJi.xcscheme` 显式包含 `XiaoShiJiWidget.appex`、
16 枚每日随机手绘图标（`GrugDailyDoodleKind` / `GrugDailyDoodleIcon`）、照片物理布局（`PhotoCanvasPlacement`）、
`JournalCalendarIndex` 与 10 套纸色（含 `lavender`）、
`FallingPebblesView.swift` 彻底删除与零残留、
`project.pbxproj` 括号平衡/零悬空 UUID/显式框架链接/双 Target 归属及全仓 39 个 Swift 文件（主 App 35 + 小组件 13）100% 对齐、
全仓零 `.monospacedDigit(` 调用与零 SwiftUI `.frame(...)` 混用固定/弹性参数防错红线，以及所有 Swift 文件括号配平等。全过时最后会打印「全部通过。」，退出码为 0；有不通过的项目会逐条列出来。
