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

6. **分享卡片与桌面组件**
   把这一天印成一张 4:5 的竖版小卡片（四套纸张主题，可带上涂鸦和随感），
   分享给朋友或存进相册；桌面上也有一个小组件（小号 / 中号），
   不打开 App 也能看一眼今天这一句，点一下跳回今日页。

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
- **App Group**：主 App 与小组件通过同一个 App Group 读同一份偏好与语录库，
  所以桌面上显示的就是今天这一句。

## 设计理念：Grug 手绘极简

- **一张纸**：背景是暖白纸张加极细的颗粒（`PaperBackground`），不用大面积纯色块。
- **手描的线**：卡片、按钮、输入框的边框都是抖动的（`SketchFrame` / `SketchBorder`），
  下划线是手划的一道（`SketchUnderline`），每处用一个固定的随机种子，
  所以它「看着歪」，但每次画出来都一样，不会闪。
- **留白**：间距和页边距都在 `Metrics` 里统一调大，一屏只讲一件事。
- **一块石头**：所有情绪都由阿砾来承担，界面其他地方尽量少说话。
- **中文排版**：语录用衬线体、行距放宽；文案都是日常口语，不端着。

手绘层（`Sources/Shared/Support/Theme.swift`）只用 SwiftUI，不引 PencilKit、SwiftData 或 UIKit。

---

## 目录结构

```
app/
├─ project.yml                       XcodeGen 工程描述（生成 XiaoShiJi.xcodeproj）
├─ README.md                         这一份
├─ PrivacyInfo.xcprivacy             隐私清单
├─ Sources/
│  ├─ Shared/                        主 App 与小组件共用（只依赖 SwiftUI / Foundation / SwiftData）
│  │  ├─ Content/                    语录库、每日映射（DailyWisdom / WisdomLibrary）
│  │  ├─ Data/                       SwiftData 模型与仓库、偏好（Preferences）
│  │  └─ Support/                    主题与手绘层（Theme.swift）、日期文案、App Group
│  ├─ XiaoShiJi/                     主 App 的界面与逻辑
│  │  ├─ RootView.swift              两个页签 + 手绘底栏
│  │  ├─ TodayScreen.swift           今日页（阿砾、涂鸦、随感、分享、提醒入口）
│  │  ├─ ShelfScreen.swift           石匣（筛选、搜索、列表）
│  │  ├─ StoneDetailView.swift       石匣里某一块石头
│  │  ├─ Aliyi.swift                 吉祥物阿砾（Canvas 手绘）
│  │  ├─ Doodle*.swift               PencilKit 涂鸦（墨水、画布、画板）
│  │  ├─ ShareCard*.swift            分享卡片（渲染 + 弹窗）
│  │  └─ Reminder*.swift             每日提醒（调度 + 设置）
│  └─ XiaoShiJiWidget/               桌面小组件（WidgetKit）
├─ Resources/                        Info.plist、Assets、小组件资源与本地化
└─ Checks/verify.py                  静态自检脚本（不编译，只查结构与一致性）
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
3. 选一台模拟器或真机，Run（⌘R）。
4. 想加桌面/锁屏小组件：长按桌面或锁屏 → 加号 → 搜「小石记」（支持小号、中号、大号涂鸦组件与锁屏组件）。

真机首次运行不弹窗要权限，只在你打开「每日提醒」开关时才向系统申请通知权限。

---

## 自检

```bash
python3 -B Checks/verify.py
```

它是**静态**检查，不编译、不跑 App：核对文件在不在、关键符号有没有、
`Shared` 里有没有引入不该引的东西、所有 Swift 文件的括号是否配平、
语录库映射是否一致、Info.plist 里的用途说明是否写了等等。
全过时最后会打印「全部通过。」，退出码为 0；有不通过的项目会逐条列出来。
