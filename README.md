# 无忧28 模拟版（离线）

纯离线模拟练习：开奖和统计在手机里随机生成，只有虚拟积分。不联网，不连任何服务器，没有投注、充值、兑换和会员收费。

页面：首页、遗漏、条件、分析、模拟、我的、收藏、消息、关于、反馈、登录注册。

## 交给下一位（Codex）

- 界面以网页预览版 `无忧28预览版` 为准，手机版是照它用 SwiftUI 写的。不要自己增加页面、按钮和文字。
- 长按菜单：`Sources/Menus.swift`（号码、条件、收藏卡片）。
- 条件页和全部条件：`Sources/Conditions.swift`；筛选面板：`Sources/Filter.swift`；分析图：`Sources/Chart.swift`。
- 启动动画：`Sources/Splash.swift`。
- 生成工程：装好 XcodeGen 后在本目录运行 `xcodegen`，需要 Xcode 26（iOS 26）。
- `.github/workflows/ios.yml` 会在云端编译，并把每个页面打开一遍检查有没有闪退。
