import SwiftUI
import CryptoKit
import UserNotifications

/// 可复现的随机数：同一组号码每次算出来一样
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { (Double(next() >> 11) + 0.5) / 9007199254740992.0 }
}

struct Draw: Identifiable, Equatable {
    let issue: Int
    let minutes: Int
    let digits: [Int]
    var id: Int { issue }
    var sum: Int { digits[0] + digits[1] + digits[2] }
    var time: String { let m = ((minutes % 1440) + 1440) % 1440; return String(format: "%02d:%02d", m / 60, m % 60) }
    var form: String { (sum >= 14 ? "大" : "小") + (sum % 2 == 0 ? "双" : "单") }
}

let waysTable: [Int] = (0..<28).map { s in
    var n = 0
    for a in 0..<10 { for b in 0..<10 { let c = s - a - b; if c >= 0 && c < 10 { n += 1 } } }
    return n
}
func ways(_ sum: Int) -> Int { waysTable[sum] }
func oddsOf(_ nums: [Int]) -> Int { nums.reduce(1) { $0 * (1000 / ways($1)) } }
func joinCode(_ nums: [Int]) -> String { nums.map { String(format: "%02d", $0) }.joined() }
func joinKey(_ nums: [Int]) -> String { nums.map { String(format: "%02d", $0) }.joined(separator: " ") }
func parseKey(_ key: String) -> [Int] { key.split(separator: " ").compactMap { Int($0) } }
func money(_ value: Double, sign: Bool = true) -> String {
    let v = (value * 100).rounded() / 100
    var text = String(format: "%.2f", abs(v))
    while text.hasSuffix("0") { text.removeLast() }
    if text.hasSuffix(".") { text.removeLast() }
    if v < 0 { return "−" + text }
    return sign && v > 0 ? "+" + text : text
}

struct Summary { let current: Int; let average: Int; let count: Int; let odds: Int }
struct Stats { let current: Int; let average: Int; let count: Int; let odds: Int; let maximum: Int; let gaps: [Int] }
struct MissItem: Identifiable { let id: Int; let current: Int; let average: Int; let maximum: Int }

struct SimTask: Codable, Identifiable {
    var id: Int
    var nums: [Int]
    var done = 0
    var total: Int
    var stake: Double
    var profit: Double = 0
    var running = true
    var ended: Bool { done >= total }
}

struct Message: Codable, Identifiable {
    var id = UUID()
    var code: String?          // nil = 系统消息
    var title: String
    var detail: String
    var date = Date()
    var unread = true
}

/// 条件筛选：当前倍数、上次倍数、实际赔率、出现占比（四项同时生效）
struct CondFilter: Codable, Equatable {
    var tab = 0                 // 面板里打开的是哪一项
    var curLo = 0.0
    var curHi: Double?          // nil = 不限
    var lastLo = 0.0
    var lastHi: Double?
    var oddLo = 1000.0
    var oddHi: Double?
    var shareK = 2.5            // 统计倍数
    var shareP: Double?         // 最低占比（%）

    var isOn: Bool {
        curLo != 0 || curHi != nil || lastLo != 0 || lastHi != nil || oddLo != 1000 || oddHi != nil || shareP != nil
    }
}

enum Sheet: Equatable { case period, count, keypad, filter, edit, remind, password, logout, simNew, simEdit, calendar }
enum Screen: Equatable { case tabs, me, favs, about, feedback, messages }
enum Tab: Int, CaseIterable {
    case home, miss, cond, analysis, sim
    var title: String { ["首页", "遗漏", "条件", "分析", "模拟"][rawValue] }
    var icon: String { ["ic-house", "ic-history", "ic-sliders-horizontal", "ic-chart-column", "ic-sim"][rawValue] }
}

private let store = UserDefaults.standard
private func load<T: Decodable>(_ key: String, _ fallback: T) -> T {
    guard let data = store.data(forKey: key), let value = try? JSONDecoder().decode(T.self, from: data) else { return fallback }
    return value
}
private func save<T: Encodable>(_ key: String, _ value: T) {
    store.set(try? JSONEncoder().encode(value), forKey: key)
}

@MainActor
final class Model: ObservableObject {
    static let history = 3_424_792
    static let interval = 150
    static let base = 3_651_286

    @Published var tab: Tab = .home
    @Published var screen: Screen = .tabs
    @Published var sheet: Sheet?
    @Published var toast: String?
    @Published var loggedIn = false
    @Published var registering = false

    @Published var draws: [Draw] = []       // 新的在前
    @Published var seconds = 78
    @Published var drawing = false
    @Published var flashing: [Int]?
    @Published var rolling: Draw?
    @Published var landed: Int?
    @Published var period: Int = load("period", 20) { didSet { save("period", period) } }
    @Published var count: Int = load("count", 100) { didSet { save("count", count) } }   // 0 = 全部

    var popFrom: CGPoint?                   // 次数/期数弹窗从哪个按钮弹出来
    @Published var segment = 3
    @Published var numbers = [7, 7, 7]
    @Published var slot = 2
    @Published var starred: [String] = load("starred2", []) { didSet { save("starred2", starred) } }

    @Published var missSel: Int?            // nil = 倍数最高的那个
    @Published var condHomeKind = 0         // 0 全部 1 二串 2 三串
    @Published var condHomeSel: String?
    @Published var condAll = false          // 子页面「全部条件」
    @Published var condKind = 0
    @Published var condFirst = 3
    @Published var condQuery = ""
    @Published var condDir: Int = load("condDir", -1) { didSet { save("condDir", condDir) } }   // -1 从高到低
    @Published var filter: CondFilter? = load("filter", nil) { didSet { save("filter", filter) } }
    var condCache: [String: [Condition]] = [:]

    @Published var tasks: [SimTask] = load("tasks", []) { didSet { save("tasks", tasks) } }
    @Published var ledger: [String: Double] = load("ledger", [:]) { didSet { save("ledger", ledger) } }
    @Published var selectedTask = 0
    @Published var newNumbers = [7, 14, 21]

    @Published var messages: [Message] = load("messages", [Message(title: "系统消息", detail: "消息中心已支持分类查看")]) {
        didSet { save("messages", messages) }
    }
    @Published var nickname = store.string(forKey: "nickname") ?? "无忧" { didSet { store.set(nickname, forKey: "nickname") } }
    @Published var avatar: Data? = store.data(forKey: "avatar") { didSet { store.set(avatar, forKey: "avatar") } }
    @Published var theme = store.string(forKey: "theme") ?? "auto" { didSet { store.set(theme, forKey: "theme") } }
    @Published var remindHit = store.bool(forKey: "remindHit") { didSet { store.set(remindHit, forKey: "remindHit") } }
    @Published var remindSound = store.object(forKey: "remindSound") as? Bool ?? true { didSet { store.set(remindSound, forKey: "remindSound") } }
    @Published var remindQuiet = store.bool(forKey: "remindQuiet") { didSet { store.set(remindQuiet, forKey: "remindQuiet") } }

    @Published var remindLock = store.bool(forKey: "remindLock") { didSet { store.set(remindLock, forKey: "remindLock") } }

    private var gapCache: [String: [Int]] = [:]
    private var missCache: (issue: Int, sums: [MissItem])?
    private var clock: Task<Void, Never>?
    private var simClock: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        let shown = ["638", "255", "866", "315", "482", "241", "425", "954", "127", "735", "618", "509"]
        var random = Seeded(state: 28)
        draws = (0..<20000).map { i in
            let digits = i < shown.count ? shown[i].map { $0.wholeNumberValue! } : (0..<3).map { _ in Int.random(in: 0...9, using: &random) }
            return Draw(issue: Model.base - i, minutes: 580 - (i * 5 + 1) / 2, digits: digits)
        }
        loggedIn = store.double(forKey: "sessionUntil") > Date().timeIntervalSince1970
        selectedTask = tasks.first?.id ?? 0
        var frozen = false
        #if DEBUG
        frozen = applyShot()
        #endif
        if !frozen { start() }
    }

    // MARK: 通知

    /// 第一次进首页时用系统自带的框问通知权限（iOS 只会弹这一次）
    func askNotification() async {
        #if DEBUG
        // 打包截图时不弹，只有 notify 这一张例外
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-shot") && !args.contains("notify") { return }
        #endif
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        if (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true { remindHit = true }
    }

    // MARK: 开奖

    private func start() {
        clock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                if self.drawing { continue }
                if self.seconds > 0 { self.seconds -= 1 }
                if self.seconds == 0 { await self.runDraw() }
            }
        }
        simClock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                self?.runSimulation()
            }
        }
    }

    private func runDraw() async {
        let last = draws[0]
        let next = Draw(issue: last.issue + 1, minutes: last.minutes + 3, digits: (0..<3).map { _ in Int.random(in: 0...9) })
        seconds = Model.interval
        if UIAccessibility.isReduceMotionEnabled { draws.insert(next, at: 0); announce(next); return }
        drawing = true
        for _ in 0..<20 {                      // 1.8 秒：号码乱跳
            flashing = [Int.random(in: 0...9), Int.random(in: 0...9), Int.random(in: 0...9), Int.random(in: 0...27)]
            try? await Task.sleep(for: .milliseconds(90))
        }
        rolling = next                         // 2.5 秒：结果从左滚入，和值先到
        flashing = nil
        try? await Task.sleep(for: .milliseconds(2500))
        landed = next.issue
        draws.insert(next, at: 0)
        rolling = nil
        drawing = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        announce(next)
        try? await Task.sleep(for: .milliseconds(1500))
        landed = nil
    }

    /// 收藏的组合开出时记一条消息
    private func announce(_ draw: Draw) {
        for key in starred {
            let nums = parseKey(key)
            guard !nums.isEmpty, draws.prefix(nums.count).reversed().map(\.sum) == nums else { continue }
            let code = joinCode(nums)
            let detail = nums.map(String.init).joined(separator: " - ") + " · 第 \(draw.issue) 期"
            messages.insert(Message(code: code, title: "\(code) 收藏开奖", detail: detail), at: 0)
            let hour = Calendar.current.component(.hour, from: Date())
            if remindHit && !(remindQuiet && (hour >= 23 || hour < 8)) {
                show("收藏组合 \(code) 开出了")
                if remindSound { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            }
        }
    }

    func show(_ message: String) {
        toastTask?.cancel()
        withAnimation { toast = message }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { withAnimation { toast = nil } }
        }
    }

    func open(_ s: Sheet) { withAnimation(.spring(duration: 0.35)) { sheet = s } }
    func close() { withAnimation(.spring(duration: 0.3)) { sheet = nil } }
    func go(_ s: Screen) { withAnimation(.easeInOut(duration: 0.25)) { screen = s; sheet = nil } }
    func go(tab t: Tab) { withAnimation(.spring(duration: 0.35, bounce: 0.25)) { screen = .tabs; tab = t; sheet = nil } }

    // MARK: 统计

    var picked: [Int] { Array(numbers.prefix(segment)) }
    var key: String { joinKey(picked) }

    private func chance(_ nums: [Int]) -> Double { nums.reduce(1.0) { $0 * Double(ways($1)) / 1000 } }
    private func generator(_ nums: [Int]) -> Seeded { Seeded(state: nums.reduce(UInt64(1009)) { $0 &* 31 &+ UInt64($1) }) }
    private func gap(_ random: inout Seeded, _ p: Double) -> Int {
        let g = (log(random.unit()) / log1p(-p)).rounded(.up)
        return max(1, Int(min(g, Double(Model.history))))
    }

    /// 二串、三串：打开后新开的期数计入当前遗漏
    private func advance(_ start: Int, _ nums: [Int]) -> Int {
        guard draws[0].issue > Model.base else { return start }
        let fresh = draws.prefix(draws[0].issue - Model.base).reversed().map(\.sum)
        var current = start
        for i in fresh.indices {
            let matched = i + 1 >= nums.count && Array(fresh[(i + 1 - nums.count)...i]) == nums
            current = matched ? 0 : current + 1
        }
        return current
    }

    func summary(_ nums: [Int]) -> Summary {
        let p = chance(nums)
        let average = max(1, Int((1 / p).rounded()))
        if nums.count == 1 {
            let item = missItems()[nums[0]]
            return Summary(current: item.current, average: average, count: Int(Double(draws.count) * p), odds: oddsOf(nums))
        }
        var random = generator(nums)
        return Summary(current: advance(gap(&random, p), nums), average: average,
                       count: Int(Double(Model.history) * p), odds: oddsOf(nums))
    }

    func stats(_ nums: [Int]) -> Stats {
        let s = summary(nums)
        var gaps: [Int]
        if nums.count == 1 {
            gaps = []
            var previous: Int?
            for (i, d) in draws.reversed().enumerated() where d.sum == nums[0] {
                if let previous { gaps.append(i - previous) }
                previous = i
            }
        } else {
            let key = joinKey(nums)
            if let cached = gapCache[key] {
                gaps = cached
            } else {
                let p = chance(nums)
                var random = generator(nums)
                _ = gap(&random, p)
                gaps = (0..<min(s.count, 30000)).map { _ in gap(&random, p) }.reversed()
                gapCache[key] = gaps
            }
        }
        gaps.append(s.current)
        return Stats(current: s.current, average: s.average, count: nums.count == 1 ? gaps.count - 1 : s.count,
                     odds: s.odds, maximum: gaps.max() ?? s.current, gaps: gaps)
    }

    /// 上一次完整出现间隔，以及间隔不超过 k 倍平均的占比（取最近 100 次）
    func lastGap(_ nums: [Int]) -> Int {
        let p = chance(nums)
        var random = generator(nums)
        _ = gap(&random, p)
        return gap(&random, p)
    }
    func share(_ nums: [Int], within k: Double) -> Double {
        let p = chance(nums)
        let limit = k / p
        var random = generator(nums)
        _ = gap(&random, p)
        var hit = 0
        for _ in 0..<100 where Double(gap(&random, p)) <= limit { hit += 1 }
        return Double(hit)
    }

    func missItems() -> [MissItem] {
        if let c = missCache, c.issue == draws[0].issue { return c.sums }
        func build(_ size: Int, _ bucket: (Int) -> Int, _ p: (Int) -> Double) -> [MissItem] {
            var current = Array(repeating: -1, count: size)
            var maximum = Array(repeating: 0, count: size)
            var last = Array(repeating: -1, count: size)
            for (i, d) in draws.enumerated() {
                let b = bucket(d.sum)
                if current[b] < 0 { current[b] = i; maximum[b] = i }
                else { maximum[b] = max(maximum[b], i - last[b]) }
                last[b] = i
            }
            return (0..<size).map {
                MissItem(id: $0, current: current[$0] < 0 ? draws.count : current[$0],
                         average: max(1, Int((1 / p($0)).rounded())), maximum: current[$0] < 0 ? draws.count : maximum[$0])
            }
        }
        let sums = build(28, { $0 }, { Double(ways($0)) / 1000 })
        missCache = (draws[0].issue, sums)
        return sums
    }

    // MARK: 跳转

    /// 带着这组号码去分析页
    func analyse(_ nums: [Int]) {
        for (i, n) in nums.enumerated() { numbers[i] = n }
        segment = nums.count
        slot = nums.count - 1
        go(tab: .analysis)
    }

    /// 带着这组号码去模拟页并打开「开始模拟」
    func simulate(_ nums: [Int]) {
        newNumbers = nums
        go(tab: .sim)
        open(.simNew)
    }

    // MARK: 收藏

    func toggleStar(_ nums: [Int]? = nil) {
        let key = joinKey(nums ?? picked)
        if let i = starred.firstIndex(of: key) { starred.remove(at: i); show("已取消收藏") }
        else { starred.append(key); show("已收藏组合 \(key)") }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    // MARK: 模拟

    nonisolated static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    var task: SimTask? { tasks.first { $0.id == selectedTask } ?? tasks.first }

    private func runSimulation() {
        var list = tasks
        var change = 0.0
        var played = false
        for i in list.indices where list[i].running && !list[i].ended {
            let t = list[i]
            let hit = t.nums.allSatisfy { Int.random(in: 0..<1000) < ways($0) }   // 每一关各开一次
            let delta = hit ? t.stake * Double(oddsOf(t.nums)) - t.stake : -t.stake
            list[i].done += 1
            list[i].profit += delta
            if list[i].ended { list[i].running = false }
            change += delta
            played = true
            if hit { show("\(joinCode(t.nums)) 全部中了"); UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
        guard played else { return }
        tasks = list
        ledger[Model.dayKey(Date()), default: 0] += change
    }

    /// 同一组号码只有一个任务，再次开始就用新设置重新跑
    func startTask(stake: Double, rounds: Int) {
        let nums = newNumbers
        if let i = tasks.firstIndex(where: { $0.nums == nums }) {
            tasks[i] = SimTask(id: tasks[i].id, nums: nums, total: rounds, stake: stake)
            selectedTask = tasks[i].id
            show("\(joinCode(nums)) 重新开始")
        } else {
            let id = (tasks.map(\.id).max() ?? 0) + 1
            tasks.append(SimTask(id: id, nums: nums, total: rounds, stake: stake))
            selectedTask = id
            show("\(joinCode(nums)) 开始模拟")
        }
        close()
    }

    // MARK: 账号（只存在本机）

    private func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private var accounts: [String: String] {
        get { load("accounts", ["demo": digest("demo1234")]) }
        set { save("accounts", newValue) }
    }
    var username: String { store.string(forKey: "username") ?? "demo" }

    func login(_ name: String, _ password: String, remember: Bool) {
        let name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || password.isEmpty { return show("请输入账号和密码") }
        if accounts[name] != digest(password) { return show("账号或密码不对") }
        store.set(name, forKey: "username")
        store.set(remember ? Date().timeIntervalSince1970 + 7 * 86400 : 0, forKey: "sessionUntil")
        withAnimation { loggedIn = true; screen = .tabs; tab = .home }
    }
    func register(_ name: String, _ password: String, _ again: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return show("请设置账号") }
        if accounts[name] != nil { return show("这个账号已经注册过") }
        if password.count < 6 { return show("密码至少 6 位") }
        if password != again { return show("两次输入的密码不一致") }
        var all = accounts
        all[name] = digest(password)
        accounts = all
        show("注册成功，请登录")
        withAnimation { registering = false }
    }
    func changePassword(_ old: String, _ new: String, _ again: String) {
        if old.isEmpty { return show("请输入原密码") }
        if accounts[username] != digest(old) { return show("原密码不对") }
        if new.count < 6 { return show("新密码至少 6 位") }
        if new != again { return show("两次输入的新密码不一致") }
        var all = accounts
        all[username] = digest(new)
        accounts = all
        close()
        show("密码已修改")
    }
    func logout() {
        store.set(0, forKey: "sessionUntil")
        withAnimation { loggedIn = false; sheet = nil; screen = .tabs }
    }

    #if DEBUG
    /// 打包时给每个页面截图用
    private func applyShot() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return false }
        let name = args[i + 1]
        loggedIn = name != "login" && name != "reg"
        registering = name == "reg"
        seconds = 74
        let tabs: [String: Tab] = ["home": .home, "period": .home, "miss": .miss, "cond": .cond, "filter": .cond,
                                   "ana": .analysis, "count": .analysis, "keypad": .analysis, "sim": .sim,
                                   "simtask": .sim, "simnew": .sim, "simedit": .sim, "calendar": .sim]
        if let t = tabs[name] { tab = t }
        if name == "cond3" { tab = .cond; condHomeKind = 2 }
        if name == "condall" { tab = .cond; condAll = true }
        if name == "condsearch" { tab = .cond; condAll = true; condQuery = "0315" }
        if name == "filter" { condAll = true }
        count = 100; period = 20; filter = nil; condDir = -1
        let screens: [String: Screen] = ["me": .me, "favs": .favs, "about": .about, "fb": .feedback, "msg": .messages,
                                         "edit": .me, "remind": .me, "pwd": .me, "logout": .me]
        if let s = screens[name] { screen = s }
        let sheets: [String: Sheet] = ["period": .period, "count": .count, "keypad": .keypad, "filter": .filter,
                                       "simnew": .simNew, "simedit": .simEdit, "calendar": .calendar,
                                       "edit": .edit, "remind": .remind, "pwd": .password, "logout": .logout]
        if let s = sheets[name] { sheet = s }
        starred = name == "sim" ? [] : ["03 15", "04 07", "07 07 07"]
        tasks = ["simtask", "simedit"].contains(name) ? [SimTask(id: 1, nums: [7, 14, 21], done: 12, total: 50, stake: 0.5, profit: -6)] : []
        selectedTask = 1
        return true
    }
    #endif
}
