import SwiftUI

struct NativeInbox:View {
    @EnvironmentObject private var session:NativeSession
    @State private var filter = "all"
    @State private var cursors = [""]
    @State private var clearing = false
    @State private var busy = false
    @State private var through:JSONValue = .null
    @State private var authorizationID:UUID?
    @State private var error:String?
    private var path:String { Endpoints.query("/api/client/events",["filter":filter].merging(cursors.last == "" ? [:] : ["before":cursors.last ?? ""]) { _,new in new }) }
    var body:some View {
        let resource = session.resource(path),data = resource.value
        NativeScroll {
            Picker("消息筛选",selection:$filter) { Text("全部").tag("all");Text("未读").tag("unread");Text("已读").tag("read") }.pickerStyle(.segmented)
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            LazyVStack(spacing:12) {
                ForEach(data["items"].rows,id:\.selfID) { event in
                    NavigationLink { NativeMessage(event:event) } label:{
                        HStack(alignment:.top,spacing:12) {
                            Image(systemName:event["notification_kind"].text == "error" ? "link" : "bell").font(.title3).frame(width:38,height:38).background(Blue.soft,in:RoundedRectangle(cornerRadius:14))
                            VStack(alignment:.leading,spacing:8) {
                                HStack { Text(event["read"].flag ? "已读" : "未读").font(.caption).foregroundStyle(Blue.muted);Spacer() }
                                Text(event["notification_title"].text).font(.headline)
                                Text("第 "+event["issue"].text+" 期 · "+event["detail"].text).font(.footnote).foregroundStyle(Blue.muted)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(18).blueGlass()
                    }.buttonStyle(.plain).accessibilityIdentifier("message-"+event["id"].text)
                }
            }
            if resource.loadedAt != nil,data["items"].rows.isEmpty { Text("暂无相关消息").font(.footnote).foregroundStyle(Blue.muted) }
            HStack {
                Button("上一页") { cursors.removeLast() }.disabled(cursors.count == 1 || resource.loading);Spacer()
                Button("下一页") { if !data["next_before"].isNull { cursors.append(data["next_before"].text) } }.disabled(!data["has_more"].flag || resource.loading)
            }.frame(minHeight:44)
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("消息中心").nativeReads([path])
            .onChange(of:filter) { _,_ in cursors = [""] }
            .toolbar { ToolbarItem(placement:.topBarTrailing) {
                Button("清空") { through = data["items"].rows.map { $0["id"].integer ?? 0 }.max().map { .number(Decimal($0)) } ?? .null;authorizationID = session.authorizationID;clearing = true }.disabled(busy || data["items"].rows.isEmpty)
            } }
            .confirmationDialog("清空消息",isPresented:$clearing,titleVisibility:.visible) {
                Button("清空已显示的消息",role:.destructive) { Task { await clear() } }
            } message:{ Text("仅隐藏本次确认前的消息，不删除执行事件、订单或历史记录。新到达的消息保留。") }
    }
    private func clear() async {
        guard let authorizationID,!through.isNull,!busy else { return };busy = true;error = nil;defer { busy = false }
        do {
            _ = try await session.write("/api/client/events/clear",body:["through":through],authorizationID:authorizationID)
            cursors = [""];await session.load([path,"/api/client/events"])
        } catch { self.error = error.localizedDescription+"；未自动重试。" }
    }
}

struct NativeMessage:View {
    let event:JSONValue
    @EnvironmentObject private var session:NativeSession
    @State private var read = false
    @State private var error:String?
    var body:some View {
        NativeScroll {
            VStack(alignment:.leading,spacing:20) {
                Label("消息通知",systemImage:"bell").font(.footnote).foregroundStyle(Blue.muted)
                Text(event["notification_title"].text).font(.title2.weight(.semibold))
                Text(read || event["read"].flag ? "已读" : "未读").font(.footnote).foregroundStyle(Blue.muted)
                Divider();Text("第 "+event["issue"].text+" 期");Text(event["detail"].text)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20).blueGlass()
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.background { BlueCanvas(home:false) }.navigationTitle("消息详情").task {
            guard !event["read"].flag,!read else { return }
            let stamp = session.authorizationID
            do {
                _ = try await session.write("/api/client/events/read",body:["ids":.array([event["id"]])],authorizationID:stamp)
                read = true;await session.load(["/api/client/events",Endpoints.query("/api/client/events",["filter":"all"]),Endpoints.query("/api/client/events",["filter":"unread"]),Endpoints.query("/api/client/events",["filter":"read"])])
            } catch { self.error = error.localizedDescription+"；标记未自动重试。" }
        }
    }
}
