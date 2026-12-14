import SwiftUI
import PhotosUI

struct Avatar: View {
    @EnvironmentObject private var model: Model
    let size: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Theme.white, Color(0xdfe3ec, 0x2a2d36)], center: UnitPoint(x: 0.34, y: 0.26),
                                         startRadius: 0, endRadius: size * 0.8))
            if let data = model.avatar, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill().clipShape(Circle())
            } else {
                Smile().stroke(Theme.ink, style: StrokeStyle(lineWidth: size / 12, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.14), radius: size / 7, y: size / 8)
    }
}

struct Smile: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.width * x, y: r.height * y) }
        var path = Path()
        path.move(to: p(0.27, 0.37)); path.addLine(to: p(0.27, 0.50))
        path.move(to: p(0.73, 0.37)); path.addLine(to: p(0.73, 0.50))
        path.move(to: p(0.30, 0.67)); path.addQuadCurve(to: p(0.70, 0.67), control: p(0.50, 0.90))
        return path
    }
}

struct MeView: View {
    @EnvironmentObject private var model: Model

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "我的", back: { model.go(tab: .home) }) {
                RoundButton(icon: "ic-pencil") { model.open(.edit) }
            }
            GeometryReader { geo in
                let small = geo.size.height < 600          // 小屏手机卡片和头像缩一点
                let cell: CGFloat = small ? 112 : 136
                let face: CGFloat = small ? 104 : 132
                // 退出登录固定在底部；头像昵称和四张卡片整体上移，屏幕矮时少移一些
                let free = geo.size.height - (cell * 2 + 14) - 54 - 40 - 12
                let up = max(0, min(54, (free - (face + 57)) / 2))
                VStack(spacing: 14) {
                    VStack(spacing: 14) {
                        Avatar(size: face)
                        Text(model.nickname).font(.system(size: 36, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.bottom, up * 2)          // 只挪内容，点击区域不盖住标题栏
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { model.open(.edit) }
                    VStack(spacing: 14) {
                        HStack(spacing: 14) {
                            tile("ic-user", "账号", "10028", height: cell)
                            tile("ic-tag", "昵称", model.nickname, height: cell) { model.open(.edit) }
                        }
                        HStack(spacing: 14) {
                            tile("ic-bell", "后台通知", model.remindHit ? "已开启" : "未开启", on: model.remindHit, height: cell) {
                                model.remindHit.toggle()
                                model.show(model.remindHit ? "演示：已开启后台通知" : "已关闭后台通知")
                            }
                            tile("ic-moon", "深色模式", ["auto": "跟随系统", "light": "关", "dark": "开"][model.theme] ?? "",
                                 on: model.theme == "dark", height: cell) {
                                model.theme = ["auto": "dark", "dark": "light", "light": "auto"][model.theme] ?? "auto"
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .offset(y: -up * 50 / 54)
                    Button { model.open(.logout) } label: {
                        Text("退出登录").font(.system(size: 16, weight: .bold)).foregroundStyle(Color(0xe5362c, 0xff6b62))
                            .frame(maxWidth: .infinity).frame(height: 54).card(27)
                    }.buttonStyle(PressStyle())
                    .padding(.horizontal, 10).padding(.top, 12)
                }
                .padding(.horizontal, 16).padding(.bottom, 12)
            }
        }
    }

    private func tile(_ icon: String, _ title: String, _ value: String, on: Bool = false, height: CGFloat,
                      action: (() -> Void)? = nil) -> some View {
        Button {
            guard let action else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            VStack(spacing: height < 120 ? 3 : 7) {          // 矮屏幕上图标缩小
                Icon(icon, height < 120 ? 21 : 25).foregroundStyle(on ? Color.white : Theme.ink)
                    .frame(width: height < 120 ? 44 : 54, height: height < 120 ? 44 : 54)
                    .background { if on { Circle().fill(Theme.blueFill) } else { Circle().fill(Theme.white) } }
                    .shadow(color: .black.opacity(0.1), radius: 6, y: 4)
                Text(title).font(.system(size: 16, weight: .bold))
                Text(value).font(.system(size: 13)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity).frame(height: height).card(34)
        }.buttonStyle(PressStyle())
    }
}

struct FavoritesView: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "我的收藏", back: { model.go(.me) }) { Color.clear.frame(width: 42, height: 42) }
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(model.starred, id: \.self) { key in card(key) }
                    if model.starred.isEmpty {
                        EmptyState(icon: "ic-star", title: "还没有收藏组合", sub: "在分析页点星标收藏的组合\n会出现在这里", button: "去分析页") { model.go(tab: .analysis) }
                            .frame(height: 320)
                    }
                    Button {
                        model.go(tab: .analysis)
                        model.show("选好号码后，点右上角星标收藏")
                    } label: {
                        HStack(spacing: 6) { Icon("ic-plus", 18); Text("添加组合").font(.system(size: 15, weight: .bold)) }
                            .foregroundStyle(Theme.blue).frame(maxWidth: .infinity).frame(height: 60).card(30)
                    }.buttonStyle(PressStyle())
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func card(_ key: String) -> some View {
        let nums = parseKey(key)
        let s = model.summary(nums)
        let ratio = min(1, Double(s.current) / Double(s.average) / 2.2)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                ForEach(nums.indices, id: \.self) { i in Ball(text: String(format: "%02d", nums[i]), size: 48, hot: true, font: 17) }
                Spacer()
                Button {
                    model.starred.removeAll { $0 == key }
                    model.show("已取消收藏 \(key)")
                } label: {
                    Image(systemName: "star.fill").font(.system(size: 20)).foregroundStyle(Theme.blue).frame(width: 34, height: 34)
                }.buttonStyle(PressStyle())
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("当前遗漏").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    Text("\(s.current)").font(.system(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Theme.blue)
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
                Spacer()
                stat("平均", s.average); stat("次数", s.count); stat("赔率", s.odds)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(Theme.blueFill).frame(width: g.size.width * ratio)
                }
            }
            .frame(height: 7)
        }
        .padding(20).card(32)
        .contentShape(Rectangle())
        .onTapGesture { model.analyse(nums) }
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 32, style: .continuous))
        .comboMenu(nums, model: model)
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.muted)
            Text("\(value)").font(.system(size: 16, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(.leading, 10)
    }
}

struct AboutView: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "关于无忧28", back: { model.go(.me) }) { Color.clear.frame(width: 42, height: 42) }
            Image("Logo").resizable().frame(width: 112, height: 112).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 10).padding(.top, 40)
            Text("无忧28").font(.system(size: 26, weight: .bold)).padding(.top, 24)
            Text("离线模拟版 1.0").font(.system(size: 13)).foregroundStyle(Theme.muted).padding(.top, 6)
            Spacer()
            Text("本应用使用随机模拟数据，仅供练习").font(.system(size: 12)).foregroundStyle(Theme.muted).padding(.bottom, 20)
        }
    }
}

struct FeedbackView: View {
    @EnvironmentObject private var model: Model
    @State private var kind = 0
    @State private var text = ""
    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "意见反馈", back: { model.go(.me) }) { Color.clear.frame(width: 42, height: 42) }
            VStack(alignment: .leading, spacing: 10) {
                Text("反馈类型").font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        let on = kind == i
                        Button { kind = i } label: {
                            Text(["功能建议", "数据问题", "其他"][i]).font(.system(size: 13, weight: .bold))
                                .foregroundStyle(on ? Color.white : Theme.ink)
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .background { if on { Capsule().fill(Theme.blueFill) } else { Capsule().fill(Theme.white) } }
                        }.buttonStyle(PressStyle())
                    }
                }
                Text("反馈内容").font(.system(size: 12.5)).foregroundStyle(Theme.muted)
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text).scrollContentBackground(.hidden).padding(14)
                        .onChange(of: text) { _, v in if v.count > 200 { text = String(v.prefix(200)) } }
                    if text.isEmpty { Text("写下你的建议").foregroundStyle(Theme.muted).padding(.horizontal, 19).padding(.vertical, 22).allowsHitTesting(false) }
                }
                .frame(height: 300)
                .overlay(alignment: .bottomTrailing) { Text("\(text.count) / 200").font(.system(size: 12)).foregroundStyle(Theme.muted).padding(16) }
                .card(30)
                Spacer()
                BigButton(title: "提交") {
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return model.show("请先写下你的建议") }
                    model.show("已记录（离线版，不会发送）")
                    model.go(.me)
                }
            }
            .padding(16)
        }
    }
}

struct EditPanel: View {
    @EnvironmentObject private var model: Model
    @State var name: String
    @State private var photo: PhotosPickerItem?
    var body: some View {
        BottomPanel(title: "编辑资料") {
            PhotosPicker(selection: $photo, matching: .images) {
                Avatar(size: 116).overlay(alignment: .bottomTrailing) {
                    Icon("ic-camera", 17).foregroundStyle(.white).frame(width: 36, height: 36).background(Theme.blueFill, in: Circle())
                }
            }
            .onChange(of: photo) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                    let side: CGFloat = 400
                    let scale = side / min(image.size.width, image.size.height)
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
                        image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
                    }
                    model.avatar = small.jpegData(compressionQuality: 0.85)
                }
            }
            Text("昵称（最多 12 个字）").font(.system(size: 12.5)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity, alignment: .leading)
            InputRow(icon: "ic-user", placeholder: "昵称", text: $name)
                .onChange(of: name) { _, v in if v.count > 12 { name = String(v.prefix(12)) } }
            BigButton(title: "保存") {
                let v = name.trimmingCharacters(in: .whitespaces)
                if v.isEmpty { return model.show("昵称不能为空") }
                model.nickname = v
                model.close()
                model.show("已保存")
            }
        }
    }
}

struct RemindPanel: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        BottomPanel(title: "提醒设置") {
            VStack(spacing: 0) {
                row("ic-bell", "命中提醒", "收藏的组合开出时通知", $model.remindHit)
                Divider().padding(.leading, 56)
                row("ic-volume-2", "声音与震动", "通知时响铃", $model.remindSound)
                    .disabled(!model.remindHit).opacity(model.remindHit ? 1 : 0.45)
                Divider().padding(.leading, 56)
                row("ic-moon", "夜间免打扰", "23:00 – 08:00 不提醒", $model.remindQuiet)
                    .disabled(!model.remindHit).opacity(model.remindHit ? 1 : 0.45)
                Divider().padding(.leading, 56)
                row("ic-alarm-clock", "锁屏倒计时", "锁屏和灵动岛显示下期倒计时", Binding(
                    get: { model.remindLock },
                    set: { model.remindLock = $0; model.show($0 ? "演示：锁屏和灵动岛会显示下期倒计时" : "已关闭锁屏倒计时") }
                ))
            }
            .padding(.horizontal, 14).card(28)
        }
    }
    private func row(_ icon: String, _ title: String, _ sub: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 12) {
                Icon(icon, 19).frame(width: 36, height: 36).background(Theme.white, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .bold))
                    Text(sub).font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
            }
        }
        .tint(Theme.blue).frame(minHeight: 72)
    }
}

struct PasswordPanel: View {
    @EnvironmentObject private var model: Model
    @State private var old = ""
    @State private var new = ""
    @State private var again = ""
    var body: some View {
        BottomPanel(title: "修改密码") {
            labeled("原密码", "ic-lock", "请输入原密码", $old)
            labeled("新密码", "ic-key-round", "请输入新密码", $new)
            labeled("确认新密码", "ic-key-round", "请再次输入新密码", $again)
            BigButton(title: "确认修改") { model.changePassword(old, new, again) }
        }
    }
    private func labeled(_ title: String, _ icon: String, _ placeholder: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12.5)).foregroundStyle(Theme.muted).padding(.leading, 14)
            InputRow(icon: icon, placeholder: placeholder, text: text, secret: true)
        }
    }
}

struct LogoutPanel: View {
    @EnvironmentObject private var model: Model
    var body: some View {
        BottomPanel(title: nil) {
            Text("确定要退出当前账号吗？").font(.system(size: 13)).foregroundStyle(Theme.muted)
            button("退出登录", Color(0xe5362c, 0xff6b62)) { model.logout() }
            button("取消", Theme.ink) { model.close() }
        }
    }
    private func button(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(color)
                .frame(maxWidth: .infinity).frame(height: 54).card(27)
        }.buttonStyle(PressStyle())
    }
}
