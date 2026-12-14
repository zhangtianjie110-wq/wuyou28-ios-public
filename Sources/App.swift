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
    var body: some View {
        GeometryReader { geo in
            let safe = geo.safeAreaInsets.bottom
            let bottom: CGFloat = safe > 0 ? 20 : 8
            let space = max(0, 66 + bottom - safe) + 12
            ZStack {
                Theme.bg.ignoresSafeArea()
                if !model.loggedIn {
                    LoginView()
                } else {
                    switch model.screen {
                    case .tabs:
                        tabPage(space: space)
                        TabBar()
                            .padding(.horizontal, 14).padding(.bottom, bottom)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .ignoresSafeArea(edges: .bottom)
                    case .me: MeView().transition(.move(edge: .trailing))
                    case .favs: FavoritesView().transition(.move(edge: .trailing))
                    case .about: AboutView().transition(.move(edge: .trailing))
                    case .feedback: FeedbackView().transition(.move(edge: .trailing))
                    case .messages: MessagesView().transition(.move(edge: .trailing))
                    }
                }
                if let sheet = model.sheet { SheetLayer(sheet: sheet) }
                if let message = model.toast {
                    Text(message).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(.black.opacity(0.82), in: Capsule())
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 100).transition(.opacity).allowsHitTesting(false)
                }
            }
        }
        .foregroundStyle(Theme.ink)
    }

    @ViewBuilder private func tabPage(space: CGFloat) -> some View {
        switch model.tab {
        case .home: HomeView()
        case .miss: MissView(bottomSpace: space)
        case .cond: ConditionsView(bottomSpace: space)
        case .analysis: AnalysisView(bottomSpace: space)
        case .sim: SimView(bottomSpace: space)
        }
    }
}

struct TabBar: View {
    @EnvironmentObject private var model: Model
    @Namespace private var space
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                let on = model.tab == tab
                Button {
                    model.go(tab: tab)
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    VStack(spacing: 3) {
                        Icon(tab.icon, 23).frame(height: 24)
                        Text(tab.title).font(.system(size: 10, weight: on ? .bold : .medium))
                    }
                    .foregroundStyle(on ? Theme.blue : Theme.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if on { Capsule().fill(Color(0x7f879b, 0x9aa2b8, alpha: 0.18)).matchedGeometryEffect(id: "pill", in: space) }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(4).frame(height: 66)
        .glassEffect(.regular.tint(Theme.bg.opacity(0.7)), in: Capsule())
        .shadow(color: .black.opacity(0.10), radius: 14, y: 10)
    }
}
