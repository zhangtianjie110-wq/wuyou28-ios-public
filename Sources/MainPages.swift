import SwiftUI
import Charts

enum Endpoints {
    static let tasks = "/api/combination-tasks?snapshot=true&include_favorites=true"
    static let summary = "/api/combination-summary"
    static let telegram = "/api/account/telegram"
    static func query(_ path:String,_ params:[String:String]) -> String {
        var c = URLComponents();c.path = path
        c.queryItems = params.sorted { $0.key < $1.key }.map { URLQueryItem(name:$0.key,value:$0.value) }
        return c.string ?? path
    }
}

struct NativeScroll<Content:View>: View {
    var top: CGFloat = 28
    var bottom: CGFloat = 124
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView { VStack(spacing:14,content:content).padding(.horizontal,20).padding(.top,top).padding(.bottom,bottom) }
            .scrollDismissesKeyboard(.interactively).background(.clear)
    }
}

struct NativeHome: View {
    @EnvironmentObject private var session: NativeSession
    @Environment(\.scenePhase) private var phase
    var tasks: JSONValue { session.resource(Endpoints.tasks).value }
    var summary: JSONValue { session.resource(Endpoints.summary).value }
    var overview: JSONValue { session.resource("/api/overview").value }
    var telegram: JSONValue { session.resource(Endpoints.telegram).value }
    var paths: [String] { [Endpoints.tasks,Endpoints.summary,Endpoints.telegram,"/api/overview","/api/client/events","/api/account"] }
    var body: some View {
        NativeScroll(top:32) {
            HStack(spacing:0) {
                wallet("账户余额",tasks["funds"]["current_balance"],cents:false)
                Rectangle().fill(Blue.divider).frame(width:1,height:49)
                wallet("今日盈亏",summary["totals"]["today_profit"],cents:true)
            }.padding(.vertical,20).blueGlass(radius:30)
            HStack(spacing:0) {
                NavigationLink { NativeAssets() } label:{ Label("资金详情",systemImage:"wallet.pass").frame(maxWidth:.infinity).frame(height:50) }.accessibilityIdentifier("open-assets")
                Rectangle().fill(Blue.divider).frame(width:1,height:20)
                NavigationLink { NativeRecords(initialRange:"day") } label:{ Label("今日记录",systemImage:"list.bullet.rectangle").frame(maxWidth:.infinity).frame(height:50) }
            }.font(.system(size:13)).blueGlass(radius:28)
            NavigationLink { NativeDrawHistory() } label:{ drawPanel }.buttonStyle(.plain).accessibilityIdentifier("open-draw-history")
            LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible(),spacing:12)],spacing:12) {
                NavigationLink { NativeTelegram() } label:{ status("连接状态",symbol:"link",value:telegram["connected"].flag ? "已连接" : "未连接") }
                NavigationLink { NativeInbox() } label:{ status("异常状态",symbol:"checkmark.shield",value:alertText) }
                NavigationLink { NativeTasks() } label:{ status("运行任务",symbol:"play",value:tasks.isNull ? "—" : "\(tasks["items"].rows.filter { $0["state"].text == "running" }.count) 个") }
                NavigationLink { NativeRecords() } label:{ status("任务记录",symbol:"list.bullet.rectangle",value:"查看") }.accessibilityIdentifier("open-records")
            }.buttonStyle(.plain)
            ForEach(paths,id:\.self) { path in ReadFeedback(resource:session.resource(path)) { Task { await session.load(path) } } }
        }.refreshable { await session.load(paths) }.nativeReads(paths)
            .accessibilityIdentifier("native-home")
    }
    private var alertText: String {
        let value = session.resource("/api/client/events").value["unread_error_count"]
        guard let n = value.integer else { return "—" }
        return n == 0 ? "暂无异常" : "\(n) 条异常"
    }
    private func wallet(_ title:String,_ value:JSONValue,cents:Bool) -> some View {
        let amount = Display.money(value,cents:cents)
        let parts = amount.split(separator:".",maxSplits:1)
        return VStack(spacing:12) {
            Text(title).font(.system(size:11)).foregroundStyle(Blue.muted)
            Group {
                if cents,parts.count == 2 { Text(parts[0]).font(.system(size:27,weight:.bold))+Text("."+parts[1]).font(.system(size:14,weight:.semibold)) }
                else { Text(amount).font(.system(size:27,weight:.bold)) }
            }.monospacedDigit().foregroundStyle(cents ? Blue.profit : Blue.ink).minimumScaleFactor(0.7).lineLimit(1)
        }.frame(maxWidth:.infinity)
    }
    private func status(_ label:String,symbol:String,value:String) -> some View {
        VStack(spacing:10) {
            Label(label,systemImage:symbol).font(.system(size:11)).foregroundStyle(Blue.muted)
            HStack(spacing:6) {
                if symbol == "link" { Circle().fill(telegram["connected"].flag ? Blue.accent : Blue.muted.opacity(0.65)).frame(width:6,height:6) }
                Text(value).font(.system(size:14,weight:.semibold))
            }
        }.frame(maxWidth:.infinity).padding(.vertical,18).blueGlass(radius:28)
    }
    private var drawPanel: some View {
        let latest = overview["draws"]["items"].rows.first ?? .null
        let digits = Display.numbers(latest)
        return VStack(spacing:18) {
            HStack(spacing:5) {
                Text("最新开奖").font(.system(size:13,weight:.semibold))
                Text(latest["nbr"].isNull ? "—" : "第 \(latest["nbr"].text) 期").font(.system(size:9))
                Spacer();Text(latest["time"].isNull ? "等待同步" : String(latest["time"].text.suffix(8))).font(.system(size:9)).foregroundStyle(Blue.muted)
            }
            HStack(spacing:12) {
                ForEach(0..<4,id:\.self) { index in
                    if index > 0 { Text(index == 3 ? "=" : "+").font(.system(size:11)).foregroundStyle(Blue.muted) }
                    Text(digits.count == 3 ? String(index == 3 ? digits.reduce(0,+) : digits[index]) : "—")
                        .font(.system(size:21,weight:.semibold)).frame(width:35,height:35)
                        .background(Circle().fill(Blue.soft).shadow(color:Blue.muted.opacity(0.08),radius:2,x:0,y:1))
                        .accessibilityIdentifier("draw-digit-\(index)")
                }
            }
            Rectangle().fill(Blue.divider).frame(height:1)
            HStack {
                BlueMetric(label:"下一期",value:Int64(latest["nbr"].text).flatMap { $0 < Int64.max ? String($0+1) : nil } ?? "—")
                Rectangle().fill(Blue.divider).frame(width:1,height:30)
                TimelineView(.periodic(from:.now,by:1)) { context in
                    BlueMetric(label:"距开奖",value:countdown(context.date),color:Blue.accent)
                }
            }
        }.padding(16).blueGlass(radius:30)
    }
    private func countdown(_ now:Date) -> String {
        let parts = overview["countdown"].text.split(separator:":").compactMap { Int($0) }
        let formatter = ISO8601DateFormatter();formatter.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        let stamp = formatter.date(from:overview["countdown_at"].text) ?? ISO8601DateFormatter().date(from:overview["countdown_at"].text)
        guard (2...3).contains(parts.count), let stamp, now.timeIntervalSince(stamp) < 300,
              ["online","waiting"].contains(overview["status"]["state"].text) else { return "--:--" }
        let total = parts.reduce(0) { $0*60+$1 }
        let left = max(0,total-Int(max(0,now.timeIntervalSince(stamp))))
        return left == 0 ? "开奖中" : String(format:"%02d:%02d",left/60,left%60)
    }
}

struct NativeConditions: View {
    let analysis: Bool
    @EnvironmentObject private var session: NativeSession
    @State private var query = ""
    @State private var settledQuery = ""
    @State private var filter = "all"
    @State private var sort = ""
    @State private var page = 1
    @State private var showSort = false
    var path: String { Endpoints.query("/api/auto-simulation/conditions",["page":String(page),"filter":analysis ? "favorites" : filter,"search":settledQuery,"sort":sort,"direction":"desc"]) }
    var body: some View {
        let resource = session.resource(path), data = resource.value
        NativeScroll {
            HStack(spacing:10) {
                Image(systemName:"magnifyingglass").foregroundStyle(Blue.muted)
                TextField(analysis ? "搜索编号或组合" : "搜索",text:$query).font(.system(size:16)).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search).accessibilityIdentifier(analysis ? "analysis-search" : "conditions-search")
                if !query.isEmpty { Button { query = "" } label:{ Image(systemName:"xmark.circle.fill") }.accessibilityLabel("清除搜索") }
            }.padding(.horizontal,15).frame(height:44).blueGlass(radius:20)
            if !analysis {
                HStack(spacing:0) {
                    ForEach(["all","favorites"],id:\.self) { value in
                        Button { filter = value } label: {
                            Text(value == "all" ? "全部" : "收藏").font(.system(size:13,weight:filter == value ? .semibold : .regular))
                                .foregroundStyle(filter == value ? Blue.accent : Blue.muted)
                                .frame(maxWidth:.infinity).frame(height:44)
                                .background {
                                    if filter == value { RoundedRectangle(cornerRadius:17).fill(Blue.highlight.opacity(0.85)).shadow(color:Blue.muted.opacity(0.1),radius:3,y:2) }
                                }
                        }.buttonStyle(.plain).accessibilityIdentifier("filter-"+value).accessibilityAddTraits(filter == value ? .isSelected : [])
                    }
                }.padding(4).background(Blue.soft.opacity(0.65),in:RoundedRectangle(cornerRadius:20)).padding(.vertical,3)
            }
            HStack { Text("\(data["total"].integer ?? 0) 个\(analysis ? "收藏" : "")条件");Spacer();Text(sortTitle).accessibilityIdentifier("sort-current") }.font(.system(size:11)).foregroundStyle(Blue.muted)
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            LazyVStack(spacing:11) {
                ForEach(data["items"].rows,id:\.selfID) { row in
                    NavigationLink { NativeConditionDetail(row:row,analysis:analysis) } label:{ conditionCard(row) }.buttonStyle(.plain).accessibilityIdentifier("condition-"+row["number"].text)
                }
            }
            if resource.loadedAt != nil && data["items"].rows.isEmpty { Text("暂无匹配条件").foregroundStyle(Blue.muted).padding(24) }
            if (data["total"].integer ?? 0) > (data["pageSize"].integer ?? 25) || page > 1 { HStack {
                Button("上一页") { page -= 1 }.disabled(page <= 1 || resource.loading)
                Spacer();Text("第 \(page) 页").font(.footnote);Spacer()
                Button("下一页") { page += 1 }.disabled(resource.loading || page * (data["pageSize"].integer ?? 25) >= (data["total"].integer ?? 0))
            }.font(.system(size:13)).frame(minHeight:44) }
        }.nativeReads([path]).refreshable { await session.load(path) }
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) {
                    Button { showSort = true } label: { Image(systemName:"ellipsis.circle").font(.system(size:21)).foregroundStyle(Blue.accent).frame(width:44,height:44) }
                        .accessibilityLabel("排序方式").accessibilityIdentifier(analysis ? "analysis-sort" : "conditions-sort")
                }
            }
            .task(id:query) {
                do { try await Task.sleep(for:.milliseconds(300)) } catch { return }
                guard !Task.isCancelled else { return }
                page = 1;settledQuery = query
            }
            .onChange(of:filter) { _,_ in page = 1 }.onChange(of:sort) { _,_ in page = 1 }
            .confirmationDialog("排序",isPresented:$showSort,titleVisibility:.visible) {
                Button("编号顺序") { sort = "" };Button("准确率高的靠前") { sort = "accuracy" };Button("赔率高的靠前") { sort = "odds" };Button("当前进度高的靠前") { sort = "progress" };Button("取消",role:.cancel) {}
            }.accessibilityIdentifier(analysis ? "native-analysis" : "native-conditions")
    }
    private var sortTitle:String { ["":"编号顺序","accuracy":"准确率优先","odds":"赔率优先","progress":"进度优先"][sort] ?? "编号顺序" }
    private func conditionCard(_ row:JSONValue) -> some View {
        VStack(spacing:0) {
            Text(row["number"].text).font(.system(size:19,weight:.semibold)).frame(maxWidth:.infinity).frame(height:66)
            Rectangle().fill(.white.opacity(0.65)).frame(height:1)
            HStack(spacing:0) {
                BlueMetric(label:"准确率",value:row["settledAccuracy"].double.map { String(format:"%.1f%%",$0*100) } ?? "—",color:Blue.accent)
                Rectangle().fill(Blue.divider).frame(width:1,height:52)
                BlueMetric(label:"赔率",value:row["odds"].text)
                Rectangle().fill(Blue.divider).frame(width:1,height:52)
                BlueMetric(label:"当前进度",value:row["attempts"].text+" / "+row["cap"].text)
            }.frame(height:92)
        }.padding(.horizontal,13).blueGlass(radius:28)
    }
}

extension JSONValue {
    var selfID: String { if !self["id"].isNull { return self["id"].text };if !self["key"].isNull { return self["key"].text };if !self["chat_id"].isNull { return self["chat_id"].text };return self["nbr"].text }
}

struct NativeTasks: View {
    @EnvironmentObject private var session: NativeSession
    var body: some View {
        let tasks = session.resource(Endpoints.tasks), summary = session.resource(Endpoints.summary).value["totals"]
        NativeScroll {
            HStack {
                BlueMetric(label:"今日投注",value:Display.money(summary["today_amount"],cents:true))
                BlueMetric(label:"已结算盈亏",value:Display.money(summary["today_profit"],cents:true),color:Blue.pnl(summary["today_profit"]))
                BlueMetric(label:"已结算",value:summary["today_settled_count"].text+" 笔")
            }.padding(.vertical,20).blueGlass()
            ReadFeedback(resource:tasks) { Task { await refresh() } }
            LazyVStack(spacing:14) {
                ForEach(tasks.value["items"].rows,id:\.selfID) { task in
                    NativeTaskCard(task:task,navigatesToDetail:true)
                }
            }
            if tasks.loadedAt != nil && tasks.value["items"].rows.isEmpty { Text("还没有任务").foregroundStyle(Blue.muted).padding(24) }
        }.nativeReads([Endpoints.tasks,Endpoints.summary]).refreshable { await refresh() }.accessibilityIdentifier("native-tasks")
            .toolbar {
                ToolbarItem(placement:.topBarTrailing) {
                    NavigationLink { NativeTaskEditor() } label: { Image(systemName:"plus").font(.system(size:22)).foregroundStyle(Blue.accent).frame(width:44,height:44) }
                        .accessibilityLabel("创建任务").accessibilityIdentifier("task-create")
                }
            }
    }
    private func refresh() async { await session.load([Endpoints.tasks,Endpoints.summary]) }
}

struct NativeTaskCard: View {
    let task:JSONValue
    var navigatesToDetail = false
    @EnvironmentObject private var session:NativeSession
    @State private var intent:TaskControlIntent?
    @State private var showConfirmation = false
    @State private var saving = false
    @State private var error:String?
    var pnl:JSONValue { session.resource(Endpoints.summary).value["items"].rows.first { $0["task_id"] == task["id"] }?["today_profit"] ?? .null }
    var running:Bool { task["state"].text == "running" }
    var body: some View {
        VStack(spacing:0) {
            if navigatesToDetail {
                NavigationLink { NativeTaskDetail(task:task) } label:{ content }.buttonStyle(.plain).accessibilityIdentifier("task-"+task["id"].text)
            } else { content }
            HStack(spacing:14) {
                Text("运行控制").font(.system(size:11)).foregroundStyle(Blue.muted);Spacer()
                Button {
                    intent = TaskControlIntent(task:task,authorizationID:session.authorizationID)
                    showConfirmation = true
                } label: {
                    ZStack {
                        Capsule().fill(running ? Blue.accent : Color(hex:0xc5d5e6)).frame(width:41,height:24)
                        Circle().fill(.white).frame(width:20,height:20).shadow(color:.black.opacity(0.1),radius:1,y:1).offset(x:running ? 8.5 : -8.5)
                        if saving { ProgressView().controlSize(.mini).tint(Blue.ink) }
                    }.frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(saving)
                    .accessibilityLabel(running ? "停止任务" : "启动任务").accessibilityValue(running ? "开" : "关")
                    .accessibilityIdentifier("task-toggle-"+task["id"].text)
                NavigationLink { NativeTaskEditor(task:task) } label: { Image(systemName:"gearshape").font(.system(size:18)).frame(width:44,height:44) }
                    .buttonStyle(.plain).accessibilityLabel("编辑任务").accessibilityIdentifier("task-edit-"+task["id"].text)
            }.padding(.horizontal,16).background(Blue.soft.opacity(0.7))
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit).padding(12).accessibilityIdentifier("task-control-error") }
        }.clipShape(RoundedRectangle(cornerRadius:28,style:.continuous)).blueGlass()
            .confirmationDialog(intent?.running == true ? "停止任务" : "启动任务",isPresented:$showConfirmation,titleVisibility:.visible) {
                Button(intent?.running == true ? "停止任务" : "确认启动",role:intent?.running == true ? .destructive : nil) { Task { await confirm() } }
                Button("取消",role:.cancel) { intent = nil }
            } message: {
                Text(intent?.running == true ? "停止后保留任务配置和全部历史记录。" : "确认后将向服务器请求启动真实投注。任务：\(task["name"].text)，起投 \(Display.money(task["settings"]["amount"])) 元。")
            }
    }
    private var content:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Image(systemName:"square.3.layers.3d").font(.system(size:16)).foregroundStyle(Blue.accent).frame(width:30,height:30).background(Blue.soft,in:RoundedRectangle(cornerRadius:10))
                Spacer();Circle().fill(running ? Blue.accent : Blue.muted).frame(width:5,height:5)
                Text(running ? "运行中" : "已暂停").font(.system(size:11)).foregroundStyle(Blue.muted)
            }
            Text(task["name"].text).font(.system(size:19,weight:.semibold))
            HStack {
                Text("当前进度").font(.system(size:11)).foregroundStyle(Blue.muted);Spacer()
                Text((task["progress"]["attempt_count"].isNull ? "0" : task["progress"]["attempt_count"].text)+" / "+task["progress"]["attempt_limit"].text).font(.system(size:15,weight:.semibold)).foregroundStyle(Blue.accent)
            }
            ProgressView(value:progress).tint(Blue.accent)
            HStack {
                BlueMetric(label:"投注金额",value:Display.money(task["settings"]["amount"])+" 元")
                Rectangle().fill(Blue.divider).frame(width:1,height:34)
                BlueMetric(label:"盈亏",value:Display.money(pnl,cents:true),color:Blue.pnl(pnl))
            }.padding(.top,2)
        }.padding(16).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
    }
    private func confirm() async {
        guard let intent,!saving else { return }
        self.intent = nil;saving = true;error = nil
        defer { saving = false }
        do { try await intent.perform(in:session) }
        catch is CancellationError { error = "账户或任务状态已变化，请重新确认。" }
        catch { self.error = error.localizedDescription+"；未自动重试，请核对任务状态。" }
        await session.load([Endpoints.tasks,Endpoints.summary])
    }
    private var progress:Double {
        let limit = task["progress"]["attempt_limit"].double ?? 0
        guard limit > 0 else { return 0 }
        return min(1,max(0,(task["progress"]["attempt_count"].double ?? 0)/limit))
    }
}

struct NativeProfile: View {
    @EnvironmentObject private var session:NativeSession
    @State private var error:String?
    @State private var signingOut = false
    @State private var showLogout = false
    @AppStorage("native-appearance") private var appearance = "light"
    var body: some View {
        let account = session.resource("/api/account").value
        let telegram = session.resource(Endpoints.telegram).value
        NativeScroll(top:22) {
            VStack(spacing:10) {
                NavigationLink { NativeProfileEditor() } label:{ avatar(account["profile"]["avatar_image"].text) }.accessibilityLabel("编辑个人资料").accessibilityIdentifier("profile-edit")
                Text(account["profile"]["nickname"].isNull ? session.user["username"].text : account["profile"]["nickname"].text).font(.system(size:26,weight:.semibold))
                Text("UID "+session.user["id"].text).font(.system(size:10)).tracking(0.6).foregroundStyle(Blue.muted)
            }.frame(maxWidth:.infinity).padding(.bottom,24)
            NavigationLink { NativeTelegram() } label: {
                HStack(spacing:10) {
                    Image(systemName:"link").font(.system(size:20)).frame(width:35,height:35).background(Blue.soft,in:RoundedRectangle(cornerRadius:13))
                    VStack(alignment:.leading,spacing:5) { Text("账户连接").font(.system(size:14,weight:.semibold));Text(telegram["connected"].flag ? "Telegram · 会话有效" : "Telegram · 等待连接").font(.system(size:10)).foregroundStyle(Blue.muted) }
                    Spacer();Text(telegram["connected"].flag ? "已连接" : "未连接").font(.system(size:9)).padding(6).background(Blue.soft,in:Capsule());Image(systemName:"chevron.right").font(.system(size:12))
                }.padding(15).blueGlass(radius:28)
            }.buttonStyle(.plain)
            LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible(),spacing:12)],spacing:12) {
                NavigationLink { NativeSecurity() } label:{ tile("账号安全",symbol:"checkmark.shield",subtitle:"账户与登录保护") }.accessibilityIdentifier("profile-security")
                NavigationLink { NativeNotifications() } label:{ tile("通知",symbol:"bell",subtitle:"状态与连接提醒") }.accessibilityIdentifier("profile-notifications")
                NavigationLink { NativeAppearance() } label:{ tile("外观",symbol:"circle.lefthalf.filled",subtitle:appearance == "dark" ? "深色" : "浅色") }.accessibilityIdentifier("profile-appearance")
                NavigationLink { NativeDiagnostics() } label:{ tile("连接诊断",symbol:"wifi",subtitle:telegram["connected"].flag ? "连接正常" : "等待连接") }.accessibilityIdentifier("profile-diagnostics")
            }.buttonStyle(.plain).padding(.top,7)
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
            Button { showLogout = true } label:{ Text("退出登录").font(.system(size:12,weight:.medium)).foregroundStyle(Blue.profit).frame(maxWidth:.infinity).frame(height:47).blueGlass(radius:28) }.disabled(signingOut).padding(.top,12)
            ReadFeedback(resource:session.resource("/api/account")) { Task { await session.load("/api/account") } }
        }.nativeReads(["/api/account",Endpoints.telegram])
            .confirmationDialog("退出登录？",isPresented:$showLogout,titleVisibility:.visible) {
                Button("退出登录",role:.destructive) { Task { signingOut = true;defer { signingOut = false };do { try await session.logout() } catch { self.error = error.localizedDescription } } }
            }.accessibilityIdentifier("native-profile")
    }
    private func avatar(_ source:String) -> some View {
        Group {
            if source.hasPrefix("data:image/"), let raw = source.split(separator:",",maxSplits:1).last.flatMap({ Data(base64Encoded:String($0)) }), let image = UIImage(data:raw) { Image(uiImage:image).resizable().scaledToFill() }
            else { Image(systemName:"person.fill").resizable().scaledToFit().padding(12).foregroundStyle(Blue.soft).background(Blue.accent) }
        }.frame(width:70,height:70).clipShape(Circle()).padding(5).background(Circle().fill(.white.opacity(0.5))).overlay(Circle().stroke(.white,lineWidth:1))
    }
    private func tile(_ name:String,symbol:String,subtitle:String) -> some View {
        VStack(spacing:9) {
            Image(systemName:symbol).font(.system(size:22)).frame(width:40,height:40).background(Blue.soft,in:RoundedRectangle(cornerRadius:16))
            Text(name).font(.system(size:14,weight:.semibold))
            Text(subtitle).font(.system(size:9)).foregroundStyle(Blue.muted)
        }.frame(maxWidth:.infinity).frame(height:124).blueGlass(radius:28)
    }
}
