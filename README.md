# 无忧28 模拟版（离线）

纯离线模拟练习：开奖和统计在手机里随机生成，只有虚拟积分。不联网，不连任何服务器，没有投注、充值、兑换和会员收费。

页面：首页、遗漏、条件、分析、模拟、消息、登录注册。

## 交给下一位（Codex）

- 界面以网页预览版 `无忧28预览版` 为准，手机版是照它用 SwiftUI 写的。不要自己增加页面、按钮和文字。
- 长按菜单：`Sources/Menus.swift`（号码、条件、收藏卡片）。
- 条件页（一个页面）：`Sources/Conditions.swift`；筛选面板：`Sources/Filter.swift`；分析图：`Sources/Chart.swift`。
- 启动动画：`Sources/Splash.swift`。
- 生成工程：装好 XcodeGen 后在本目录运行 `xcodegen`，需要 Xcode 26（iOS 26）。
- `.github/workflows/ios.yml` 会在云端编译，并把每个页面打开一遍检查有没有闪退。
- 首页左上角是白天 / 黑夜切换。没有“我的”页面，也没有退出登录；相关页面代码已删除（需要时从 git 历史找回）。
- 首页状态画面已做好，接数据时只设置 `Model` 里的值：`offline`（断网）、`loading`（加载中）、`late`（开奖延迟）、`maintenance`（维护剩余秒数）、`maintenanceEnd`。“重新加载”按钮走 `Model.retry()`，目前是空实现。
- 锁屏和灵动岛界面在 `Widget/DrawLiveActivity.swift`，数据结构在 `Shared/DrawActivity.swift`（`DrawActivityAttributes`），用它代替旧工程里的同类文件。启动和前台更新在 `Sources/LockScreen.swift`；后台更新需要推送，还没做。
- 小组件扩展的包名是 `com.wuyou28.sim.lock`，签名时要和主程序一起签。
- 网页版里长按首页标题“无忧28”，可以轮流预览这几种状态。
- 第一次进首页会用系统框问通知权限。只申请了权限，还没有接系统推送。
