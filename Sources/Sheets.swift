import SwiftUI

struct SheetLayer: View {
    @EnvironmentObject private var model: Model
    let sheet: Sheet
    var body: some View {
        ZStack {
            Color.black.opacity(0.22).ignoresSafeArea().onTapGesture { close() }
            switch sheet {
            case .period:
                CounterPanel(title: "显示期数", unit: "期", value: $model.period, done: close)
                    .padding(.horizontal, 36).transition(.scale(scale: 0.9).combined(with: .opacity))
            case .count:
                CounterPanel(title: "显示次数", unit: "次", value: $model.count, done: close)
                    .padding(.horizontal, 36).transition(.scale(scale: 0.9).combined(with: .opacity))
            case .keypad:
                VStack {
                    Spacer()
                    Keypad(draft: model.picked, current: min(model.slot, model.segment - 1), close: close)
                        .padding(.horizontal, 8).padding(.bottom, 8)
                }
                .ignoresSafeArea(edges: .bottom)
                .transition(.move(edge: .bottom))
            }
        }
    }
    private func close() { withAnimation(.spring(duration: 0.3)) { model.sheet = nil } }
}

struct CounterPanel: View {
    let title: String
    let unit: String
    @Binding var value: Int
    let done: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.system(size: 12)).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(value)").font(.system(size: 66, weight: .heavy)).monospacedDigit().contentTransition(.numericText())
                Text(unit).font(.system(size: 17, weight: .bold))
            }.foregroundStyle(Theme.blue)
            HStack(spacing: 7) {
                ForEach([10, 30, 50, 100, 200], id: \.self) { n in
                    Button {
                        withAnimation { value = n }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text("\(n)").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(value == n ? Color.white : Theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background { if value == n { Capsule().fill(Theme.blueFill) } else { Capsule().fill(Theme.white.opacity(0.7)) } }
                    }.buttonStyle(PressStyle())
                }
            }
            BigButton(title: "完成", height: 48, action: done).padding(.top, 6)
        }
        .padding(16).padding(.top, 8)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 56, style: .continuous))
    }
}

struct Keypad: View {
    @EnvironmentObject private var model: Model
    @State var draft: [Int]
    @State var current: Int
    let close: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Capsule().fill(Theme.muted.opacity(0.4)).frame(width: 36, height: 5)
            HStack {
                Text("选择号码").font(.system(size: 19, weight: .bold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 16, weight: .medium)).frame(width: 30, height: 30) }
                    .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                ForEach(draft.indices, id: \.self) { i in
                    Button { current = i } label: {
                        HStack(spacing: 8) {
                            Text("号\(i + 1)").font(.system(size: 11)).foregroundStyle(Theme.muted)
                            Text(String(format: "%02d", draft[i])).font(.system(size: 21, weight: .bold)).foregroundStyle(Theme.blue)
                        }
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(Theme.white, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.blue, lineWidth: current == i ? 2 : 0))
                    }.buttonStyle(.plain)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 12) {
                ForEach(0...27, id: \.self) { n in
                    Button {
                        draft[current] = n
                        if current < draft.count - 1 { current += 1 }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text(String(format: "%02d", n)).font(.system(size: 15, weight: .bold)).monospacedDigit()
                            .foregroundStyle(draft[current] == n ? Color.white : Theme.blue)
                            .frame(width: 44, height: 44)
                            .background { if draft[current] == n { Circle().fill(Theme.blueFill) } else { Circle().fill(Theme.white) } }
                            .shadow(color: .black.opacity(0.10), radius: 5, y: 4)
                    }.buttonStyle(PressStyle())
                }
            }
            BigButton(title: "统计组合", height: 48) {
                for (i, v) in draft.enumerated() { model.numbers[i] = v }
                close()
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 24)
        .glassEffect(.regular.tint(Theme.white.opacity(0.6)), in: RoundedRectangle(cornerRadius: 40, style: .continuous))
    }
}
