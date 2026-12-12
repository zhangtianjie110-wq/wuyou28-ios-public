import SwiftUI
import PhotosUI

struct NativeAppearance:View {
    @AppStorage("native-appearance") private var appearance = "light"
    var body:some View {
        NativeScroll {
            Picker("外观",selection:$appearance) { Text("浅色").tag("light");Text("深色").tag("dark") }.pickerStyle(.segmented).padding(20).blueGlass().accessibilityIdentifier("appearance-choice")
        }.background { BlueCanvas(home:false) }.navigationTitle("外观")
    }
}

struct NativeFormField:View {
    let title:String
    @Binding var value:String
    var secret = false
    var id = ""
    @FocusState private var focused:Bool
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            Text(title).font(.footnote).foregroundStyle(Blue.muted)
            Group { if secret { SecureField(title,text:$value) } else { TextField(title,text:$value) } }
                .font(.system(size:16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(12).frame(minHeight:44).background(Blue.soft,in:RoundedRectangle(cornerRadius:10)).accessibilityIdentifier(id)
                .focused($focused).submitLabel(.done).onSubmit { focused = false }
        }
        .toolbar { ToolbarItemGroup(placement:.keyboard) { if focused { Spacer();Button("完成") { focused = false } } } }
    }
}

struct NativeAction:View {
    let title:String
    var busy = false
    var id = ""
    let action:()->Void
    var body:some View {
        Button(action:action) {
            HStack { Spacer();if busy { ProgressView().tint(.white) };Text(title).fontWeight(.semibold);Spacer() }
                .frame(minHeight:48).background(Blue.accent,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(.white)
        }.disabled(busy).accessibilityIdentifier(id)
    }
}

struct NativeProfileEditor:View {
    @EnvironmentObject private var session:NativeSession
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var avatar:String?
    @State private var photo:PhotosPickerItem?
    @State private var authorizationID:UUID?
    @State private var prepared = false
    @State private var busy = false
    @State private var error:String?
    var body:some View {
        NativeScroll(bottom:124) {
            VStack(spacing:18) {
                NativeFormField(title:"昵称",value:$nickname,id:"profile-nickname")
                PhotosPicker(selection:$photo,matching:.images) { Label("选择头像",systemImage:"photo").frame(minHeight:44) }
                Button("恢复默认头像") { avatar = "";photo = nil }.frame(minHeight:44)
                Text("账号："+session.user["username"].text).font(.footnote).foregroundStyle(Blue.muted)
            }.padding(20).blueGlass().disabled(busy)
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
            NativeAction(title:"保存资料",busy:busy,id:"profile-save") { Task { await save() } }.disabled(!prepared)
        }.background { BlueCanvas(home:false) }.navigationTitle("个人资料")
            .task {
                guard !prepared else { return };authorizationID = session.authorizationID
                await session.load("/api/account")
                nickname = session.resource("/api/account").value["profile"]["nickname"].text;prepared = true
            }
            .task(id:photo) {
                guard let photo else { return }
                do {
                    guard let data = try await photo.loadTransferable(type:Data.self),data.count <= 20000000,let image = UIImage(data:data) else { throw APIError(status:0,message:"无法读取头像，请选择较小图片") }
                    let scale = min(1,256/max(image.size.width,image.size.height))
                    let size = CGSize(width:max(1,image.size.width*scale),height:max(1,image.size.height*scale))
                    let format = UIGraphicsImageRendererFormat();format.scale = 1
                    let resized = UIGraphicsImageRenderer(size:size,format:format).image { _ in image.draw(in:CGRect(origin:.zero,size:size)) }
                    guard let jpeg = resized.jpegData(compressionQuality:0.8),jpeg.count < 130000 else { throw APIError(status:0,message:"头像过大") }
                    if !Task.isCancelled { avatar = "data:image/jpeg;base64,"+jpeg.base64EncodedString() }
                } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            }
    }
    private func save() async {
        guard let authorizationID,!busy else { return };busy = true;error = nil;defer { busy = false }
        do {
            let name = nickname.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !name.isEmpty,name.count <= 8 else { throw APIError(status:0,message:"昵称需要 1～8 个字") }
            var body:[String:JSONValue] = ["nickname":.string(name)]
            if let avatar { body["avatar_image"] = .string(avatar) }
            _ = try await session.write("/api/account/profile",body:body,authorizationID:authorizationID)
            await session.load("/api/account");dismiss()
        } catch { self.error = error.localizedDescription+"；未自动重试，请核对资料。" }
    }
}

struct NativeSecurity:View {
    @EnvironmentObject private var session:NativeSession
    @State private var current = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var step = 1
    @State private var authorizationID:UUID?
    @State private var busy = false
    @State private var error:String?
    var body:some View {
        NativeScroll(bottom:124) {
            VStack(spacing:16) {
                Image(systemName:"checkmark.shield").font(.system(size:38)).foregroundStyle(Blue.accent)
                Text("安全修改密码").font(.title2.weight(.semibold))
                Text(step == 1 ? "01 · 验证当前密码" : "02 · 设置新密码").font(.footnote).foregroundStyle(Blue.muted)
                if step == 1 { NativeFormField(title:"当前密码",value:$current,secret:true,id:"security-current") }
                else {
                    NativeFormField(title:"新密码",value:$password,secret:true,id:"security-password")
                    NativeFormField(title:"确认新密码",value:$confirmation,secret:true,id:"security-confirm")
                }
                Text("修改后需重新登录").font(.footnote).foregroundStyle(Blue.muted)
            }.padding(20).blueGlass().disabled(busy)
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
            NativeAction(title:step == 1 ? "下一步" : "修改密码",busy:busy,id:"security-submit") {
                if step == 1 { if !current.isEmpty { step = 2;error = nil } }
                else { Task { await save() } }
            }
            if step == 2 { Button("返回上一步") { current = "";step = 1 }.frame(minHeight:44).disabled(busy) }
        }.background { BlueCanvas(home:false) }.navigationTitle("账号安全").task { authorizationID = session.authorizationID }
            .onDisappear { current = "";password = "";confirmation = "" }
    }
    private func save() async {
        guard let authorizationID,!busy else { return };busy = true;error = nil;defer { busy = false }
        do {
            guard password == confirmation else { throw APIError(status:0,message:"两次输入的密码不一致") }
            _ = try await session.write("/api/settings/password",body:["current_password":.string(current),"new_password":.string(password)],authorizationID:authorizationID)
            current = "";password = "";confirmation = "";session.passwordChanged()
        } catch { self.error = error.localizedDescription+"；未自动重试。" }
    }
}

struct NativeNotifications:View {
    @EnvironmentObject private var session:NativeSession
    @State private var busy = false
    @State private var error:String?
    private let path = "/api/client/notifications"
    var body:some View {
        NativeScroll {
            VStack(spacing:16) {
                ForEach(["task","connection","pending"],id:\.self) { key in
                    Toggle(["task":"任务状态","connection":"连接异常","pending":"订单待核对"][key]!,isOn:Binding(get:{session.resource(path).value[key].flag},set:{ newValue in Task { await save(key,newValue) } }))
                        .frame(minHeight:44).disabled(busy || session.resource(path).loadedAt == nil).accessibilityIdentifier("notify-"+key)
                }
            }.padding(20).blueGlass()
            Text("偏好保存至当前账户。系统推送尚未开通。").font(.footnote).foregroundStyle(Blue.muted)
            ReadFeedback(resource:session.resource(path)) { Task { await session.load(path) } }
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("通知").task { await session.load(path) }
    }
    private func save(_ key:String,_ value:Bool) async {
        guard !busy else { return };busy = true;error = nil;defer { busy = false }
        let authorizationID = session.authorizationID
        var body = Dictionary(uniqueKeysWithValues:["task","connection","pending"].map { ($0,session.resource(path).value[$0]) });body[key] = .bool(value)
        do { _ = try await session.write(path,body:body,method:"PATCH",authorizationID:authorizationID);await session.load(path) }
        catch { self.error = error.localizedDescription+"；未自动重试。" }
    }
}

struct NativeDiagnostics:View {
    @EnvironmentObject private var session:NativeSession
    var body:some View {
        let health = session.resource("/healthz"),tg = session.resource(Endpoints.telegram)
        NativeScroll {
            VStack(spacing:20) {
                Image(systemName:"wifi").font(.system(size:38)).foregroundStyle(Blue.accent)
                Text(tg.value["connected"].flag ? "已连接" : "尚未连接").font(.title2.weight(.semibold))
                Text(tg.value["error"].text == "" ? "连接恢复后，暂停的任务需手动恢复。" : tg.value["error"].text).font(.footnote).foregroundStyle(Blue.muted)
                LabeledContent("环境",value:health.loadedAt == nil ? "未知" : "服务可访问")
                LabeledContent("登录会话",value:session.signedIn ? "有效" : "已失效")
                LabeledContent("可用窗口",value:"\(tg.value["targets"].rows.count) 个")
                if let time = health.loadedAt { Text(time,style:.time).font(.footnote).foregroundStyle(Blue.muted) }
            }.padding(20).blueGlass()
            ReadFeedback(resource:health) { Task { await check() } };ReadFeedback(resource:tg) { Task { await check() } }
            NativeAction(title:"重新检查") { Task { await check() } }
            NavigationLink("管理连接与窗口") { NativeTelegram() }.frame(minHeight:44)
        }.background { BlueCanvas(home:false) }.navigationTitle("连接诊断").task { await check() }
    }
    private func check() async { await session.load(["/healthz",Endpoints.telegram]) }
}
