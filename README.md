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

2. **堆积照片墙与即地手绘涂鸦**
   - **堆积照片墙（`PhotoStackView`）**：上半屏无边框创作舞台支持原生相册多选贴图，以微倾手绘拍立得边框
     与半透明和纸胶带（`SketchTape`）错落堆叠；轻点或左右滑动可翻切底层照片，自动降采样并缓存于本地磁盘（`JournalPhotoStore`）。
   - **手绘涂鸦（PencilKit）**：同一张纸上随时落笔涂鸦、换笔与暖色墨水、顶栏快捷撤销，与照片墙轻盈切换互不遮挡。

3. **底部 Grug 横向手绘日历条与手绘月历**
   - **底部横向日历 Menu Bar**：过往日期以手绘小篝火（`GrugIcon(.campfire)`）与内容墨点标记留痕，
     当前选中日以标志性波浪手绘框（`SketchWavyCapsule`）居中呈现并一键做成分享卡片，右侧以「明天日出再见」收尾。
   - **手绘全月日历（`GrugCalendarSheet`）**：点左下角「全部」展开 7 列手绘月历网格，随时回看或补记任意已到日期，
     并收拢 10 套纸色快切、手绘状态栏开关、每日提醒与重温开头动画入口。

4. **非拟人天然叠石与升级手绘动效**
   彻底告别拟人五官，重设为极简温润的天然禅意叠石形象（`Aliyi.swift` 与 `grug_buddy_idle.json`），
   配合全面升级的 5 支手绘 Bodymovin Lottie 动效与多阶段入场的可涂鸦日出欢迎页（`GrugWelcomeView`）。

5. **无框随感与分享卡片**
   语录下方紧接无边框随感写作，自动离线保存；可将当日印成 4:5 竖版 `@3x` 手写分享卡片
   （11 套纸张主题，支持同时带上今日主照片、手绘涂鸦与随感），原生分享或存入相册。

6. **双小组件：「今日小石」+「小石日历」**
   - **今日小石（`XiaoShiJiWidget`）**：基于 `AppIntentConfiguration` 支持 **6 种尺寸**
     （桌面 `.systemSmall` / `.systemMedium` / `.systemLarge` 与锁屏 `.accessoryRectangular` / `.accessoryCircular` / `.accessoryInline`），
     移除冗余分类标签，保留纯纸面、手写语录、单色涂鸦/叠石与极简落款，可独立换 10 套纸色并开关涂鸦预览，点按直达今日页（`xiaoshiji://today`）。
   - **小石日历（`XiaoShiJiCalendarWidget`）**：新增手绘风格桌面月历小组件，支持 **小 / 中 / 大 3 种桌面尺寸**
     与独立 10 套纸色，通过 App Group 共享索引以手绘墨圈与笔迹/照片小标一眼看清本月留痕，点按直达手绘月历（`xiaoshiji://calendar`）。

另外还内置可选的**每日提醒**：使用系统本地通知，在你设定的钟点（默认 08:30）轻响一声，
一次排好未来两周并在回到 App 时自动续排；权限被拒时会给出前往系统设置的快捷入口。

---

## 离线与数据

- **全部离线**：没有账号、没有网络请求、没有统计埋点。语录库是编译进包里的静态数据。
- **本地存储**：
  - SwiftData 存每一天的记录（随感、涂鸦数据、照片文件名列表）。
  - `Application Support/JournalPhotos` 本地磁盘目录存降采样后的手帐照片（配合 `NSCache` 内存缓存）。
  - `UserDefaults`（App Group 内）存偏好：10 套纸面外观、手绘状态栏开关、提醒开关与时间、画笔粗细等。
  - 提醒是本地通知（`UNUserNotificationCenter`），不经过任何服务器。
- **App Group**：主 App 与双小组件通过同一个 App Group 共享偏好、语录库、轻量化涂鸦缩略图与
  `JournalCalendarIndex` 月历索引，保证桌面与锁屏始终同步今天这一页与本月记录。

## 设计理念：Grug 手绘极简

- **一张纸（10 套纸色）**：纯色纸面加极细纸粒（`PaperBackground`），提供包含**薰衣草淡紫（`lavender`）**、暖白纸、暗洞、松林、晴空、薄荷、夜海、晨黄、暖陶与随系统共 **10 套**高对比纸色；点主屏右上角手绘涂黑圆点（`SketchScribbledDot`）即可一键展开切换。
- **手写字体（Yozai-Medium-SC）**：内置基于 **Yozai Medium（悠哉字体 Medium）** 构建的简体常用字全覆盖子集 `Resources/Fonts/Yozai-Medium-SC.ttf`（**SIL Open Font License 1.1**，见 `Resources/Fonts/LICENSE-OFL.txt`），112 条精修语录的每个汉字与标点 100% 命中字体 `cmap` 表，经双 `Info.plist` 的 `UIAppFonts` 与共享排版体系 `GrugFont.swift` 驱动，主 App、手绘状态栏与双小组件全量统一手写质感，并支持 Dynamic Type。
- **手绘动效双引擎（Lottie）**：内置 5 支单色手绘 Bodymovin JSON（`Resources/Lottie/grug_*.json`：非拟人叠石待机、多层次日出开屏、双层星芒、回环涂鸦引导、双环加载），由 `LottieAnimationView.swift` 驱动：
  - **默认零外部依赖**：纯 SwiftUI `TimelineView` + `Canvas` 内置 Bodymovin 矢量引擎，离线即享 60fps 播放与动态纸墨换色，自动尊重「减弱动态效果」。
  - **可选原生 Lottie SDK**：如需切换官方渲染器，在 Xcode 中通过 *File → Add Package Dependencies…* 一键添加 `https://github.com/airbnb/lottie-spm` 并链接至 **XiaoShiJi** target（小组件保持轻量不接入），代码通过 `#if canImport(Lottie)` 自动切换为原生 `Lottie.LottieAnimationView`。
- **手绘状态栏与自定义控件**：顶部自绘极简手绘状态栏（`GrugStatusBar`：左侧手写实时时间、中央避让灵动岛/刘海、右侧手绘电量框），搭配全手绘开关/按压反馈/轻提示/中文朗读（`GrugControls`）与整页可涂鸦的手绘日出欢迎页（`GrugWelcomeView`）。
- **手描的线**：提供确定性随机种子的手绘形状家族（`SketchFrame`、`SketchUnderline`、`SketchWavyCapsule`、`SketchScribbledDot`、`SketchTape`），每次绘制稳定自然、不闪烁。
- **天然叠石**：非拟人禅意叠石替代人脸表情，安静陪在一旁，把整张纸留给你自己的照片、笔迹与短句。

手绘层与排版层（`Sources/Shared/Support/Theme.swift`、`GrugFont.swift`、`GrugIcons.swift`、`AppGroup.swift`）只用 SwiftUI / Foundation，不引 PencilKit、SwiftData 或 UIKit。

---

## 目录结构

```
shidun-ios/
├─ XiaoShiJi.xcodeproj               可直接打开的 Xcode 工程（39 个 Swift 文件全量注册）
├─ project.yml                       XcodeGen 工程描述（生成 XiaoShiJi.xcodeproj）
├─ README.md                         这一份
├─ PrivacyInfo.xcprivacy             隐私清单
├─ Sources/
│  ├─ Shared/                        主 App 与小组件按需共用
│  │  ├─ Content/                    精修 112 条语录库与每日映射（DailyWisdom / WisdomLibrary）
│  │  ├─ Data/                       SwiftData 模型与仓库、10 套纸色偏好（Preferences）
│  │  └─ Support/                    主题与手绘形状（Theme）、手写字体（GrugFont）、手绘图标（GrugIcons）、日期文案、App Group 与日历索引（JournalCalendarIndex）
│  ├─ XiaoShiJi/                     主 App 的界面与逻辑
│  │  ├─ RootView.swift              单纸面主框架 + 深链路由 + 手绘状态栏
│  │  ├─ TodayScreen.swift           每日手帐主屏（舞台、语录、随感、底部 Grug 横向手绘日历条）
│  │  ├─ PhotoStackView.swift        手绘拍立得与和纸胶带堆积照片墙
│  │  ├─ JournalPhotoStore.swift     手帐照片降采样磁盘存储与内存缓存
│  │  ├─ GrugCalendarSheet.swift     手绘全月日历与轻量化设置弹窗
│  │  ├─ GrugWelcomeView.swift       多阶段入场的可涂鸦日出欢迎页
│  │  ├─ GrugStatusBar.swift         极简手绘状态栏（实时时间 + 手绘电池）
│  │  ├─ GrugControls.swift          手绘开关、按压反馈、轻提示与中文朗读
│  │  ├─ LottieAnimationView.swift   双引擎 Lottie 手绘动效视图
│  │  ├─ Aliyi.swift                 非拟人天然禅意叠石（Canvas 手绘）
│  │  ├─ Doodle*.swift               PencilKit 涂鸦（墨水、画布、画板）
│  │  ├─ ShareCard*.swift            分享卡片（渲染 + 弹窗，支持照片/涂鸦/随感）
│  │  └─ Reminder*.swift             每日提醒（调度 + 设置）
│  └─ XiaoShiJiWidget/               双小组件（「今日小石」6 尺寸 +「小石日历」3 尺寸，WidgetKit + AppIntents）
├─ Resources/
│  ├─ Fonts/                         Yozai-Medium-SC.ttf 与 SIL OFL 1.1 协议
│  ├─ Lottie/                        5 支 Bodymovin 手绘单色动效 JSON
│  └─ *.plist / Assets / zh-Hans     双 Target Info.plist、色彩资产与本地化
└─ Checks/verify.py                  静态自检脚本（语录、字库 cmap、资产、pbxproj 与双小组件一致性）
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
5. 想加桌面/锁屏小组件：长按桌面或锁屏 → 加号 → 搜「小石记」，可任选**「今日小石」**（桌面小/中/大与锁屏矩形/圆形/内联共 6 种尺寸）或**「小石日历」**（桌面小/中/大手绘月历共 3 种尺寸）；长按小组件选「编辑小组件」即可独立换 10 套纸色。

真机首次运行不弹窗要权限，只在你打开「每日提醒」开关时才向系统申请通知权限。

---

## 自检

```bash
python3 -B Checks/verify.py
```

它是**静态**检查，不编译、不跑 App：核对 112 条语录库与每日映射算法、
`Yozai-Medium-SC.ttf` 的 `cmap` 表 100% 字符覆盖与双 `Info.plist` 的 `UIAppFonts`、
5 支 Lottie Bodymovin JSON、双小组件（`XiaoShiJiWidget` + `XiaoShiJiCalendarWidget`）与 `AppIntentConfiguration`、
`JournalCalendarIndex` 与 10 套纸色（含 `lavender`）、
`project.pbxproj` 括号平衡/零悬空 UUID/双 Target 归属及全仓 39 个 Swift 文件 100% 对齐、
以及所有 Swift 文件括号配平等。全过时最后会打印「全部通过。」，退出码为 0；有不通过的项目会逐条列出来。
