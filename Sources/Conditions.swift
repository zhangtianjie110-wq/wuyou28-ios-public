import SwiftUI

/// 一个条件（二串或三串组合）在当期的数值
struct Condition: Identifiable {
    let nums: [Int]
    let id: String          // 条件编号
    let current: Int        // 当前遗漏
    let average: Int
    var multiple: Double { Double(current) / Double(average) }
    var multipleText: String { String(format: "%.1f倍", (multiple * 10).rounded() / 10) }
}

private let twoDigits = (0..<28).map { String(format: "%02d", $0) }

extension Model {
    /// kind：0 全部 1 二串 2 三串；first 为 nil 时包含所有首号
    private func condNumbers(kind: Int, first: Int?) -> [[Int]] {
        let firsts = first.map { [$0] } ?? Array(0..<28)
        var out: [[Int]] = []
        if kind != 2 { for a in firsts { for b in 0..<28 { out.append([a, b]) } } }
        if kind != 1 { for a in firsts { for b in 0..<28 { for c in 0..<28 { out.append([a, b, c]) } } } }
        return out
    }

    private func condition(_ nums: [Int]) -> Condition {
        let s = summary(nums)
        return Condition(nums: nums, id: nums.map { twoDigits[$0] }.joined(), current: s.current, average: s.average)
    }

    private func matches(_ c: Condition, _ f: CondFilter?) -> Bool {
        guard let f, f.isOn else { return true }
        func inRange(_ v: Double, _ lo: Double, _ hi: Double?, _ base: Double) -> Bool {
            (lo == base && hi == nil) || (v >= lo && v <= (hi ?? .infinity))
        }
        if !inRange(c.multiple, f.curLo, f.curHi, 0) { return false }
        if f.lastLo != 0 || f.lastHi != nil,
           !inRange(Double(lastGap(c.nums)) / Double(c.average), f.lastLo, f.lastHi, 0) { return false }
        if !inRange(Double(oddsOf(c.nums)), f.oddLo, f.oddHi, 1000) { return false }
        if let least = f.shareP, share(c.nums, within: f.shareK) < least { return false }
        return true
    }

    private func cached(_ key: String, _ build: () -> [Condition]) -> [Condition] {
        if let list = condCache[key] { return list }
        if condCache.count > 6 { condCache = [:] }
        let list = build()
        condCache[key] = list
        return list
    }

    /// 当前分类、首号、搜索下的条件（还没筛选、没排序）。kind 3 = 收藏
    private func pool() -> [Condition] {
        let digits = condQuery.filter(\.isNumber)
        if !condQuery.isEmpty && digits.isEmpty { return [] }
        let first = condQuery.isEmpty ? condFirst : nil      // 有搜索时跨全部首号找
        if condKind == 3 {
            // 长按收藏的、分析页点星标的，都在这里
            let list = starred.map(parseKey).filter { !$0.isEmpty && (first == nil || $0[0] == first) }.map(condition)
            return digits.isEmpty ? list : list.filter { $0.id.contains(digits) }
        }
        return cached("pool-\(draws.first?.issue ?? 0)-\(condKind)-\(first ?? -1)-\(digits)") {
            let list = condNumbers(kind: condKind, first: first).map(condition)
            return digits.isEmpty ? list : list.filter { $0.id.contains(digits) }
        }
    }

    /// 页面内容变了没有（网格靠它决定要不要重画）
    var condListKey: String {
        let f = filter.map { "\($0.curLo),\($0.curHi ?? -1),\($0.lastLo),\($0.lastHi ?? -1),\($0.oddLo),\($0.oddHi ?? -1),\($0.shareK),\($0.shareP ?? -1)" } ?? ""
        return "\(draws.first?.issue ?? 0)-\(condKind)-\(condFirst ?? -1)-\(condQuery)-\(condDir)-\(f)-\(starred.joined(separator: ","))"
    }

    func allConditions() -> [Condition] {
        cached("all-" + condListKey) {
            let list = pool().filter { matches($0, filter) }
            return list.sorted { condDir < 0 ? $0.multiple > $1.multiple : $0.multiple < $1.multiple }
        }
    }

    func conditionCount(_ draft: CondFilter) -> Int {
        pool().filter { matches($0, draft) }.count
    }
}

/// 条件页（只有一页）：搜索、全部/二串/三串/收藏、首号、四列网格；点号码进分析页
struct ConditionsView: View {
    @EnvironmentObject private var model: Model
    let bottomSpace: CGFloat
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 10) {
            header
            if model.condKind == 3 && model.starred.isEmpty {
                kinds
                EmptyState(icon: "ic-star", title: "还没有收藏组合", sub: "在分析页点星标收藏的组合\n会出现在这里", button: "去分析页") { model.go(tab: .analysis) }
            } else {
                search
                kinds
                firstPicker
                CondGrid(key: model.condListKey, place: "\(model.condKind)-\(model.condFirst ?? -1)-\(model.condDir)-\(model.condQuery)", list: model.allConditions(), model: model) { c in
                    typing = false
                    model.analyse(c.nums)
                }
                .equatable()
            }
        }
        .padding(.bottom, bottomSpace)
    }

    private var kinds: some View {
        SegmentBar(items: ["全部", "二串", "三串", "收藏"], selected: model.condKind) { model.condKind = $0 }
            .padding(.horizontal, 16)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("条件").font(.system(size: 28, weight: .heavy))
            Spacer(minLength: 0)
            RoundButton(icon: "ic-sliders-horizontal", active: model.filter?.isOn == true) { typing = false; model.open(.filter) }
            RoundButton(icon: "ic-arrow-down-up", flip: model.condDir > 0) {
                model.condDir = -model.condDir
                model.show(model.condDir < 0 ? "遗漏倍数从高到低" : "遗漏倍数从低到高")
            }
        }
        .frame(height: 56)
        .padding(.horizontal, 20)
    }

    private var search: some View {
        HStack(spacing: 8) {
            Icon("ic-search", 18).foregroundStyle(Theme.muted)
            TextField("搜索条件编号，如 0315", text: $model.condQuery)
                .font(.system(size: 15)).keyboardType(.numberPad).focused($typing)
                .onChange(of: model.condQuery) { _, q in
                    let clean = String(q.filter { !$0.isWhitespace }.prefix(6))
                    if clean != q { model.condQuery = clean }
                }
            if !model.condQuery.isEmpty {
                Button { model.condQuery = ""; typing = false } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                        .frame(width: 28, height: 28)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).frame(height: 44).card(22)
        .padding(.horizontal, 16)
    }

    /// 首号左右滑；点一下只看这个首号，再点一下看全部
    private var firstPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(0..<28, id: \.self) { i in
                        Ball(text: twoDigits[i], size: 38, hot: i == model.condFirst, font: 13)
                            .id(i)
                            .onTapGesture {
                                model.condFirst = model.condFirst == i ? nil : i
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            .mask(HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 16)
            })
            .opacity(model.condQuery.isEmpty ? 1 : 0.35)
            .padding(.vertical, -8)
            .onAppear { if let first = model.condFirst { proxy.scrollTo(first, anchor: .center) } }
        }
    }
}

/// 四列网格。条件很多，单独成一个视图：倒计时每秒跳动时不用跟着重算
private struct CondGrid: View, Equatable {
    let key: String
    let place: String           // 换了分类、首号、排序、搜索才回到顶部（收藏不回）
    let list: [Condition]
    let model: Model
    let pick: (Condition) -> Void

    nonisolated static func == (a: CondGrid, b: CondGrid) -> Bool { a.key == b.key }

    var body: some View {
        Group {
            if list.isEmpty {
                Text("没有符合的条件").font(.system(size: 14)).foregroundStyle(Theme.muted)
                    .padding(.top, 70)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 4), spacing: 0) {
                        ForEach(list) { c in
                            let hot = c.current > c.average
                            VStack(spacing: 3) {
                                Ball(text: c.id, size: 38, hot: hot, font: c.id.count > 4 ? 9 : 12)
                                Text(c.multipleText).font(.system(size: 13, weight: .bold)).monospacedDigit()
                                    .foregroundStyle(hot ? Theme.blue : Theme.ink)
                            }
                            .frame(maxWidth: .infinity).frame(height: 74)
                            .contentShape(Rectangle())
                            .onTapGesture { pick(c) }
                            .comboMenu(c.nums, model: model)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
                .id(place)
            }
        }
        .frame(minHeight: 120)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .card(30)
        .padding(.horizontal, 16)
    }
}
