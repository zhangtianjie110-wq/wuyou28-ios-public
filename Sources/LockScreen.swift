import ActivityKit
import Foundation

/// 把最新一期放到锁屏和灵动岛。打开软件后自动开始，不需要开关。
/// App 退到后台后要继续更新，需要服务器推送（接数据时再做）。
extension Model {
    func syncLockScreen() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-shot") && !args.contains("lock") { return }
        #endif
        guard loggedIn, !loading, !offline, let last = draws.first,
              ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let next = Date().addingTimeInterval(Double(max(1, seconds)))
        let state = DrawActivityAttributes.ContentState(
            phase: maintenance > 0 ? .maintenance : late ? .late : .normal,
            issue: last.issue, digits: last.digits,
            openedAt: next.addingTimeInterval(-Double(Model.interval)), nextAt: next,
            resume: maintenanceEnd)
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity = Activity<DrawActivityAttributes>.activities.first(where: { $0.activityState == .active }) {
            Task { await activity.update(content) }
        } else {
            _ = try? Activity.request(attributes: DrawActivityAttributes(), content: content)
        }
    }
}
