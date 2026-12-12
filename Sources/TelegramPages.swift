import SwiftUI

struct NativeTelegram:View {
    @EnvironmentObject private var session:NativeSession
    @State private var pendingDelete:JSONValue?
    @State private var authorizationID:UUID?
    @State private var showDelete = false
    @State private var disconnect = false
    @State private var busy = false
    @State private var error:String?
    var body:some View {
        let resource = session.resource(Endpoints.telegram),tg = resource.value
        NativeScroll(bottom:100) {
            VStack(spacing:16) {
                Image(systemName:"link").font(.system(size:36)).foregroundStyle(Blue.accent)
                Text(tg["connected"].flag ? "已连接" : "尚未连接").font(.title2.weight(.semibold))
                Text(tg["connected"].flag ? tg["account"]["title"].text : "连接后可管理账户与投注窗口。").font(.footnote).foregroundStyle(Blue.muted)
                Text("连接恢复后，暂停的任务需手动恢复。").font(.footnote).foregroundStyle(Blue.muted)
            }.frame(maxWidth:.infinity).padding(20).blueGlass()
            ReadFeedback(resource:resource) { Task { await session.load(Endpoints.telegram) } }
            if !tg["connected"].flag { NavigationLink { NativeTelegramLogin() } label:{ Label("连接账户",systemImage:"qrcode").frame(minHeight:48) }.accessibilityIdentifier("telegram-connect") }
            HStack {
                Text("投注窗口 \(tg["targets"].rows.count) 个").font(.headline);Spacer()
                NavigationLink { NativeTelegramTarget() } label:{ Text("＋ 添加窗口").frame(minHeight:44) }.disabled(!tg["connected"].flag).accessibilityIdentifier("telegram-add")
            }
            ForEach(tg["targets"].rows,id:\.selfID) { target in
                HStack {
                    VStack(alignment:.leading,spacing:6) { Text(target["chat_title"].isNull ? target["chat_id"].text : target["chat_title"].text);Text(target["chat_id"].text).font(.footnote).foregroundStyle(Blue.muted) };Spacer()
                    Button("删除",role:.destructive) { pendingDelete = target;authorizationID = session.authorizationID;showDelete = true }.foregroundStyle(Blue.profit).frame(minWidth:44,minHeight:44).disabled(busy).accessibilityIdentifier("telegram-delete-"+target["chat_id"].text)
                }.padding(18).blueGlass()
            }
            if tg["targets"].rows.isEmpty { Text("暂无窗口，连接后可添加。").font(.footnote).foregroundStyle(Blue.muted) }
            NavigationLink("连接诊断") { NativeDiagnostics() }.frame(minHeight:44)
            if tg["connected"].flag { Button("断开连接",role:.destructive) { authorizationID = session.authorizationID;disconnect = true }.foregroundStyle(Blue.profit).frame(minHeight:44).disabled(busy).accessibilityIdentifier("telegram-disconnect") }
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("账户连接").nativeReads([Endpoints.telegram])
            .confirmationDialog("删除窗口",isPresented:$showDelete,titleVisibility:.visible) {
                Button("删除窗口",role:.destructive) { if let target = pendingDelete { Task { await remove("/api/account/telegram/targets/"+target["chat_id"].text) } } }
            } message:{ Text("删除窗口将停止当前账户的任务，保留全部历史记录。") }
            .confirmationDialog("断开连接",isPresented:$disconnect,titleVisibility:.visible) {
                Button("断开连接",role:.destructive) { Task { await remove(Endpoints.telegram) } }
            } message:{ Text("断开 Telegram 将停止当前账户任务，保留配置和历史记录。") }
    }
    private func remove(_ path:String) async {
        guard let authorizationID,!busy else { return };busy = true;error = nil;defer { busy = false }
        do {
            _ = try await session.write(path,body:[:],method:"DELETE",authorizationID:authorizationID)
            await session.load([Endpoints.telegram,Endpoints.tasks])
        } catch { self.error = error.localizedDescription+"；未自动重试，请核对连接状态。" }
    }
}

struct NativeTelegramTarget:View {
    @EnvironmentObject private var session:NativeSession
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var result:JSONValue = .null
    @State private var authorizationID:UUID?
    @State private var busy = false
    @State private var error:String?
    var body:some View {
        NativeScroll(bottom:124) {
            NativeFormField(title:"窗口名称、用户名或 ID",value:$query,id:"telegram-query").padding(20).blueGlass().disabled(busy)
            NativeAction(title:"搜索窗口",busy:busy,id:"telegram-search") { Task { await search() } }.disabled(query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            if !result.isNull {
                VStack(spacing:14) { Text(result["chat_title"].text).font(.headline);Text(result["chat_id"].text).font(.footnote);Text("请核对窗口身份后添加。").font(.footnote).foregroundStyle(Blue.muted) }.frame(maxWidth:.infinity).padding(20).blueGlass()
                NativeAction(title:"添加窗口",busy:busy,id:"telegram-target-save") { Task { await save() } }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("添加窗口").task { authorizationID = session.authorizationID }
            .onChange(of:query) { _,_ in result = .null }
    }
    private func search() async {
        guard let authorizationID,!busy else { return };busy = true;error = nil;result = .null;defer { busy = false }
        do {
            result = try await session.write("/api/account/telegram/search",body:["query":.string(query.trimmingCharacters(in:.whitespacesAndNewlines))],authorizationID:authorizationID)
            self.authorizationID = session.authorizationID
        } catch { self.error = error.localizedDescription }
    }
    private func save() async {
        guard let authorizationID,!busy,!result["chat_id"].isNull else { return };busy = true;error = nil;defer { busy = false }
        do {
            _ = try await session.write("/api/account/telegram/targets",body:["chat_id":.string(result["chat_id"].text)],authorizationID:authorizationID)
            await session.load(Endpoints.telegram);dismiss()
        } catch { self.error = error.localizedDescription+"；未自动重试，请核对窗口列表。" }
    }
}

struct NativeTelegramLogin:View {
    @EnvironmentObject private var session:NativeSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.nativeActive) private var active
    @State private var flow = ""
    @State private var owner = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error:String?
    @State private var present = true
    @State private var cancelling = false
    private var tg:JSONValue { session.resource(Endpoints.telegram).value }
    var body:some View {
        NativeScroll(bottom:124) {
            Text("在 Telegram 的“设置 → 设备”中连接新设备。").font(.footnote).foregroundStyle(Blue.muted)
            VStack(spacing:16) {
                if let image = image(tg["qr_image"].text),tg["state"].text == "qr" { Image(uiImage:image).resizable().interpolation(.none).scaledToFit().frame(width:220,height:220).accessibilityLabel("Telegram 登录二维码") }
                Text(["qr":"等待 Telegram 扫码确认","password":"请输入 Telegram 两步验证密码","expired":"二维码已过期，请刷新","error":"连接失败，请重试","connected":"Telegram 已连接"][tg["state"].text] ?? "点击获取登录二维码")
                if tg["state"].text == "password" { NativeFormField(title:"两步验证密码",value:$password,secret:true,id:"telegram-password") }
            }.frame(maxWidth:.infinity).padding(20).blueGlass()
            if !tg["connected"].flag {
                NativeAction(title:tg["state"].text == "password" ? "验证并连接" : "获取 / 刷新二维码",busy:busy,id:"telegram-qr") { Task { await submit() } }
            }
            ReadFeedback(resource:session.resource(Endpoints.telegram)) { Task { await session.load(Endpoints.telegram) } }
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("连接账户")
            .task { owner = session.owner;await session.load(Endpoints.telegram) }
            .task(id:active && phase == .active && !flow.isEmpty && ["qr","password"].contains(tg["state"].text)) {
                guard active,phase == .active,!flow.isEmpty else { return }
                while !Task.isCancelled,session.owner == owner,["qr","password"].contains(tg["state"].text) {
                    // Poll only while the server owns a pending login. Rendering
                    // is driven by the result, never delayed to hide a blank page.
                    do { try await Task.sleep(for:.seconds(2)) } catch { return }
                    await session.load(Endpoints.telegram)
                }
            }
            .onAppear { present = true }
            .onChange(of:active) { _,newValue in present = newValue;if !newValue { Task { await cancelFlow() } } }
            .onDisappear { present = false;password = "";Task { await cancelFlow() } }
    }
    private func image(_ source:String)->UIImage? {
        guard source.hasPrefix("data:image/png;base64,"),let data = Data(base64Encoded:String(source.dropFirst(22))) else { return nil };return UIImage(data:data)
    }
    private func submit() async {
        guard !busy,session.owner == owner else { return };busy = true;error = nil;let stamp = session.authorizationID;defer { busy = false;password = "" }
        do {
            if tg["state"].text == "password" { _ = try await session.write("/api/account/telegram/password",body:["password":.string(password)],authorizationID:stamp) }
            else {
                let response = try await session.write("/api/account/telegram/qr",body:flow.isEmpty ? [:] : ["login_id":.string(flow)],authorizationID:stamp)
                flow = response["login_id"].isNull ? "" : response["login_id"].text
            }
            await session.load(Endpoints.telegram)
            if !present { await cancelFlow() }
        } catch { self.error = error.localizedDescription+"；未自动重试。" }
    }
    private func cancelFlow() async {
        guard !cancelling,!flow.isEmpty,session.owner == owner,!tg["connected"].flag else { return }
        cancelling = true;defer { cancelling = false }
        let loginID = flow,stamp = session.authorizationID
        do {
            _ = try await session.write("/api/account/telegram/cancel",body:["login_id":.string(loginID)],authorizationID:stamp)
            flow = "";await session.load(Endpoints.telegram)
        } catch { self.error = error.localizedDescription+"；未自动重试，登录二维码将在服务器过期。" }
    }
}
