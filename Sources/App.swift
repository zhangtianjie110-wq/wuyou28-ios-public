import SwiftUI

@main
struct Wuyou28SimApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(model)
                .preferredColorScheme(model.theme == "light" ? .light : model.theme == "dark" ? .dark : nil)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: Model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // 打开 App 放一次启动动画（截图模式和「减弱动态效果」时不放）
    @State private var splash: Bool = {
        let args = ProcessInfo.processInfo.arguments
        return !args.contains("-shot") || args.contains("splash")
    }()
    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if !model.loggedIn {
                LoginView()
            } else {
                switch model.screen {
                case .tabs: tabs
                case .me: MeView().swipeBack { model.go(tab: .home) }.transition(.move(edge: .trailing))
                case .favs: FavoritesView().swipeBack { model.go(.me) }.transition(.move(edge: .trailing))
                case .about: AboutView().swipeBack { model.go(.me) }.transition(.move(edge: .trailing))
                case .feedback: FeedbackView().swipeBack { model.go(.me) }.transition(.move(edge: .trailing))
                case .messages: MessagesView().swipeBack { model.go(tab: .home) }.transition(.move(edge: .trailing))
                }
            }
            SheetLayer()
            if let message = model.toast {
                Text(message).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(.black.opacity(0.82), in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 100).transition(.opacity).allowsHitTesting(false)
            }
            if splash && !reduceMotion {
                SplashView { withAnimation(.easeOut(duration: 0.3)) { splash = false } }
                    .transition(.opacity).zIndex(10)
            }
        }
        .foregroundStyle(Theme.ink)
    }

    /// 系统自带的液态玻璃底栏：按住可左右拖动切换
    private var tabs: some View {
        TabView(selection: Binding(get: { model.tab }, set: {
            if $0 != model.tab { UISelectionFeedbackGenerator().selectionChanged() }
            if $0 == .cond && model.tab == .cond { model.condAll = false }   // 再点一次回到条件首页
            model.tab = $0; model.sheet = nil
        })) {
            ForEach(Tab.allCases, id: \.self) { tab in
                ZStack {
                    Theme.bg.ignoresSafeArea()
                    tabPage(tab)
                }
                .tabItem {
                    Image(tab.icon)
                    Text(tab.title)
                }
                .tag(tab)
            }
        }
        .tint(Theme.blue)
    }

    @ViewBuilder private func tabPage(_ tab: Tab) -> some View {
        let space: CGFloat = 12
        switch tab {
        case .home: HomeView()
        case .miss: MissView(bottomSpace: space)
        case .cond: ConditionsView(bottomSpace: space)
        case .analysis: AnalysisView(bottomSpace: space)
        case .sim: SimView(bottomSpace: space)
        }
    }
}
