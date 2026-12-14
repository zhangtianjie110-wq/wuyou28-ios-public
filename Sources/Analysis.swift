import SwiftUI

struct AnalysisView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    @Namespace private var space

    var body: some View {
        let s = model.stats()
        VStack(spacing: 10) {
            header
            segments
            picker
            chartCard(s)
            tiles(s)
            BigButton(title: "开始模拟") { model.show("模拟页下一版做") }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, bottomSpace)
    }

    private var header: some View {
        let on = model.starred.contains(model.key)
        return HStack {
            Text("分析").font(.system(size: 28, weight: .heavy))
            Spacer()
            Button {
                if on { model.starred.remove(model.key); model.show("已取消收藏") }
                else { model.starred.insert(model.key); model.show("已收藏组合 \(model.key)") }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: on ? "star.fill" : "star").font(.system(size: 18, weight: .medium))
                    .foregroundStyle(on ? Theme.blue : Theme.ink)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 42, height: 42).card(21)
            }.buttonStyle(PressStyle())
        }
        .padding(.horizontal, 4).frame(height: 56)
    }

    private var segments: some View {
        HStack(spacing: 0) {
            ForEach(1...3, id: \.self) { i in
                let on = model.segment == i
                Button {
                    withAnimation(.spring(duration: 0.3)) { model.segment = i; model.slot = i - 1 }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(["一串", "二串", "三串"][i - 1])
                        .font(.system(size: 13, weight: on ? .bold : .regular))
                        .foregroundStyle(on ? Theme.blue : Theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background {
                            if on {
                                Capsule().fill(Theme.white).shadow(color: .black.opacity(0.10), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "seg", in: space)
                            }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(4).card(22)
    }

    private var picker: some View {
        HStack(spacing: 20) {
            ForEach(0..<model.segment, id: \.self) { i in
                Button {
                    model.slot = i
                    withAnimation(.spring(duration: 0.35)) { model.sheet = .keypad }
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
                Button { withAnimation(.spring(duration: 0.35)) { model.sheet = .count } } label: {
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
