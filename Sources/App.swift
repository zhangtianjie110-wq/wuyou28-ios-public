import SwiftUI

@main
struct Wuyou28SimApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(model) }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        GeometryReader { geo in
            let bottom = geo.safeAreaInsets.bottom > 0 ? 20.0 : 8.0
            ZStack(alignment: .bottom) {
                Theme.bg.ignoresSafeArea()
                Group {
                    if model.tab == .analysis { AnalysisView(bottomSpace: max(0, 66 + bottom - geo.safeAreaInsets.bottom) + 12) }
                    else { HomeView() }
                }
                TabBar().padding(.horizontal, 14).padding(.bottom, bottom)
                    .ignoresSafeArea(edges: .bottom)
                if let sheet = model.sheet { SheetLayer(sheet: sheet) }
                if let message = model.toast {
                    Text(message).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 11)
                        .background(.black.opacity(0.82), in: Capsule())
                        .padding(.bottom, 100).transition(.opacity).allowsHitTesting(false)
                }
            }
        }
        .foregroundStyle(Theme.ink)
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
                    if tab == .home || tab == .analysis {
                        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { model.tab = tab }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } else {
                        model.show("这一页下一版做")
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon).font(.system(size: 20, weight: .medium)).frame(height: 24)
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
        .glassEffect(.regular, in: Capsule())
        .shadow(color: .black.opacity(0.10), radius: 14, y: 10)
    }
}
