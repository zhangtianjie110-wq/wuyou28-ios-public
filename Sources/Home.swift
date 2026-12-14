import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        VStack(spacing: 12) {
            header
            ScrollView {
                VStack(spacing: 12) {
                    hero
                    records
                }
                .padding(.horizontal, 16).padding(.bottom, 90)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .zIndex(-1)
            .mask { Rectangle().padding(.top, -10).ignoresSafeArea() }
        }
    }

    private var header: some View {
        HStack {
            Button { model.show("“我的”下一版做") } label: {
                Image(uiImage: face).resizable().frame(width: 42, height: 42)
                    .background(Theme.white, in: Circle())
                    .shadow(color: .black.opacity(0.14), radius: 7, y: 6)
            }.buttonStyle(PressStyle())
            Spacer()
            Text("无忧28").font(.system(size: 20, weight: .bold))
            Spacer()
            Button { model.show("消息中心下一版做") } label: {
                Image(systemName: "bell").font(.system(size: 18, weight: .medium))
                    .frame(width: 42, height: 42)
                    .card(21)
                    .overlay(alignment: .topTrailing) {
                        Text("3").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 17, height: 17).background(Color(0xff3b30, 0xff453a), in: Circle())
                            .offset(x: 3, y: -3)
                    }
            }.buttonStyle(PressStyle())
        }
        .frame(height: 60).padding(.horizontal, 16)
    }

    /// 笑脸头像
    private var face: UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 84, height: 84)).image { _ in
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 22, y: 31)); path.addLine(to: CGPoint(x: 22, y: 42))
            path.move(to: CGPoint(x: 62, y: 31)); path.addLine(to: CGPoint(x: 62, y: 42))
            path.move(to: CGPoint(x: 25, y: 56)); path.addQuadCurve(to: CGPoint(x: 59, y: 56), controlPoint: CGPoint(x: 42, y: 76))
            path.lineWidth = 7; path.lineCapStyle = .round
            UIColor.label.setStroke(); path.stroke()
        }
    }

    private var hero: some View {
        let last = model.draws[0]
        let shown = model.flashing ?? (last.digits + [last.sum])
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("第 \(String(model.drawing ? last.issue + 1 : last.issue)) 期").font(.system(size: 13.5, weight: .bold))
                Spacer()
                if model.drawing {
                    HStack(spacing: 7) {
                        Circle().fill(Theme.blue).frame(width: 6, height: 6)
                        Text("开奖中").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.blue)
                    }
                } else {
                    Text("下期").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    Text(String(format: "%02d:%02d", model.seconds / 60, model.seconds % 60))
                        .font(.system(size: 18, weight: .bold)).monospacedDigit()
                }
            }
            .padding(.horizontal, 20).frame(height: 22)
            HStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { i in
                    VStack(spacing: 8) {
                        Ball(text: "\(shown[i])", hot: i == 3, font: 27)
                            .id(model.drawing ? "flash\(i)" : "\(last.issue)-\(i)")
                            .transition(.asymmetric(insertion: .offset(x: -120).combined(with: .opacity), removal: .identity))
                        Text(i == 3 ? "和值" : "号码 \(i + 1)").font(.system(size: 11.5)).foregroundStyle(Theme.muted)
                    }.frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 14)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(LinearGradient(colors: [Color(0x6ea8ff, 0x6ea8ff), Theme.blue], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * Double(Model.interval - model.seconds) / Double(Model.interval))
                }
            }
            .frame(height: 6).padding(.horizontal, 20).padding(.top, 18)
        }
        .padding(.top, 18).padding(.bottom, 16)
        .card(30)
    }

    private var records: some View {
        LazyVStack(spacing: 0) {
            HStack {
                Text("开奖记录").font(.system(size: 17, weight: .bold))
                Spacer()
                Button { withAnimation(.spring(duration: 0.35)) { model.sheet = .period } } label: {
                    PillLabel(text: "最近 \(model.period) 期")
                }.buttonStyle(PressStyle())
            }.frame(height: 48)
            row(issue: { Text("期号") }, numbers: { Text("号码") }, sum: { Text("和值") }, form: { Text("形态") })
                .font(.system(size: 11)).foregroundStyle(Theme.muted).frame(height: 32)
            ForEach(model.draws.prefix(model.period)) { d in
                VStack(spacing: 0) {
                    Theme.line.frame(height: 1)
                    row(issue: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(d.issue)).font(.system(size: 15, weight: .bold))
                            Text(d.time).font(.system(size: 12)).foregroundStyle(Theme.muted)
                        }
                    }, numbers: {
                        HStack(spacing: 10) {
                            ForEach(0..<3, id: \.self) { Ball(text: "\(d.digits[$0])", size: 32, font: 15) }
                        }
                    }, sum: {
                        Ball(text: "\(d.sum)", size: 36, hot: true, font: 16)
                    }, form: {
                        Text(d.form).font(.system(size: 12)).foregroundStyle(Theme.muted)
                    })
                    .frame(height: 57)
                }
                .monospacedDigit()
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .card(32)
    }

    private func row<A: View, B: View, C: View, D: View>(@ViewBuilder issue: () -> A, @ViewBuilder numbers: () -> B,
                                                          @ViewBuilder sum: () -> C, @ViewBuilder form: () -> D) -> some View {
        HStack(spacing: 0) {
            issue().frame(width: 96, alignment: .leading)
            numbers().frame(maxWidth: .infinity)
            sum().frame(width: 46)
            form().frame(width: 40, alignment: .trailing)
        }
    }
}
