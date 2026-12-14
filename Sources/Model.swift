import SwiftUI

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
    var sum: Int { digits.reduce(0, +) }
    var time: String { String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60) }
    var form: String { (sum >= 14 ? "大" : "小") + (sum % 2 == 0 ? "双" : "单") }
}

func ways(_ sum: Int) -> Int {
    var n = 0
    for a in 0..<10 { for b in 0..<10 { let c = sum - a - b; if c >= 0 && c < 10 { n += 1 } } }
    return n
}

struct Stats {
    let current: Int
    let average: Int
    let count: Int
    let odds: Int
    let maximum: Int
    let gaps: [Int]   // 旧 -> 新，最后一个是当前遗漏
}

enum Sheet: Equatable { case period, count, keypad }
enum Tab: Int, CaseIterable {
    case home, miss, cond, analysis, sim
    var title: String { ["首页", "遗漏", "条件", "分析", "模拟"][rawValue] }
    var icon: String { ["house", "clock.arrow.circlepath", "slider.horizontal.3", "chart.bar", "target"][rawValue] }
}

@MainActor
final class Model: ObservableObject {
    static let history = 3_424_792
    static let interval = 150

    @Published var tab: Tab = .home
    @Published var sheet: Sheet?
    @Published var toast: String?
    @Published var draws: [Draw] = []       // 新的在前
    @Published var seconds = 78
    @Published var drawing = false
    @Published var flashing: [Int]?        // 等待开奖时乱跳的数字
    @Published var rolling: Draw?          // 正在滚进来的结果
    @Published var landed: Int?            // 刚落进列表的期号
    @Published var period = 30
    @Published var count = 50
    @Published var segment = 3
    @Published var numbers = [7, 7, 7]
    @Published var slot = 2
    @Published var starred: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "starred") ?? []) {
        didSet { UserDefaults.standard.set(Array(starred), forKey: "starred") }
    }

    private let firstIssue = 3_651_286
    private var cache: [String: (gaps: [Int], count: Int)] = [:]
    private var clock: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        let shown = ["638", "255", "866", "315", "482", "241", "425", "954", "127", "735", "618", "509"]
        var random = Seeded(state: 28)
        draws = (0..<200).map { i in
            let digits = i < shown.count ? shown[i].map { $0.wholeNumberValue! } : (0..<3).map { _ in Int.random(in: 0...9, using: &random) }
            return Draw(issue: firstIssue - i, minutes: 580 - (i * 5 + 1) / 2, digits: digits)
        }
        let args = ProcessInfo.processInfo.arguments
        var frozen = false
        #if DEBUG
        if let i = args.firstIndex(of: "-shot"), i + 1 < args.count {
            frozen = true
            seconds = 74
            switch args[i + 1] {
            case "ana": tab = .analysis
            case "period": sheet = .period
            case "count": tab = .analysis; sheet = .count
            case "keypad": tab = .analysis; sheet = .keypad
            default: break
            }
        }
        #endif
        if !frozen { start() }
    }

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
    }

    private func runDraw() async {
        let last = draws[0]
        let next = Draw(issue: last.issue + 1, minutes: last.minutes + 3, digits: (0..<3).map { _ in Int.random(in: 0...9) })
        seconds = Model.interval
        if UIAccessibility.isReduceMotionEnabled { draws.insert(next, at: 0); return }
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
        try? await Task.sleep(for: .milliseconds(1500))
        landed = nil
    }

    func show(_ message: String) {
        toastTask?.cancel()
        withAnimation { toast = message }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { withAnimation { toast = nil } }
        }
    }

    var picked: [Int] { Array(numbers.prefix(segment)) }
    var key: String { picked.map { String(format: "%02d", $0) }.joined(separator: " ") }

    func stats() -> Stats {
        let nums = picked
        let p = nums.reduce(1.0) { $0 * Double(ways($1)) / 1000 }
        let odds = nums.reduce(1) { $0 * (1000 / ways($1)) }
        let entry: (gaps: [Int], count: Int)
        if let c = cache[key] {
            entry = c
        } else {
            var random = Seeded(state: nums.reduce(UInt64(1009)) { $0 &* 31 &+ UInt64($1) })
            func gap() -> Int {
                let g = (log(random.unit()) / log1p(-p)).rounded(.up)
                return max(1, Int(min(g, Double(Model.history))))
            }
            let count = Int(Double(Model.history) * p)
            var gaps = [gap()]                                   // 当前遗漏
            for _ in 0..<min(count, 3000) { gaps.append(gap()) } // 历史间隔
            entry = (gaps, count)
            cache[key] = entry
        }
        // 打开后新开的期数计入当前遗漏
        var current = entry.gaps[0]
        let fresh = draws.filter { $0.issue > firstIssue }.reversed().map(\.sum)
        for i in fresh.indices {
            let matched = i + 1 >= nums.count && Array(fresh[(i + 1 - nums.count)...i]) == nums
            current = matched ? 0 : current + 1
        }
        var gaps = Array(entry.gaps.dropFirst().reversed())
        gaps.append(current)
        return Stats(current: current, average: max(1, Int((1 / p).rounded())), count: entry.count,
                     odds: odds, maximum: gaps.max() ?? current, gaps: gaps)
    }
}
