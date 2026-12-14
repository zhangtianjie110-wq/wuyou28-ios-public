import SwiftUI

struct MissView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    @State private var shown = 0        // 当前大卡片

    var body: some View {
        let tail = model.missTab == 1
        let items = model.missItems(tail: tail)
        // 大卡片只放遗漏倍数最高的前 6 个（尾数前 3 个）；下面的号码固定按数字顺序
        let top = Array(items.sorted { ratio($0) > ratio($1) }.prefix(tail ? 3 : 6))
        let selected = model.missSel ?? top[0].id
        VStack(spacing: 10) {
            PageTitle(title: "遗漏")
                .padding(.horizontal, 16)
            SegmentBar(items: ["和值", "尾数"], selected: model.missTab) {
                model.missTab = $0
                model.missSel = nil
                shown = 0
            }
            .padding(.horizontal, 16)
            Carousel(count: top.count, index: Binding(
                get: { top.firstIndex { $0.id == model.missSel } ?? min(shown, top.count - 1) },
                set: { shown = $0; model.missSel = top[min($0, top.count - 1)].id }
            ), card: { i in
                let x = top[min(i, top.count - 1)]
                HeroNumber(title: (i == 0 ? "最冷" : "") + (tail ? "尾数" : "和值"), label: "\(x.id)", value: x.current,
                           pills: [("平均", "\(x.average)"), ("最大遗漏", "\(x.maximum)")])
            }, tapCentered: { i in
                let x = top[min(i, top.count - 1)]
                if tail { model.show("尾数暂不支持分析") } else { analyse(x.id) }
            })
            .id(model.missTab)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: tail ? 5 : 7), spacing: tail ? 24 : 10) {
                ForEach(items) { x in
                    NumberCell(label: "\(x.id)", value: x.current, hot: x.current > x.average, selected: x.id == selected,
                               size: tail ? 52 : 34)
                        .onTapGesture {
                            if let k = top.firstIndex(where: { $0.id == x.id }) { shown = k; model.missSel = x.id }
                            else if !tail { analyse(x.id) }
                            else { model.missSel = x.id }
                        }
                }
            }
            .padding(.horizontal, 8).padding(.vertical, tail ? 40 : 14)
            .card(30)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, bottomSpace)
        .onAppear {
            // 记下当前看的那张，开奖后也不跳走
            if model.missSel == nil { model.missSel = top[0].id }
            shown = top.firstIndex { $0.id == model.missSel } ?? 0
        }
    }

    private func ratio(_ x: MissItem) -> Double { Double(x.current) / Double(x.average) }

    private func analyse(_ sum: Int) {
        model.numbers[0] = sum
        model.segment = 1
        model.slot = 0
        model.go(tab: .analysis)
    }
}
