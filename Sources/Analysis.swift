import SwiftUI

struct AnalysisView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    var body: some View {
        let s = model.stats(model.picked)
        VStack(spacing: 10) {
            PageTitle(title: "分析", icon: "ic-star", action: { model.toggleStar() })
                .overlay(alignment: .trailing) {
                    if model.starred.contains(model.key) {
                        Image(systemName: "star.fill").font(.system(size: 19)).foregroundStyle(Theme.blue)
                            .frame(width: 42, height: 42).allowsHitTesting(false).padding(.trailing, 4)
                            .background(Circle().fill(Theme.white).padding(.trailing, 4))
                    }
                }
            SegmentBar(items: ["一串", "二串", "三串"], selected: model.segment - 1) { model.segment = $0 + 1; model.slot = $0 }
            picker
            chartCard(s)
            tiles(s)
            BigButton(title: "开始模拟") {
                model.newNumbers = model.picked
                model.go(tab: .sim)
                model.open(.simNew)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, bottomSpace)
    }

    private var picker: some View {
        HStack(spacing: 20) {
            ForEach(0..<model.segment, id: \.self) { i in
                Button {
                    model.slot = i
                    model.open(.keypad)
                } label: {
                    VStack(spacing: 8) {
                        Ball(text: String(format: "%02d", model.numbers[i]), hot: true, font: 22)
                        Text("号码 \(i + 1)").font(.system(size: 11.5)).foregroundStyle(Theme.muted)
                    }
                }.buttonStyle(PressStyle())
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 16).card(30)
    }

    private func chartCard(_ s: Stats) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("当前遗漏").font(.system(size: 11.5)).foregroundStyle(Theme.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(s.current)).font(.system(size: 32, weight: .bold)).monospacedDigit()
                        Text("期").font(.system(size: 14, weight: .bold))
                    }.foregroundStyle(Theme.blue)
                }
                Spacer()
                Button { model.open(.count) } label: {
                    PillLabel(text: "最近 \(model.count) 次")
                }.buttonStyle(PressStyle())
            }
            GapChart(stats: s, shown: model.count)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 10)
        .frame(minHeight: 230, maxHeight: 350)
        .card(30)
        .layoutPriority(1)
    }

    private func tiles(_ s: Stats) -> some View {
        let items = [("出现次数", s.count), ("赔率", s.odds), ("平均间隔", s.average), ("最大间隔", s.maximum)]
        return HStack(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Text(items[i].0).font(.system(size: 11)).foregroundStyle(Theme.muted)
                    Text(String(items[i].1)).font(.system(size: 17, weight: .bold)).monospacedDigit()
                        .foregroundStyle(Theme.blue).lineLimit(1).minimumScaleFactor(0.5)
                }
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .card(22)
            }
        }
        .frame(minHeight: 60, maxHeight: 110)
    }
}

struct GapChart: View {
    let stats: Stats
    let shown: Int
    var body: some View {
        Canvas { ctx, size in
            let data = Array(stats.gaps.suffix(shown + 1))
            let n = data.count
            let average = Double(stats.average)
            let k = max(2, Int((Double(data.max() ?? 1) / average).rounded(.up)))
            let step = k > 8 ? Int((Double(k) / 8).rounded(.up)) : 1
            let left = 30.0, width = size.width, height = size.height
            func y(_ v: Double) -> Double { height - 18 - v / (Double(k) * average) * (height - 30) }
            func x(_ i: Int) -> Double { n > 1 ? left + 3 + Double(i) * (width - left - 8) / Double(n - 1) : width - 5 }
            func label(_ s: String, _ p: CGPoint, _ anchor: UnitPoint, _ color: Color, _ weight: Font.Weight = .medium) {
                ctx.draw(Text(s).font(.system(size: 10, weight: weight)).foregroundStyle(color), at: p, anchor: anchor)
            }
            for m in stride(from: 1, through: k, by: step) {
                let yy = y(Double(m) * average)
                var line = Path()
                line.move(to: CGPoint(x: left - 4, y: yy)); line.addLine(to: CGPoint(x: width, y: yy))
                ctx.stroke(line, with: .color(m == 1 ? Theme.muted.opacity(0.75) : Theme.line),
                           style: StrokeStyle(lineWidth: 1, dash: m == 1 ? [4, 4] : []))
                label("\(m)倍", CGPoint(x: 0, y: yy), .leading, m == 1 ? Theme.ink : Theme.muted, m == 1 ? .bold : .medium)
            }
            let bar = max(1, min(6, (width - left - 8) / Double(max(n, 1)) * 0.62))
            for (i, v) in data.enumerated() {
                let top = y(Double(v))
                let rect = CGRect(x: x(i) - bar / 2, y: top, width: bar, height: max(0, height - 18 - top))
                let color = i == n - 1 ? Theme.blue : (v > stats.average ? Color(0x5e9cf5, 0x5e9cf5) : Color(0xb9d0f7, 0x35507d))
                ctx.fill(Path(roundedRect: rect, cornerRadius: bar / 2), with: .color(color))
            }
            label("第 \(max(1, stats.count - n + 2)) 次", CGPoint(x: left, y: height - 6), .leading, Theme.muted)
            label("1 倍 = \(stats.average) 期", CGPoint(x: (left + width) / 2, y: height - 6), .center, Theme.muted)
            label("当前", CGPoint(x: width - 2, y: height - 6), .trailing, Theme.blue, .bold)
        }
    }
}
