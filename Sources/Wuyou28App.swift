import SwiftUI

@main
@MainActor
struct Wuyou28App: App {
    @StateObject private var session: NativeSession
    @AppStorage("native-appearance") private var appearance = "light"
    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--isolated-ui") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            if ProcessInfo.processInfo.arguments.contains("--isolated-ui") { UserDefaults.standard.set("light",forKey:"native-appearance") }
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [NativeFixtureProtocol.self]
            _session = StateObject(wrappedValue: NativeSession(api: API(configuration: config, restore: false)))
            return
        }
        #endif
        _session = StateObject(wrappedValue: NativeSession())
    }
    var body: some Scene {
        WindowGroup { NativeRoot().environmentObject(session).preferredColorScheme(appearance == "dark" ? .dark : .light).environment(\.locale,Locale(identifier:"zh_CN")) }
    }
}

struct NativeRoot: View {
    @EnvironmentObject private var session: NativeSession
    @State private var tab: MainTab = .home
    var body: some View {
        ZStack {
            BlueCanvas(home: tab == .home)
            if session.signedIn {
                ZStack {
                    ForEach(MainTab.allCases) { item in
                        NativeTabPage(tab: item, active: tab == item)
                            .opacity(tab == item ? 1 : 0)
                            .allowsHitTesting(tab == item)
                            .accessibilityHidden(tab != item)
                    }
                }
                .safeAreaInset(edge:.bottom,spacing:0) { BlueDock(tab:$tab) }
                .ignoresSafeArea(.container,edges:.bottom)
                .id(session.owner)
            } else if session.checking { ProgressView().tint(Blue.accent) }
            else { NavigationStack { NativeLogin().background { BlueCanvas(home:false) }.toolbar(.hidden,for:.navigationBar) } }
        }.tint(Blue.accent).foregroundStyle(Blue.ink)
            .onChange(of:session.owner) { _,_ in tab = .home }
            .overlay(alignment:.topTrailing) {
                #if DEBUG
                if !session.signedIn && ProcessInfo.processInfo.arguments.contains("--isolated-ui") {
                    Text("演示数据").font(.system(size:9)).foregroundStyle(Blue.muted).padding(5).background(.white.opacity(0.8),in:Capsule()).allowsHitTesting(false)
                }
                #endif
            }
            .task { await session.restore() }
    }
}

struct NativeTabPage: View {
    let tab: MainTab
    let active: Bool
    @EnvironmentObject private var session: NativeSession
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        NavigationStack {
            Group {
                switch tab {
                case .home: NativeHome()
                case .conditions: NativeConditions(analysis:false)
                case .analysis: NativeConditions(analysis:true)
                case .tasks: NativeTasks()
                case .profile: NativeProfile()
                }
            }
            .background { BlueCanvas(home:tab == .home) }
            .accessibilityHidden(!active)
            .toolbarBackground(LinearGradient(colors:scheme == .dark ? [Color(hex:0x101c2c),.black] : tab == .home ? [Color(hex:0xe7f3ff),Color(hex:0xc5dff7)] : [Color(hex:0xe8f3ff),Color(hex:0xdbeafa)],startPoint:.topLeading,endPoint:.bottomTrailing),for:.navigationBar)
            .toolbarBackground(.visible,for:.navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.principal) {
                    Text(tab == .home ? "无忧28" : tab.title)
                        .font(.system(size:tab == .home ? 20 : 23,weight:.semibold))
                        .foregroundStyle(tab == .home ? Blue.accent : Blue.ink)
                        .padding(.horizontal,tab == .home ? 14 : 0).padding(.vertical,tab == .home ? 3 : 0)
                        .background { if tab == .home { Capsule().fill(Blue.highlight.opacity(0.8)).shadow(color:Blue.accent.opacity(0.1),radius:8,y:6) } }
                        .accessibilityIdentifier("page-title-"+tab.rawValue)
                }
                if tab == .home {
                    ToolbarItem(placement:.topBarLeading) {
                        NavigationLink { NativeProfile() } label: {
                            NativeAvatar(source:session.resource("/api/account").value["profile"]["avatar_image"].text,
                                         fallback:session.user["username"].text)
                        }.accessibilityLabel("个人资料")
                    }
                    ToolbarItem(placement:.topBarTrailing) {
                        NavigationLink { NativeInbox() } label:{
                            Image(systemName:"bell").foregroundStyle(Blue.accent).frame(width:44,height:44)
                                .overlay(alignment:.topTrailing) {
                                    if (session.resource("/api/client/events").value["unread_count"].integer ?? 0)>0 {
                                        Circle().fill(Color(hex:0xff5147)).frame(width:7,height:7).overlay(Circle().stroke(Blue.soft,lineWidth:2)).padding(.top,9).padding(.trailing,8)
                                    }
                                }
                        }.accessibilityLabel("消息中心")
                    }
                }
            }
        }.background(.clear).environment(\.nativeActive,active && phase == .active)
    }
}

struct NativeLogin: View {
    @EnvironmentObject private var session: NativeSession
    @State private var username = ""
    @State private var password = ""
    @State private var answer = ""
    @State private var captcha = ""
    @State private var captchaImage: UIImage?
    @State private var remember = true
    @State private var reveal = false
    @State private var submitting = false
    @State private var captchaLoading = false
    @State private var registering = false
    @State private var error: String?
    @FocusState private var focused: String?
    var body: some View {
        ScrollView {
            VStack(spacing:20) {
                Text("欢迎回来").font(.system(size:23,weight:.semibold)).padding(.bottom,30)
                VStack(spacing:12) {
                    Text("28").font(.system(size:25,weight:.bold)).foregroundStyle(.white).frame(width:52,height:52).background(Color(hex:0x0065df),in:RoundedRectangle(cornerRadius:15))
                    Text("无忧28").font(.system(size:17,weight:.semibold))
                }.padding(.bottom,20)
                Text("登录无忧28").font(.system(size:25,weight:.semibold))
                Text("输入账号信息，继续使用。").font(.system(size:12)).foregroundStyle(Blue.muted).padding(.bottom,10)
                VStack(alignment:.leading,spacing:13) {
                    field("账号") {
                        TextField("请输入账号",text:$username).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused,equals:"username").accessibilityIdentifier("username")
                    }
                    Divider().overlay(Blue.divider)
                    field("密码") {
                        HStack {
                            Group { if reveal { TextField("请输入密码",text:$password) } else { SecureField("请输入密码",text:$password) } }
                                .textContentType(.password).focused($focused,equals:"password").accessibilityIdentifier("password")
                            Button { reveal.toggle() } label: { Image(systemName:reveal ? "eye.slash" : "eye").frame(width:44,height:44) }.accessibilityLabel(reveal ? "隐藏密码" : "显示密码")
                        }
                    }
                    Divider().overlay(Blue.divider)
                    field("验证码") {
                        HStack {
                            TextField("输入计算结果",text:$answer).keyboardType(.numberPad).focused($focused,equals:"captcha").accessibilityIdentifier("captcha")
                            Button { Task { await loadCaptcha() } } label: {
                                Group {
                                    if captchaLoading { ProgressView() }
                                    else if let image = captchaImage { Image(uiImage:image).resizable().scaledToFit() }
                                    else { Text("重试") }
                                }.frame(width:96,height:44)
                            }.disabled(submitting || captchaLoading).accessibilityLabel("更换验证码")
                        }
                    }
                }.padding(16).blueGlass(radius:20)
                Button { remember.toggle() } label: {
                    HStack(spacing:8) {
                        Image(systemName:remember ? "checkmark.square.fill" : "square").font(.system(size:17))
                        Text("记住登录").font(.system(size:12)).foregroundStyle(Blue.muted);Spacer()
                    }.frame(minHeight:44)
                }.buttonStyle(.plain).accessibilityLabel("记住登录").accessibilityValue(remember ? "已选" : "未选")
                if let message = error ?? session.sessionError { Text(message).font(.footnote).foregroundStyle(Blue.profit).accessibilityIdentifier("login-error") }
                Button { Task { await submit() } } label: {
                    HStack { Spacer();if submitting { ProgressView().tint(.white) };Text("登录").fontWeight(.semibold);Spacer() }.frame(height:50).background(Blue.accent,in:RoundedRectangle(cornerRadius:17)).foregroundStyle(.white)
                }.disabled(submitting || captcha.isEmpty || username.isEmpty || password.isEmpty || answer.isEmpty).accessibilityIdentifier("login")
                Button("注册账户") { password = "";registering = true }.frame(minHeight:44).accessibilityIdentifier("open-register")
            }.padding(.horizontal,24).padding(.top,16).padding(.bottom,24)
        }.scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer();Button("完成") { focused = nil } } }
            .task { await loadCaptcha() }
            .sheet(isPresented:$registering,onDismiss:{ Task { await loadCaptcha() } }) { NavigationStack { NativeRegister() }.environmentObject(session) }
    }
    private func field<C:View>(_ title:String,@ViewBuilder content:()->C) -> some View {
        HStack(spacing:12) {
            Text(title).font(.system(size:13)).frame(width:48,alignment:.leading)
            content().font(.system(size:16)).frame(minHeight:44).background(Blue.soft.opacity(0.75),in:RoundedRectangle(cornerRadius:4))
        }
    }
    private func loadCaptcha() async {
        guard !captchaLoading else { return }
        captchaLoading = true;captcha = "";answer = "";captchaImage = nil
        defer { captchaLoading = false }
        do {
            let result = try await session.api.request("/api/auth/captcha?purpose=login")
            let prefix = "data:image/png;base64,"
            guard case .string(let id) = result["id"], result["image"].text.hasPrefix(prefix),
                  let raw = Data(base64Encoded:String(result["image"].text.dropFirst(prefix.count))), let image = UIImage(data:raw) else {
                throw APIError(status:0,message:"验证码加载失败，请重试")
            }
            captcha = id;captchaImage = image
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func submit() async {
        guard !submitting else { return }
        submitting = true;error = nil;focused = nil
        defer { submitting = false }
        do { try await session.login(username:username,password:password,captchaID:captcha,answer:answer,remember:remember);password = "" }
        catch { self.error = error.localizedDescription;await loadCaptcha() }
    }
}
