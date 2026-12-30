# NoScroll — 戒短视频/游戏专注 App

只杀短视频和游戏，保留聊天和工作，还能自定义要拦的 App。海外 App Store，英文界面，纯本地运行，无服务器、无第三方 SDK、无数据收集。

- 主 App：`com.leon.noscroll`
- 扩展：`com.leon.noscroll.DeviceActivityMonitor` / `.ShieldConfiguration` / `.ShieldAction` / `.Widget`（共 5 个 target；含桌面小组件，灵动岛暂未做）
- App Group：`group.com.leon.noscroll`
- 技术：Swift + SwiftUI，iOS 17+，FamilyControls / ManagedSettings / DeviceActivity / StoreKit 2 / WidgetKit / UserNotifications（本地通知）
- 设备：**只做 iPhone**（`TARGETED_DEVICE_FAMILY = "1"`，不支持 iPad；5 个 target 与 project.yml 一致）
- Xcode：**需要 Xcode 16 或更新版本**（工程 `LastUpgradeCheck = 1600` / objectVersion 56；低版本可能打不开工程或不认隐私清单/单尺寸图标格式）

## 下载与运行

环境要求：Xcode 16+、iOS 17+ 真机（拦截功能模拟器测不了，见下）。

```bash
git clone https://github.com/zt444888-hub/noscroll.git
cd noscroll
open NoScroll.xcodeproj
```

如果工程文件有问题，可以用 XcodeGen 重新生成（备选方案）：

```bash
brew install xcodegen
xcodegen generate
open NoScroll.xcodeproj
```

## 在 Xcode 里需要手动做的事

1. **选团队**：选中工程 → 逐个 target（NoScroll、DeviceActivityMonitor、ShieldConfiguration、ShieldAction、Widget）→ Signing & Capabilities → Team 选 **Shenzhen Yuanbei Technology Co., Ltd.**，保持 Automatically manage signing 勾选。
2. **创建 App Group**（如果后台还没有）：developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → App Groups → 新建 `group.com.leon.noscroll`；然后在 5 个 App ID 的 Capabilities 里都勾上 App Groups 并选中这个组。
3. **确认 Family Controls**：主 App 和 3 个拦截扩展的 App ID 已启用 Family Controls (Distribution)（申请编号 6TL55VS979）。Xcode 里这 4 个 target 的 Signing & Capabilities 应能看到 Family Controls 和 App Groups 两项；如果没有，点 + Capability 添加。
   - **Widget 的 App ID 后台尚未创建**：`com.leon.noscroll.Widget` 还没在开发者后台建。Xcode 自动签名（Automatically manage signing）通常会自动注册这个 App ID 并配好 App Group；如果自动签名报错，就去 developer.apple.com → Identifiers 手动新建 App ID `com.leon.noscroll.Widget`，勾上 App Groups 并选中 `group.com.leon.noscroll`。Widget 只需要 App Group，**不需要** Family Controls。
4. **放图标**：AppIcon 已改成单尺寸 1024 配置（`Contents.json` 只有一个 ios-marketing 1024×1024 槽位，`filename` 为 `AppIcon-1024.png`）。把你的 1024×1024 PNG **改名为 `AppIcon-1024.png`**，放进 `NoScroll/Assets.xcassets/AppIcon.appiconset/`（与 Contents.json 同目录）。仓库里没有 PNG 文件，这是上架前待办（见下）；PNG 需不透明（无 alpha 通道）、sRGB、不要带圆角/透明边。
5. **改隐私政策链接**：`SettingsView.swift` 和 `PaywallView.swift` 里的 `https://example.com/noscroll/privacy` 换成你自己的隐私政策页面地址（上架必填）。

## 隐私清单（PrivacyInfo.xcprivacy）

`Shared/PrivacyInfo.xcprivacy` 一份共享，5 个 target（主 App + 4 个扩展）都已加入各自 Resources，`project.yml` 同步引用。内容与 App 实际行为一致：

- `NSPrivacyTracking = false`，无跟踪域名；`NSPrivacyCollectedDataTypes` 为空（不收集数据，与 App Store 隐私标签「不收集数据 / Data Not Collected」对应）。
- `NSPrivacyAccessedAPITypes` 声明 UserDefaults（`NSPrivacyAccessedAPICategoryUserDefaults`），reason `1C8F.1`：通过 App Group（`group.com.leon.noscroll`）在主 App 与扩展间共享状态。这是苹果要求的 Required Reason API 声明，不声明会被 App Store Connect 拒收/警告。
- 以后若新增其他 Required Reason API（如文件时间戳、磁盘空间、系统启动时间）或第三方 SDK，必须同步更新这份清单。

出口合规：主 App 已设 `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`（只用系统 HTTPS/无自有加密），上传时一般不再弹出口合规问卷；若以后加了非豁免加密要改回并申报。

## 上架前待办（已知未完成项）

- [ ] **图标 PNG**：1024×1024 PNG 改名为 `AppIcon-1024.png` 放进 `NoScroll/Assets.xcassets/AppIcon.appiconset/`（仓库只有单尺寸 Contents.json，没有图片；不放图标 Archive/上架会失败）。
- [ ] **隐私政策真实链接**：`SettingsView.swift` 和 `PaywallView.swift` 里的 `https://example.com/noscroll/privacy` 换成真实可访问的隐私政策页面，App Store Connect 里也填同一个 URL（上架必填，example.com 会被拒）。
- [ ] **Widget App ID**：`com.leon.noscroll.Widget` 后台尚未创建。先靠 Xcode 自动签名自动注册并配 App Group；失败则按上文「在 Xcode 里需要手动做的事」第 3 条手动建 App ID 并勾 App Groups（Widget 不需要 Family Controls）。
- [ ] 选团队、App Group、Family Controls 按上文逐 target 确认；真机跑完下方测试清单；App Store Connect 建 3 个 StoreKit 产品。

## 真机运行

拦截功能**只能真机测试**，模拟器没有 Screen Time 拦截。

1. iPhone 连电脑，Xcode 顶部选你的 iPhone，点运行。
2. 首次打开走引导：允许 Screen Time 授权 → 选要拦的 App（短视频/游戏/自定义）→ 设每日额度 → 开始。
3. 免费版最多拦 3 个 App，超了会提示升级 Pro。

## StoreKit 产品配置（App Store Connect）

在 App Store Connect → 你的 App → 订阅 / App 内购买，创建 3 个产品，ID 必须完全一致：

| 产品 ID | 类型 | 价格 |
|---|---|---|
| `com.leon.noscroll.pro.yearly` | 自动续期订阅（年） | 29.99 美元，带 7 天免费试用（促销优惠/入门优惠） |
| `com.leon.noscroll.pro.monthly` | 自动续期订阅（月） | 5.99 美元 |
| `com.leon.noscroll.pro.lifetime` | 非消耗型 | 79.99 美元 |

两个订阅放进同一个订阅组。本地测试付费墙：Xcode → Product → Scheme → Edit Scheme → Run → Options → StoreKit Configuration，可新建 .storekit 文件填上面 3 个产品做沙盒测试；或用沙盒测试账号真机测。

## 功能说明与已知限制

- **每日额度**：DeviceActivity 监控用量，超额自动 shield，次日 0 点重置。
- **拦截时段**：设定时段内直接拦截（Rules 页）。
- **紧急放行与自定义解锁任务**（Rules 页设置）：免费 1 次/天；Pro 可自定义 1-5 次/天（默认 2）。解锁方式用户自己选：
  - 等待冷静：倒计时 5-60 秒可调（默认 10 秒）
  - 深呼吸：跟随动画呼吸，次数可调（默认 3 次）
  - 俯卧撑：数量可调（默认 10 个），App 内手动点数确认，不用动作传感器，诚实自律
  - 严格模式：不允许紧急放行，到额度重置/时段结束才开
  - 拦截屏本身做不了复杂 UI：次按钮文案会显示当前解锁方式，点击后关闭被拦 App 并记录请求，用户打开 NoScroll 后在首页点 "Start unlock task" 完成任务，放行 5 分钟。
  - DeviceActivity 监控窗口最短 15 分钟，所以放行实现为 15 分钟窗口内可用 5 分钟（按实际使用时长计），用满 5 分钟或窗口结束自动恢复拦截。
- **额度剩余**：苹果不提供已用时长的实时读取，首页显示的是额度与状态（是否已用完），不是精确剩余分钟。
- **首页数据**：今日拦截次数、连续坚持天数、最近 7 天历史（每日拦截次数+是否开启保护）、最佳坚持纪录（断了也不清零）。免费看 7 天，Pro 看完整历史。
- **多场景规则（Pro）**：Work / Study / Night 三套场景，各有自己的拦截名单、每日额度、拦截时段；免费版只有 Work 一套。切换场景即切换整套规则（新场景没选过 App 时保留当前名单，避免裸奔）。
- **工作日/周末额度（Pro）**：周末可设不同额度，周六日自动生效（App 打开时或次日监控重启时切换）。
- **引导流程**：3 个问题（每天刷多久/最想戒什么/目标）→ 个性化投影（一年省多少小时）→ 说明页 → 授权选 App 设额度 → 自动武装第一条规则 → 体验拦截说明 → 可跳过付费墙。年订阅试用第 6 天有本地通知提醒（购买时才请求通知权限，文案写明价格与取消路径）。
- **桌面小组件**（small/medium）：坚持天数、今日拦截次数、额度环+状态（Within allowance / Allowance used up / Blocking now / Protection off）。数据读 App Group 共享状态，App 和扩展在状态变化时刷新时间线。苹果不提供实时已用量，所以小组件显示的是额度与状态，不伪造精确剩余分钟；额度环是状态指示，不是实测用量。
- **本地通知**（无服务器，Settings 可逐项开关）：
  - 额度 80% 警告：DeviceActivity 80% 阈值事件触发，每天最多 1 条。
  - streak 危险提醒：每天 20:00，当天保护还没开启过才发（滚动排 7 天，保护开启后自动取消当天那条）。
  - 周日周报：周日 18:00，本周拦截次数/保护天数/坚持天数（滚动排 4 个周日）。
  - 试用第 6 天提醒：年订阅试用结束前 1 天，写明价格与取消路径（Settings 可关）。
  - 绝不发"已解锁"类通知。通知权限在引导完成或首次开启保护时才请求，不在冷启动弹。
- **被拦 App 整体不可开**：包括其内置私信/DM。引导、Rules、Settings 都有明确文案，提醒用户把独立聊天 App 留在名单外。

## 防绕过设计（重要）

- **放宽延迟生效**：调大额度（工作日/周末）、减少拦截名单、关闭保护、关闭拦截时段、退出严格模式、调高放行次数，都不立即生效，而是排队等待——普通模式 1 小时，严格模式 12 小时。收紧规则（调小额度、加 App、开保护）立即生效。等待中的变更在 Home/Rules 显示，可随时取消；到期后在打开 App 或次日监控回调时自动应用。同一类变更以最新一次为准。
- **严格模式防删**：严格模式+保护开启时启用 `denyAppRemoval`，App 不能被删除（这是 iOS 全局限制，期间所有 App 都删不了）。关掉严格模式或保护后解除；注意关闭保护本身也要等延迟。
- **授权被撤销**：用户在系统设置里关掉 Screen Time 授权后，首页会明确提示"授权已被关闭、拦截已停止"，提供重新授权按钮和系统设置入口，规则与历史保留。
- **变更记录**：所有规则变更（场景切换、额度、名单、放行、排队/应用/取消）记录在 Settings → Recent rule changes（保留最近 50 条）。

## 商店文案草稿（上架时用）

- **名称**：NoScroll - Block Short Videos
- **副标题**：Block reels, games & apps. Keep chat.
- **关键词方向**（长尾，别跟头部拼 screen time）：block reels, block short videos, doomscrolling, app blocker, focus timer, block games, digital detox, screen time limit, stop scrolling
- **描述开头**：
  > Your feed is stealing your day. NoScroll blocks short-video apps, games and any app you choose — while your chat, payments and work apps stay open.
  >
  > • Set a daily allowance (15/30/45/60 min or custom), then the shield comes down
  > • Earn an emergency pass your way: wait, breathe, or push-ups — or go strict, no passes
  > • Rules you can't undo on impulse: loosening takes effect after a delay
  > • Work / Study / Night scenes and weekend allowance (Pro)
  > • See your streak, best streak and history
  >
  > Private by design: NoScroll runs entirely on your iPhone. No account, no tracking, no analytics, no ads. Data Not Collected — your rules and history never leave your device.
  >
  > Note: a blocked app won't open at all, including its built-in messages. Keep your separate chat apps unblocked.
- **截图文案建议**（每张一句大字）：
  1. Block the scroll. Keep everything else.
  2. Your allowance. Your rules.
  3. Earn your pass: wait, breathe, push-ups.
  4. Can't undo it on impulse.
  5. Private by design. Data Not Collected.
  6. Work, Study, Night — a scene for every hour. (Pro)

## 真机测试清单

- [ ] 授权：引导页允许 Screen Time，拒绝后首页有重新授权入口
- [ ] 选 App：选 1 个短视频 App，免费版选第 4 个时出现升级提示且只保留 3 个
- [ ] 手动拦截：首页开保护 → Rules 选好 App → Home 点 "Block right now" → 打开被拦 App 看到拦截屏
- [ ] 拦截屏：主按钮关闭 App；文案、坚持天数显示正常
- [ ] 紧急放行（App 内）：四种解锁方式逐个测（等待倒计时/深呼吸/俯卧撑点数/严格模式无放行入口），完成任务后放行约 5 分钟恢复拦截
- [ ] 紧急放行（拦截屏）：次按钮文案与所选解锁方式一致；点击后打开 NoScroll 首页出现 "Start unlock task"；次数用完或严格模式时次按钮消失
- [ ] 额度拦截：额度设 15 分钟，刷满后自动拦截（可用测试时把额度改小验证需改代码，正式版最小 5 分钟自定义）
- [ ] 拦截时段：设为当前时间段，立即拦截；时段外恢复
- [ ] 次日重置：额度用完后第二天自动恢复可用，紧急放行次数重置
- [ ] 付费墙：3 个产品价格正确显示，可跳过（Not now），试用文案透明
- [ ] 购买/恢复：沙盒账号购买年订阅后 Pro 解锁（无限 App、放行次数可调 1-5），恢复购买正常
- [ ] 自定义：额度（15/30/45/60/自定义）、拦截时段、解锁方式及参数（秒数/呼吸次数/俯卧撑数量）
- [ ] 防绕过-延迟：调大额度/删名单/关保护/关时段 → 出现排队提示，规则不变；Rules 可取消；收紧（调小额度/加 App）立即生效
- [ ] 防绕过-严格防删：严格模式+保护开启时，长按 App 无删除选项；切回其他解锁方式后恢复
- [ ] 授权撤销：系统设置关掉 Screen Time 授权 → 回 App 首页出现撤销提示，可重新授权
- [ ] 场景：免费版点 Study/Night 弹付费墙；Pro 切换场景后名单/额度/时段跟着变
- [ ] 周末额度（Pro）：开启并设值，周六日首页额度显示周末值
- [ ] 历史：首页 7 天条正常，History 页免费 7 天/Pro 全部，最佳纪录保留
- [ ] 引导：3 问→投影数字合理→武装规则→体验说明→付费墙可跳过（Not now / Start free）
- [ ] 试用提醒：沙盒买年订阅并允许通知，检查第 6 天提醒已排期（沙盒试用时长被压缩，以真机沙盒行为为准）
- [ ] 小组件：长按桌面添加 NoScroll 小组件（small/medium），坚持天数/今日拦截/额度状态与 App 内一致；拦截一次后数字更新；次日数字重置
- [ ] Widget 签名：Widget target 选好团队能正常签名运行；如自动签名失败，按上文手动补建 App ID
- [ ] 通知权限：引导完成或首次开保护时弹出请求；拒绝后 Settings 有提示和系统设置入口
- [ ] 通知-80%：额度刷到约 80% 收到警告，每天只发 1 条；Settings 关掉后不再发
- [ ] 通知-streak：当天没开保护，20:00 收到提醒；开过保护则不发
- [ ] 通知-周报：周日 18:00 收到周报提醒（可改系统时间验证排期）
- [ ] 通知开关：Settings 四个开关逐个关/开，行为符合预期；全程没有"已解锁"类通知

## TestFlight 与上架

1. Xcode → Product → Archive（选 Any iOS Device），Organizer 里 Distribute App → App Store Connect。
2. App Store Connect 建 App 记录（Bundle ID `com.leon.noscroll`），填名称、副标题、关键词、截图、描述、隐私政策 URL。
3. 隐私标签选「不收集数据」。
4. 审核备注（英文草稿）：
   > NoScroll is a digital wellbeing app. With the user's explicit authorization via Family Controls (individual), it shields apps the user selects (e.g. short-video and game apps) after a daily allowance they set. All data stays on device; we collect no data and use no analytics or advertising. Family Controls distribution entitlement request ID: 6TL55VS979.
5. 先发 TestFlight 自己测一轮，再提交审核。

## 目录结构

```
NoScroll/                  主 App 源码 + Assets
Shared/                    App 与扩展共享（状态、shield、监控调度、PrivacyInfo.xcprivacy）
DeviceActivityMonitor/     额度/时段/放行到期回调扩展
ShieldConfiguration/       拦截屏 UI 扩展
ShieldAction/              拦截屏按钮处理扩展
Widget/                    桌面小组件扩展（只读 App Group）
NoScroll.xcodeproj/        Xcode 工程（5 个 target）
project.yml                XcodeGen 备选配置
```
