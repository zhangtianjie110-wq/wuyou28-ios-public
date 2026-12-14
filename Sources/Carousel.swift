import SwiftUI

/// 左右滑动的大卡片
struct Carousel<Card: View>: View {
    let count: Int
    @Binding var index: Int
    @ViewBuilder var card: (Int) -> Card
    var tapCentered: ((Int) -> Void)?
    var flat = false                        // true：两边不露出别的卡片
    @State private var position: Int?

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: flat ? 32 : 12) {
                        ForEach(0..<count, id: \.self) { i in
                            card(i)
                                .frame(width: max(0, geo.size.width - (flat ? 32 : 92)), height: max(0, geo.size.height - 12))
                                .card(40)
                                .scrollTransition(axis: .horizontal) { content, phase in
                                    content.scaleEffect(flat ? 1 : 1 - 0.16 * abs(phase.value)).opacity(flat ? 1 : 1 - 0.5 * abs(phase.value))
                                }
                                .onTapGesture {
                                    if i == index { tapCentered?(i) }
                                    else { withAnimation { position = i } }
                                }
                                .id(i)
                        }
                    }
                    .scrollTargetLayout()
                    .frame(height: geo.size.height)
                }
                .contentMargins(.horizontal, flat ? 16 : 46, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .onAppear { position = index }
                .onChange(of: position) { _, value in
                    if let value, value != index { index = value; UISelectionFeedbackGenerator().selectionChanged() }
                }
                .onChange(of: index) { _, value in
                    if position != value {
                        if abs((position ?? 0) - value) > 3 { position = value }
                        else { withAnimation { position = value } }
                    }
                }
            }
            dots
        }
    }

    private var dots: some View {
        let shown = min(count, 9)
        let first = max(0, min(index - 4, count - shown))
        return HStack(spacing: 6) {
            ForEach(first..<(first + shown), id: \.self) { i in
                Capsule().fill(i == index ? Theme.blue : Theme.muted.opacity(0.35))
                    .frame(width: i == index ? 18 : 6, height: 6)
                    .scaleEffect(max(0.4, 1 - Double(max(0, abs(i - index) - 1)) * 0.25))
            }
        }
        .frame(height: 8)
        .animation(.spring(duration: 0.3), value: index)
    }
}

struct HeroNumber: View {
    let title: String
    let label: String
    let value: Int
    let pills: [(String, String)]
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 290
            VStack(spacing: 0) {
                Text(title).font(.system(size: 13)).foregroundStyle(Theme.muted)
                Ball(text: label, size: compact ? 60 : 82, hot: true,
                     font: label.count > 2 ? (compact ? 18 : 23) : (compact ? 27 : 34))
                    .padding(.top, compact ? 6 : 12).padding(.bottom, 4)
                Text("\(value)").font(.system(size: compact ? 58 : 84, weight: .bold)).monospacedDigit()
                    .foregroundStyle(Theme.blue).lineLimit(1).minimumScaleFactor(0.4)
                Text("期未出").font(.system(size: 13)).foregroundStyle(Theme.muted)
                HStack(spacing: 8) {
                    ForEach(pills.indices, id: \.self) { i in
                        HStack(spacing: 4) {
                            Text(pills[i].0).font(.system(size: 13)).foregroundStyle(Theme.muted)
                            Text(pills[i].1).font(.system(size: 13, weight: .bold)).monospacedDigit()
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity).padding(.vertical, compact ? 6 : 10)
                        .background(Theme.white, in: Capsule())
                        .shadow(color: .black.opacity(0.07), radius: 5, y: 4)
                    }
                }
                .padding(.top, compact ? 8 : 18)
            }
            .padding(.horizontal, 22)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// 号码球加下面的遗漏数
struct NumberCell: View {
    let label: String
    let value: Int
    let hot: Bool
    let selected: Bool
    var size: CGFloat = 34
    var text: String? = nil                 // 数字太长时用简写
    var body: some View {
        VStack(spacing: 4) {
            Ball(text: label, size: size, hot: hot, font: label.count > 4 ? 11 : label.count > 2 ? 13 : size > 40 ? 18 : 14)
            Text(text ?? "\(value)").font(.system(size: size > 40 ? 15 : 12, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(selected ? Color.white : hot ? Theme.blue : Theme.ink)
                .padding(.horizontal, selected ? 8 : 0).padding(.vertical, selected ? 1 : 0)
                .background { if selected { Capsule().fill(Theme.blue).shadow(color: Theme.blue.opacity(0.3), radius: 5, y: 4) } }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}
