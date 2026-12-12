import SwiftUI

struct NativeRegister:View {
    @EnvironmentObject private var session:NativeSession
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var invitation = ""
    @State private var answer = ""
    @State private var captcha = ""
    @State private var image:UIImage?
    @State private var busy = false
    @State private var loading = false
    @State private var error:String?
    var body:some View {
        NativeScroll(bottom:80) {
            Text("注册无忧28").font(.title2.weight(.semibold))
            VStack(spacing:16) {
                NativeFormField(title:"账号",value:$username,id:"register-username")
                NativeFormField(title:"密码",value:$password,secret:true,id:"register-password")
                NativeFormField(title:"确认密码",value:$confirmation,secret:true,id:"register-confirm")
                NativeFormField(title:"邀请码",value:$invitation,id:"register-invitation")
                HStack {
                    NativeFormField(title:"验证码计算结果",value:$answer,id:"register-captcha")
                    Button { Task { await loadCaptcha() } } label:{ Group { if let image { Image(uiImage:image).resizable().scaledToFit() } else { Text("更换验证码") } }.frame(width:96,height:44) }.disabled(loading || busy)
                }
            }.padding(20).blueGlass().disabled(busy)
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit).accessibilityIdentifier("register-error") }
            NativeAction(title:"注册并登录",busy:busy,id:"register-submit") { Task { await submit() } }.disabled(captcha.isEmpty || answer.isEmpty || username.isEmpty || password.isEmpty)
        }.background { BlueCanvas(home:false) }.navigationTitle("注册账户")
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("返回登录") { dismiss() } } }
            .task { await loadCaptcha() }.onDisappear { password = "";confirmation = "" }
    }
    private func loadCaptcha() async {
        guard !loading else { return };loading = true;captcha = "";image = nil;answer = "";defer { loading = false }
        do {
            let response = try await session.api.request("/api/auth/captcha?purpose=register")
            guard let data = Data(base64Encoded:String(response["image"].text.dropFirst("data:image/png;base64,".count))),response["image"].text.hasPrefix("data:image/png;base64,"),let picture = UIImage(data:data),!response["id"].isNull else { throw APIError(status:0,message:"验证码加载失败") }
            if !Task.isCancelled { captcha = response["id"].text;image = picture }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func submit() async {
        guard !busy else { return };busy = true;error = nil;defer { busy = false }
        do {
            guard password == confirmation else { throw APIError(status:0,message:"两次输入的密码不一致") }
            try await session.register(["username":.string(username.trimmingCharacters(in:.whitespacesAndNewlines)),"password":.string(password),"confirm_password":.string(confirmation),"invitation":.string(invitation),"captcha_id":.string(captcha),"captcha_code":.string(answer)])
            password = "";confirmation = "";dismiss()
        } catch { self.error = error.localizedDescription;await loadCaptcha() }
    }
}
