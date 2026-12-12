import SwiftUI

// Values transcribed from selected-home-b10 / selected-bottom-a / DIY A07.
// This is the confirmed existing design, not an alternative native redesign.
enum Blue {
    static let ink = adaptive(0x1c3b58,0xf5f5f7)
    static let muted = adaptive(0x54738f,0xa1a6b0)
    static let accent = adaptive(0x2166bd,0x409cff)
    static let profit = adaptive(0xbd3d57,0xff817f)
    static let loss = adaptive(0x26775f,0x6ed58b)
    static let soft = adaptive(0xe2eefb,0x172c46)
    static let card = adaptive(0xf8fcff,0x1c1c1e)
    static let highlight = adaptive(0xffffff,0x1c1c1e)
    static let dockBottom = adaptive(0xecf6ff,0x172c46)
    static let divider = Color(hex: 0xb9d2e7).opacity(0.4)
    private static func adaptive(_ light:UInt32,_ dark:UInt32)->Color {
        Color(UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
        })
    }
    static func pnl(_ value: JSONValue) -> Color {
        guard let number = value.decimal else { return muted }
        return number > 0 ? profit : number < 0 ? loss : ink
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255)/255,
                  green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255, opacity: 1)
    }
}

struct BlueCanvas: View {
    let home: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: scheme == .dark ? [.black,Color(hex:0x101c2c)] : home ? [Color(hex: 0xe7f3ff), Color(hex: 0xa6cbe9)] : [Color(hex: 0xe8f3ff), Color(hex: 0xc9e0f5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                if home && scheme != .dark {
                    RadialGradient(colors: [Color(hex: 0xb6d5f7), .clear], center: UnitPoint(x: 1, y: 0.1), startRadius: 30, endRadius: proxy.size.width * 0.85)
                    RadialGradient(colors: [.white.opacity(0.6), .clear], center: UnitPoint(x: 0, y: 0.7), startRadius: 0, endRadius: proxy.size.width)
                }
            }
        }.ignoresSafeArea()
    }
}

struct BlueGlass: ViewModifier {
    var radius: CGFloat = 28
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(opaque ? Blue.card : Blue.card.opacity(0.82))
                .overlay {
                    if !opaque && scheme != .dark {
                        RoundedRectangle(cornerRadius:radius,style:.continuous)
                            .fill(LinearGradient(colors:[.white.opacity(0.77),.clear],startPoint:.topLeading,endPoint:.bottomTrailing))
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(.white.opacity(scheme == .dark ? 0.12 : 0.88), lineWidth: 1))
                .shadow(color:Color(hex:0x2c608f).opacity(0.14),radius:10,x:0,y:8)
        }
    }
}
extension View {
    func blueGlass(radius: CGFloat = 28) -> some View { modifier(BlueGlass(radius: radius)) }
}

enum MainTab: String, CaseIterable, Identifiable {
    case home, conditions, analysis, tasks, profile
    var id: String { rawValue }
    var title: String {
        switch self { case .home: return "首页"; case .conditions: return "条件"; case .analysis: return "分析"; case .tasks: return "任务"; case .profile: return "我的" }
    }
}

/// The original five line icons, traced with native Path. No SVG/HTML renderer.
struct TabGlyph: Shape {
    let tab: MainTab
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func line(_ points: [(CGFloat, CGFloat)]) {
            guard let first = points.first else { return }
            p.move(to: CGPoint(x: first.0, y: first.1))
            for v in points.dropFirst() { p.addLine(to: CGPoint(x: v.0, y: v.1)) }
        }
        switch tab {
        case .home:
            line([(3,10),(12,3),(21,10)]); line([(5,9),(5,21),(10,21),(10,14),(14,14),(14,21),(19,21),(19,9)])
        case .conditions:
            for (x,y): (CGFloat,CGFloat) in [(4,4),(15,4),(4,15),(15,15)] { p.addRect(CGRect(x:x,y:y,width:5,height:5)) }
        case .analysis:
            line([(4,20),(4,10)]);line([(12,20),(12,4)]);line([(20,20),(20,13)])
        case .tasks:
            p.addRoundedRect(in: CGRect(x:5,y:3,width:14,height:18),cornerSize:CGSize(width:2,height:2))
            line([(9,8),(15,8)]);line([(9,12),(15,12)]);line([(9,16),(13,16)])
        case .profile:
            p.addEllipse(in: CGRect(x:8,y:3,width:8,height:8))
            p.move(to:CGPoint(x:3,y:22));p.addLine(to:CGPoint(x:3,y:20))
            p.addCurve(to:CGPoint(x:21,y:20),control1:CGPoint(x:3,y:8),control2:CGPoint(x:21,y:8));p.addLine(to:CGPoint(x:21,y:22))
        }
        return p.applying(CGAffineTransform(scaleX: rect.width/24,y:rect.height/24))
    }
}

struct BlueDock: View {
    @Binding var tab: MainTab
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { item in
                Button { tab = item } label: {
                    VStack(spacing: 4) {
                        TabGlyph(tab: item).stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).frame(width:21,height:21)
                        Text(item.title).font(.system(size:11,weight:tab == item ? .semibold : .medium))
                    }
                    .foregroundStyle(tab == item ? Blue.accent : Blue.muted)
                    .frame(maxWidth:.infinity).frame(height:54)
                    .background {
                        if tab == item { Capsule().fill(LinearGradient(colors:[Blue.highlight,Blue.soft.opacity(0.79)],startPoint:.topLeading,endPoint:.bottomTrailing)).overlay(Capsule().stroke(.white.opacity(scheme == .dark ? 0.12 : 1),lineWidth:1)) }
                    }
                    .contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityIdentifier("tab-"+item.rawValue)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }.padding(4).frame(height:64)
            .background(Capsule().fill(LinearGradient(colors:[Blue.highlight.opacity(0.85),Blue.dockBottom.opacity(0.79)],startPoint:.topLeading,endPoint:.bottomTrailing)))
            .overlay(Capsule().stroke(.white.opacity(scheme == .dark ? 0.12 : 0.86),lineWidth:1))
            .shadow(color:Blue.accent.opacity(0.14),radius:10,x:0,y:7)
            .overlay(alignment:.bottomLeading) {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--isolated-ui") {
                    Text("演示数据").font(.system(size:8)).foregroundStyle(Blue.muted)
                        .offset(x:8,y:15).allowsHitTesting(false).accessibilityIdentifier("demo-label")
                }
                #endif
            }
            .padding(.horizontal,18).padding(.bottom,25)
    }
}

struct BlueMetric: View {
    let label: String
    let value: String
    var color: Color = Blue.ink
    var body: some View {
        VStack(spacing:8) {
            Text(label).font(.system(size:11)).foregroundStyle(Blue.muted)
            Text(value).font(.system(size:18,weight:.semibold)).monospacedDigit().foregroundStyle(color)
        }.frame(maxWidth:.infinity)
    }
}

struct ReadFeedback: View {
    let resource: NativeResource
    var retry: () -> Void
    var body: some View {
        if let error = resource.error {
            VStack(alignment:.leading,spacing:8) {
                Label(error,systemImage:"exclamationmark.circle").font(.footnote)
                Button("重试",action:retry).frame(minHeight:44)
            }.foregroundStyle(Blue.muted).frame(maxWidth:.infinity,alignment:.leading)
                .padding(16).blueGlass(radius:20).accessibilityIdentifier("read-error")
        } else if resource.loading && resource.loadedAt == nil {
            HStack { ProgressView(); Text("正在加载").font(.footnote).foregroundStyle(Blue.muted);Spacer() }
                .padding(16).accessibilityIdentifier("first-load")
        }
        // An already displayed page refreshes without a banner or overlay.
    }
}

private struct NativeActiveKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var nativeActive: Bool {
        get { self[NativeActiveKey.self] }
        set { self[NativeActiveKey.self] = newValue }
    }
}
private struct ReadLoopIdentity: Hashable { let paths:[String];let active:Bool }
private struct NativeReadLoop: ViewModifier {
    let paths:[String]
    @EnvironmentObject private var session:NativeSession
    @Environment(\.nativeActive) private var active
    func body(content:Content) -> some View {
        content.task(id:ReadLoopIdentity(paths:paths,active:active)) {
            guard active else { return }
            await session.loadIfStale(paths)
            while !Task.isCancelled && session.signedIn {
                // Existing read refresh cadence; no fixed delay gates rendering.
                do { try await Task.sleep(for:.seconds(15)) } catch { return }
                await session.load(paths)
            }
        }
    }
}
extension View {
    func nativeReads(_ paths:[String]) -> some View { modifier(NativeReadLoop(paths:paths)) }
}
