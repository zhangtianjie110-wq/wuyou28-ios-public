import SwiftUI

struct MissView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat

    var body: some View {
        let tail = model.missTab == 1
        let items = model.missItems(tail: tail)
        let index = min(max(0, model.missIndex), items.count - 1)
        let coldest = items.max { Double($0.current) / Double($0.average) < Double($1.current) / Double($1.average) }?.id
        let order = model.missSorted ? items.sorted { $0.current > $1.current } : items
        VStack(spacing: 10) {
            PageTitle(title: "遗漏", icon: "ic-arrow-up-down", action: {
                model.missSorted.toggle()
                model.show(model.missSorted ? "按遗漏从高到低" : "按号码顺序")
            })
            .padding(.horizontal, 16)
            SegmentBar(items: ["和值", "尾数"], selected: model.missTab) {
                model.missTab = $0
                model.missIndex = $0 == 1 ? 8 : 18
            }
            .padding(.horizontal, 16)
            Carousel(count: items.count, index: $model.missIndex, card: { i in
                let x = items[min(i, items.count - 1)]
                HeroNumber(title: (x.id == coldest ? "最冷" : "") + (tail ? "尾数" : "和值"), label: "\(x.id)", value: x.current,
                           pills: [("平均", "\(x.average)"), ("最大遗漏", "\(x.maximum)")])
            })
            .id(model.missTab)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: tail ? 5 : 7), spacing: tail ? 24 : 10) {
                ForEach(order) { x in
                    NumberCell(label: "\(x.id)", value: x.current, hot: x.current > x.average, selected: x.id == index,
                               size: tail ? 50 : 34)
                        .onTapGesture { withAnimation { model.missIndex = x.id } }
                }
            }
            .padding(.horizontal, 8).padding(.vertical, tail ? 40 : 14)
            .card(30)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, bottomSpace)
    }
}
