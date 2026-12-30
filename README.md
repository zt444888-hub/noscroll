# NoScroll — 戒短视频/游戏专注 App

只杀短视频和游戏，保留聊天和工作，还能自定义要拦的 App。海外 App Store，英文界面，纯本地运行，无服务器、无第三方 SDK、无数据收集。

- 主 App：`com.leon.noscroll`
- 扩展：`com.leon.noscroll.DeviceActivityMonitor` / `.ShieldConfiguration` / `.ShieldAction`（共 4 个 target；小闭环版不含小组件）
- App Group：`group.com.leon.noscroll`
- 技术：Swift + SwiftUI，iOS 17+，FamilyControls / ManagedSettings / DeviceActivity / StoreKit 2

## 下载与运行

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

1. **选团队**：选中工程 → 逐个 target（NoScroll、DeviceActivityMonitor、ShieldConfiguration、ShieldAction）→ Signing & Capabilities → Team 选 **Shenzhen Yuanbei Technology Co., Ltd.**，保持 Automatically manage signing 勾选。
2. **创建 App Group**（如果后台还没有）：developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → App Groups → 新建 `group.com.leon.noscroll`；然后在 4 个 App ID 的 Capabilities 里都勾上 App Groups 并选中这个组。
3. **确认 Family Controls**：主 App 和 3 个拦截扩展的 App ID 已启用 Family Controls (Distribution)（申请编号 6TL55VS979）。Xcode 里每个 target 的 Signing & Capabilities 应能看到 Family Controls 和 App Groups 两项；如果没有，点 + Capability 添加。
4. **放图标**：把 1024×1024 图标 PNG 拖进 `NoScroll/Assets.xcassets/AppIcon.appiconset`（仓库里只有 Contents.json 占位，没有图片文件）。
5. **改隐私政策链接**：`SettingsView.swift` 和 `PaywallView.swift` 里的 `https://example.com/noscroll/privacy` 换成你自己的隐私政策页面地址（上架必填）。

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
- **首页数据**：今日拦截次数与连续坚持天数（小闭环版不含统计徽章页、冲刺模式、工作日/周末额度、小组件，验证后再加）。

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
- [ ] 自定义：额度（15/30/45/60/自定义）、拦截时段、解锁方式及参数（秒数/呼吸次数/俯卧撑数量）改完立即生效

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
Shared/                    App 与扩展共享（状态、shield、监控调度）
DeviceActivityMonitor/     额度/时段/放行到期回调扩展
ShieldConfiguration/       拦截屏 UI 扩展
ShieldAction/              拦截屏按钮处理扩展
NoScroll.xcodeproj/        Xcode 工程（4 个 target）
project.yml                XcodeGen 备选配置
```
