import SwiftUI

struct Condition: Identifiable {
    let nums: [Int]
    var id: String { joinCode(nums) }
    static func group(_ first: Int, three: Bool) -> [Condition] {
        (0..<28).flatMap { b in
            three ? (0..<28).map { Condition(nums: [first, b, $0]) } : [Condition(nums: [first, b])]
        }
    }
    static let two: [Condition] = (0..<28).flatMap { group($0, three: false) }
    static let three: [Condition] = (0..<28).flatMap { group($0, three: true) }
}

/// 同一个首号下面的一组条件
struct CondGroup {
    let first: Int
    let list: [Condition]
    let top: Condition      // 组内遗漏最久的
    let value: Int
    var name: String { String(format: "%02d", first) }
}

/// 七列小格子放不下长数字，用万、亿
func brief(_ v: Int) -> String {
    if v >= 100_000_000 { return String(format: "%.1f亿", Double(v) / 100_000_000) }
    if v >= 100_000 { return "\(Int((Double(v) / 10_000).rounded()))万" }
    return "\(v)"
}

extension Model {
    func value(of c: Condition, field: Int) -> Int {
        let s = summary(c.nums)
        return [s.current, s.average, s.count, s.odds][field]
    }

    /// 0 二串，1 三串，2 收藏
    var conditionPool: [Condition] {
        switch condTab {
        case 0: return Condition.two
        case 1: return Condition.three
        default: return starred.map(parseKey).filter { $0.count > 1 }.map { Condition(nums: $0) }
        }
    }

    func matches(_ c: Condition, _ filter: CondFilter?) -> Bool {
        guard let f = filter else { return true }
        let v = value(of: c, field: f.field)
        return v >= f.low && (f.high < 0 || v <= f.high) && (f.query.isEmpty || c.id.contains(f.query))
    }

    func conditions(_ filter: CondFilter?) -> [Condition] {
        conditionPool.filter { matches($0, filter) }
    }

    /// 三串有两万多个，页面每秒刷新，所以同一期只算一次
    func condGroups(three: Bool) -> [CondGroup] {
        let f = filter
        let key = "\(draws.first?.issue ?? 0)-\(three)-" + (f.map { "\($0.field),\($0.low),\($0.high),\($0.query)" } ?? "")
        if let cache = condCache, cache.key == key { return cache.groups }
        let groups = (0..<28).compactMap { first -> CondGroup? in
            let list = Condition.group(first, three: three).filter { matches($0, f) }
            var top: (Condition, Int)?
            for c in list {
                let current = summary(c.nums).current
                if current > (top?.1 ?? -1) { top = (c, current) }
            }
            return top.map { CondGroup(first: first, list: list, top: $0.0, value: $0.1) }
        }
        condCache = (key, groups)
        return groups
    }

    func openAnalysis(_ c: Condition) {
        numbers = c.nums.count == 2 ? [c.nums[0], c.nums[1], numbers[2]] : c.nums
        segment = c.nums.count
        slot = c.nums.count - 1
        go(tab: .analysis)
    }
}

struct ConditionsView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    @State private var index = 0
    @State private var groupIndex = 0

    var body: some View {
        Group {
            if model.condTab < 2, let first = model.condFirst {
                subPage(first)
            } else {
                mainPage
            }
        }
        .padding(.bottom, bottomSpace)
    }

    private var mainPage: some View {
        VStack(spacing: 10) {
            PageTitle(title: "条件", icon: "ic-sliders-horizontal", active: model.filter != nil, action: { model.open(.filter) })
                .padding(.horizontal, 16)
            SegmentBar(items: ["二串", "三串", "收藏"], selected: model.condTab) {
                model.condTab = $0
                model.condGroup = nil
                model.condFirst = nil
            }
            .padding(.horizontal, 16)
            if model.condTab == 2 {
                favorites
            } else {
                let groups = model.condGroups(three: model.condTab == 1)
                if groups.isEmpty { noMatch } else { overview(groups).id("\(model.condTab)-\(groups.count)") }
            }
        }
    }

    private var noMatch: some View {
        EmptyState(icon: "ic-sliders-horizontal", title: "没有符合的条件", sub: "换一个筛选范围试试", button: "重置筛选") { model.filter = nil }
    }

    private func gridCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(minHeight: 170)
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .card(30)
            .padding(.horizontal, 16)
    }

    // MARK: 首号总览

    private func overview(_ groups: [CondGroup]) -> some View {
        let safe = min(groupIndex, groups.count - 1)
        let lit = Set(groups.sorted { $0.value > $1.value }.prefix(3).map(\.first))
        return Group {
            Carousel(count: groups.count, index: $groupIndex, card: { i in
                groupHero(groups[min(i, groups.count - 1)])
            }, tapCentered: { i in
                enter(groups[min(i, groups.count - 1)])
            }, flat: true)
            gridCard {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 10) {
                        ForEach(Array(groups.enumerated()), id: \.element.first) { i, g in
                            NumberCell(label: g.name, value: g.value, hot: lit.contains(g.first), selected: i == safe, size: 34, text: brief(g.value))
                                .onTapGesture { enter(g) }
                        }
                    }
                    .padding(.horizontal, 4).padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
            }
        }
        .onAppear {
            let coldest = groups.indices.max { groups[$0].value < groups[$1].value } ?? 0
            groupIndex = groups.firstIndex { $0.first == model.condGroup } ?? coldest
        }
        .onChange(of: groupIndex) { _, i in if i < groups.count { model.condGroup = groups[i].first } }
    }

    private func enter(_ g: CondGroup) {
        model.condGroup = g.first
        withAnimation(.easeInOut(duration: 0.25)) { model.condFirst = g.first }
    }

    private func groupHero(_ g: CondGroup) -> some View {
        GeometryReader { geo in
            let compact = geo.size.height < 290
            VStack(spacing: 0) {
                Text("首号 \(g.name) · 组内最冷 \(g.top.id)").font(.system(size: 13)).foregroundStyle(Theme.muted)
                Ball(text: g.name, size: compact ? 60 : 82, hot: true, font: compact ? 24 : 32)
                    .padding(.top, compact ? 6 : 12).padding(.bottom, 4)
                Text(brief(g.value)).font(.system(size: compact ? 58 : 84, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.blue).lineLimit(1).minimumScaleFactor(0.4)
                Text("点下方首号进入，查看该组 \(g.list.count) 个条件").font(.system(size: 13)).foregroundStyle(Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 18)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    // MARK: 子页面

    private func subPage(_ first: Int) -> some View {
        let three = model.condTab == 1
        let list = model.condGroups(three: three).first { $0.first == first }?.list ?? []
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                RoundButton(icon: "ic-chevron-left") { withAnimation(.easeInOut(duration: 0.25)) { model.condFirst = nil } }
                Text(String(format: "%02d 开头", first)).font(.system(size: 28, weight: .heavy))
                Spacer()
                RoundButton(icon: "ic-sliders-horizontal", active: model.filter != nil) { model.open(.filter) }
            }
            .padding(.horizontal, 4).frame(height: 56)
            .padding(.horizontal, 16)
            if list.isEmpty {
                noMatch
            } else {
                gridCard {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 16) {
                            ForEach(list) { c in
                                let s = model.summary(c.nums)
                                NumberCell(label: c.id, value: s.current, hot: s.current > s.average, selected: false, size: three ? 54 : 44)
                                    .onTapGesture { model.openAnalysis(c) }
                            }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 16)
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }

    // MARK: 收藏

    @ViewBuilder private var favorites: some View {
        let list = model.conditions(model.filter)
        if list.isEmpty {
            if model.conditionPool.isEmpty {
                EmptyState(icon: "ic-star", title: "还没有收藏组合", sub: "在分析页点星标收藏的组合会显示在这里", button: "去分析页") { model.go(tab: .analysis) }
            } else {
                noMatch
            }
        } else {
            let safe = min(index, list.count - 1)
            Carousel(count: list.count, index: $index, card: { i in
                let c = list[min(i, list.count - 1)]
                let s = model.summary(c.nums)
                HeroNumber(title: "收藏", label: c.id, value: s.current, pills: [("平均", "\(s.average)"), ("赔率", "\(s.odds)")])
            }, tapCentered: { i in
                model.openAnalysis(list[min(i, list.count - 1)])
            }, flat: true)
            .id("fav-\(list.count)")
            ScrollViewReader { proxy in
                gridCard {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 16) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                                let s = model.summary(c.nums)
                                NumberCell(label: c.id, value: s.current, hot: s.current > s.average, selected: i == safe, size: c.nums.count > 2 ? 54 : 44)
                                    .id(i)
                                    .onTapGesture { index = i }
                            }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 16)
                    }
                    .scrollIndicators(.hidden)
                }
                .onChange(of: safe) { _, value in withAnimation { proxy.scrollTo(value) } }
                .onAppear {
                    index = list.firstIndex { $0.id == model.condCode } ?? 0
                    proxy.scrollTo(index, anchor: .center)
                }
                .onChange(of: index) { _, value in if value < list.count { model.condCode = list[value].id } }
            }
        }
    }
}

struct FilterPanel: View {
    @EnvironmentObject private var model: Model
    @State var draft: CondFilter
    @State private var values: [Int] = []       // 滚轮可选值
    @State private var matches = 0

    var body: some View {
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
        .onAppear { loadValues(); matches = model.conditions(draft).count }
        .onChange(of: draft.field) { _, _ in loadValues() }
        .onChange(of: draft) { _, value in matches = model.conditions(value).count }
    }

    /// 三串的取值太多，滚轮最多放 300 档
    private func loadValues() {
        let all = Set(model.conditionPool.map { model.value(of: $0, field: draft.field) }).sorted()
        let step = max(1, all.count / 300)
        values = stride(from: 0, to: all.count, by: step).map { all[$0] }
        if let last = all.last, values.last != last { values.append(last) }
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
