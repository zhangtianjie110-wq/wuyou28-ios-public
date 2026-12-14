import SwiftUI

struct Condition: Identifiable {
    let nums: [Int]
    var id: String { joinCode(nums) }
    static let all: [Condition] = (0..<28).flatMap { a in (0..<28).map { Condition(nums: [a, $0]) } }
}

extension Model {
    func value(of c: Condition, field: Int) -> Int {
        let s = summary(c.nums)
        return [s.current, s.average, s.count, s.odds][field]
    }
    func conditions(_ filter: CondFilter?, favoritesOnly: Bool) -> [Condition] {
        Condition.all.filter { c in
            if favoritesOnly && !starred.contains(joinKey(c.nums)) { return false }
            guard let f = filter else { return true }
            let v = value(of: c, field: f.field)
            return v >= f.low && (f.high < 0 || v <= f.high) && (f.query.isEmpty || c.id.contains(f.query))
        }
    }
}

struct ConditionsView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    @State private var index = 0

    var body: some View {
        let list = model.conditions(model.filter, favoritesOnly: model.condTab == 1)
        VStack(spacing: 10) {
            PageTitle(title: "条件", icon: "ic-sliders-horizontal", active: model.filter != nil, action: { model.open(.filter) })
                .padding(.horizontal, 16)
            SegmentBar(items: ["全部", "收藏"], selected: model.condTab) { model.condTab = $0 }
                .padding(.horizontal, 16)
            if list.isEmpty {
                if model.condTab == 1 && !model.starred.contains(where: { parseKey($0).count == 2 }) {
                    EmptyState(icon: "ic-star", title: "还没有收藏组合", sub: "在分析页点星标收藏的组合会显示在这里", button: "去分析页") { model.go(tab: .analysis) }
                } else {
                    EmptyState(icon: "ic-sliders-horizontal", title: "没有符合的条件", sub: "换一个筛选范围试试", button: "重置筛选") { model.filter = nil }
                }
            } else {
                content(list)
            }
        }
        .padding(.bottom, bottomSpace)
    }

    private func content(_ list: [Condition]) -> some View {
        let safe = min(index, list.count - 1)
        return Group {
            Carousel(count: list.count, index: $index, card: { i in
                let c = list[min(i, list.count - 1)]
                let s = model.summary(c.nums)
                HeroNumber(title: c.id == "0315" ? "最冷条件" : "条件", label: c.id, value: s.current,
                           pills: [("平均", "\(s.average)"), ("赔率", "\(s.odds)")])
            }, tapCentered: { i in
                let c = list[i]
                model.numbers = [c.nums[0], c.nums[1], model.numbers[2]]
                model.segment = 2
                model.slot = 1
                model.go(tab: .analysis)
            })
            .id("\(model.condTab)-\(list.count)")
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 16) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                            let s = model.summary(c.nums)
                            NumberCell(label: c.id, value: s.current, hot: s.current > s.average, selected: i == safe, size: 44)
                                .id(i)
                                .onTapGesture { index = i }
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
                .onChange(of: safe) { _, value in withAnimation { proxy.scrollTo(value) } }
                .onAppear {
                    index = list.firstIndex { $0.id == model.condCode } ?? 0
                    proxy.scrollTo(index, anchor: .center)
                }
                .onChange(of: index) { _, value in if value < list.count { model.condCode = list[value].id } }
            }
            .frame(minHeight: 170)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .card(30)
            .padding(.horizontal, 16)
        }
    }
}

struct FilterPanel: View {
    @EnvironmentObject private var model: Model
    @State var draft: CondFilter

    var body: some View {
        let values = Array(Set(Condition.all.map { model.value(of: $0, field: draft.field) })).sorted()
        let matches = model.conditions(draft, favoritesOnly: model.condTab == 1).count
        let unit = draft.field < 2 ? "（期）" : draft.field == 2 ? "（次）" : ""
        BottomPanel(title: "筛选条件") {
            HStack(spacing: 8) {
                Icon("ic-search", 17).foregroundStyle(Theme.muted)
                TextField("条件编号", text: $draft.query).keyboardType(.numberPad)
                    .onChange(of: draft.query) { _, q in if q.count > 4 { draft.query = String(q.prefix(4)) } }
            }
            .padding(.horizontal, 16).frame(height: 44).background(Theme.white, in: Capsule())
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    let on = draft.field == i
                    Button { draft.field = i; draft.low = 0; draft.high = -1 } label: {
                        Text(["当前遗漏", "平均遗漏", "出现次数", "实际赔率"][i]).font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(on ? Color.white : Theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 36)
                            .background { if on { Capsule().fill(Theme.blueFill) } else { Capsule().fill(Theme.white) } }
                    }.buttonStyle(PressStyle())
                }
            }
            HStack(spacing: 8) {
                wheel("最小值" + unit, selection: $draft.low, values: values.first == 0 ? values : [0] + values, open: false)
                wheel("最大值" + unit, selection: $draft.high, values: values, open: true)
            }
            .padding(8).card(26)
            HStack(spacing: 10) {
                Button { draft = CondFilter() } label: {
                    Text("重置").font(.system(size: 15, weight: .bold)).frame(width: 110, height: 48).background(Theme.white, in: Capsule())
                }.buttonStyle(PressStyle())
                BigButton(title: "查看 \(matches) 个条件", height: 48) {
                    model.filter = draft == CondFilter(field: draft.field) ? nil : draft
                    model.close()
                }
            }
        }
    }

    private func wheel(_ title: String, selection: Binding<Int>, values: [Int], open: Bool) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 12)).foregroundStyle(Theme.muted)
            Picker(title, selection: selection) {
                if open { Text("不限").tag(-1) }
                ForEach(values, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.wheel).frame(height: 120).clipped()
        }
        .frame(maxWidth: .infinity)
    }
}
