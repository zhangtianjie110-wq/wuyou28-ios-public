import SwiftUI
import Charts

struct NativeAssets: View {
    @EnvironmentObject private var session:NativeSession
    @State private var period = "day"
    @State private var date = Date()
    var path:String { Endpoints.query("/api/funds/history",LedgerDates.bounds(period,date).merging(["period":period]) { _,new in new }) }
    var recordPath:String { Endpoints.query("/api/client/records",LedgerDates.bounds(period,date)) }
    var body: some View {
        let history = session.resource(path)
        let rows = history.value["items"].rows.filter { $0["balance"].double != nil && $0["observed_at"].double != nil }
        NativeScroll {
            Picker("时间范围",selection:$period) { Text("日").tag("day");Text("周").tag("week");Text("月").tag("month");Text("全部").tag("all") }.pickerStyle(.segmented)
            DatePicker("日期",selection:$date,in:...Date(),displayedComponents:.date).environment(\.timeZone,LedgerDates.calendar.timeZone).frame(minHeight:44)
            HStack {
                BlueMetric(label:"账户余额",value:Display.money(session.resource(Endpoints.tasks).value["funds"]["current_balance"]))
                BlueMetric(label:"已结算盈亏",value:Display.money(session.resource(recordPath).value["summary"]["confirmed_pnl"],cents:true))
            }.padding(20).blueGlass()
            VStack(alignment:.leading,spacing:16) {
                Text("余额趋势").font(.system(size:16,weight:.semibold))
                if rows.count >= 2 {
                    Chart(Array(rows.enumerated()),id:\.offset) { item in
                        LineMark(x:.value("时间",Date(timeIntervalSince1970:item.element["observed_at"].double!)),y:.value("余额",item.element["balance"].double!)).foregroundStyle(Blue.accent)
                    }.chartXScale(domain:.automatic(includesZero:false)).chartYScale(domain:.automatic(includesZero:false))
                        .chartXAxis { AxisMarks(values:.automatic(desiredCount:3)) { _ in AxisGridLine();AxisValueLabel(format:.dateTime.hour().minute()) } }
                        .environment(\.timeZone,LedgerDates.calendar.timeZone).frame(height:180)
                } else { Text(rows.isEmpty ? "暂无余额历史" : "余额证据点不足，暂不绘制曲线").font(.footnote).foregroundStyle(Blue.muted).frame(maxWidth:.infinity,minHeight:90) }
            }.padding(20).blueGlass()
            ReadFeedback(resource:history) { Task { await session.load(path) } }
            ReadFeedback(resource:session.resource(recordPath)) { Task { await session.load(recordPath) } }
            NativeAssetCalendar(month:date)
        }.background { BlueCanvas(home:false) }.navigationTitle("资产").task(id:path) { await session.load([path,Endpoints.tasks,recordPath]) }
    }
}

struct NativeConditionDetail: View {
    let row:JSONValue
    let analysis:Bool
    @EnvironmentObject private var session:NativeSession
    @State private var plan = 0
    @State private var saving = false
    @State private var error:String?
    var path:String { Endpoints.query("/api/auto-simulation/condition",["key":row["key"].text]) }
    var occurrencePath:String { Endpoints.query("/combination/occurrences.json",["key":row["key"].text,"limit":"100"]) }
    var body: some View {
        let resource = session.resource(path), items = resource.value["items"].rows
        let selected = items.indices.contains(plan) ? items[plan] : .null
        NativeScroll {
            HStack {
                BlueMetric(label:"条件编号",value:row["number"].text)
                BlueMetric(label:"条件内容",value:Display.conditionLabel(row["label"]))
            }.padding(20).blueGlass()
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            if !items.isEmpty {
                Text("选择方案").font(.system(size:13,weight:.semibold)).frame(maxWidth:.infinity,alignment:.leading)
                Picker("方案",selection:$plan) {
                    ForEach(items.indices,id:\.self) { index in Text(items[index]["planName"].text).tag(index) }
                }.pickerStyle(.menu)
                VStack(spacing:20) {
                    Text(selected["phase"].text).font(.footnote).foregroundStyle(Blue.muted)
                    Text(selected["planName"].text).font(.system(size:22,weight:.semibold))
                    HStack {
                        BlueMetric(label:"准确率",value:selected["settledAccuracy"].double.map { String(format:"%.1f%%",$0*100) } ?? "—",color:Blue.accent)
                        BlueMetric(label:"当前进度",value:selected["attempts"].text+" / "+selected["cap"].text)
                    }
                }.padding(24).blueGlass()
                Button { Task { await favorite() } } label:{ Label(isFavorite ? "取消收藏" : "收藏条件",systemImage:isFavorite ? "star.fill" : "star").frame(maxWidth:.infinity,minHeight:48).blueGlass(radius:20) }.disabled(saving)
            }
            if analysis { NativeOccurrences(path:occurrencePath) }
            NavigationLink { NativeRecords(conditionKey:row["key"].text) } label:{ Label("历史投注记录",systemImage:"list.bullet.rectangle").frame(minHeight:44) }
            if let error { Text(error).foregroundStyle(Blue.profit).font(.footnote) }
        }.navigationTitle(row["number"].text).task { await session.loadIfStale([path,"/api/combination-favorites"]) }
    }
    private var isFavorite:Bool { session.resource("/api/combination-favorites").value["keys"].rows.contains(row["key"]) }
    private func favorite() async {
        guard !saving else { return };saving = true;defer { saving = false }
        do {
            _ = try await session.write("/api/combination-favorites",body:["key":row["key"],"saved":.bool(!isFavorite)],method:"PATCH")
            await session.load([path,"/api/combination-favorites"])
            await session.refreshConditionLists()
        } catch { self.error = error.localizedDescription }
    }
}

struct NativeOccurrences: View {
    let path:String
    @EnvironmentObject private var session:NativeSession
    @Environment(\.nativeActive) private var active
    @State private var sample = 100
    @State private var visible = 20
    @State private var selected:Int?
    @State private var retry = 0
    private var requestPath:String {
        var parts = URLComponents(string:path)!
        var items = parts.queryItems ?? [];items.removeAll { $0.name == "limit" };items.append(URLQueryItem(name:"limit",value:String(sample)));parts.queryItems = items
        return parts.string ?? path
    }
    private var conditionKey:String { URLComponents(string:path)?.queryItems?.first { $0.name == "key" }?.value ?? "" }
    var body: some View {
        let resource = session.resource(requestPath), data = resource.value
        VStack(alignment:.leading,spacing:16) {
            Picker("样本次数",selection:$sample) { Text("100").tag(100);Text("200").tag(200);Text("500").tag(500);Text("1000").tag(1000);Text("全部").tag(0) }.pickerStyle(.segmented)
            Text("历史间隔").font(.system(size:16,weight:.semibold))
            ReadFeedback(resource:resource) { retry += 1 }
            if data["ready"].flag {
                Chart(Array(data["hits"].rows.enumerated()),id:\.offset) { item in
                    if let gap = item.element["gap"].double { BarMark(x:.value("次数",item.offset),y:.value("间隔",gap)).foregroundStyle(Blue.accent) }
                }.chartScrollableAxes(.horizontal).chartXVisibleDomain(length:20).chartXSelection(value:$selected).frame(height:160)
                if let selected,data["hits"].rows.indices.contains(selected) {
                    let row = data["hits"].rows[selected]
                    NavigationLink("第 \(row["end"].rows.first?.text ?? "—") 期 · 间隔 \(row["gap"].text) 期") { NativeOccurrenceDetail(key:conditionKey,issue:row["end"].rows.first?.text ?? "") }.font(.footnote).frame(minHeight:44)
                }
                ForEach(Array(data["hits"].rows.reversed().prefix(visible).enumerated()),id:\.offset) { item in
                    NavigationLink { NativeOccurrenceDetail(key:conditionKey,issue:item.element["end"].rows.first?.text ?? "") } label:{
                        HStack { Text(item.element["end"].rows.first?.text ?? "—");Spacer();Text(item.element["gap"].text+" 期") }.font(.footnote).frame(minHeight:44)
                    }
                }
                if visible<data["hits"].rows.count { Button("加载更多") { visible += 20 }.frame(minHeight:44) }
            } else if resource.loadedAt != nil { Text(data["state"].text == "building" ? "历史数据正在准备" : "暂无历史记录").font(.footnote).foregroundStyle(Blue.muted) }
        }.padding(20).blueGlass()
            .task(id:requestPath+String(active)+String(retry)) {
                guard active else { return }
                await session.loadWhenReady(requestPath)
            }.onChange(of:sample) { _,_ in visible = 20;selected = nil }
    }
}

struct NativeTaskDetail: View {
    let task:JSONValue
    @EnvironmentObject private var session:NativeSession
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var deletion:TaskControlIntent?
    @State private var deleting = false
    @State private var error:String?
    var path:String { "/api/combination-tasks/"+task["id"].text+"/records" }
    private var current:JSONValue { session.resource(Endpoints.tasks).value["items"].rows.first { $0["id"] == task["id"] } ?? task }
    var body: some View {
        NativeScroll {
            NativeTaskCard(task:current)
            VStack(alignment:.leading,spacing:16) {
                Text("条件 / 方案").font(.system(size:11)).foregroundStyle(Blue.muted)
                Text(current["settings"]["key"].text+" · "+current["settings"]["signal_plan"].text).font(.footnote)
                Text("累计止盈 / 止损").font(.system(size:11)).foregroundStyle(Blue.muted)
                Text((current["settings"]["profit"].isNull ? "未设置" : Display.money(current["settings"]["profit"]))+" / "+(current["settings"]["loss"].isNull ? "未设置" : Display.money(current["settings"]["loss"])))
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20).blueGlass()
            NavigationLink { NativeReadList(title:"执行动态",path:"/api/tasks/"+task["id"].text+"/timeline") } label:{ Label("执行动态",systemImage:"list.bullet.rectangle").frame(maxWidth:.infinity,minHeight:48).blueGlass(radius:20) }
            NativeReadListBody(title:"历史投注记录",path:path)
            NavigationLink("查看全部投注记录") { NativeRecords(taskID:task["id"].text) }.frame(minHeight:44)
            Button("删除任务",role:.destructive) { deletion = TaskControlIntent(task:current,authorizationID:session.authorizationID);confirmDelete = true }
                .frame(minHeight:44).disabled(deleting).accessibilityIdentifier("task-delete")
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit) }
        }.navigationTitle(current["name"].text).task { await session.load([path,Endpoints.tasks,Endpoints.summary]) }.accessibilityIdentifier("native-task-detail")
            .confirmationDialog("删除任务",isPresented:$confirmDelete,titleVisibility:.visible) {
                Button("删除并保留历史记录",role:.destructive) { Task { await remove() } }
            } message:{ Text("将停止并删除当前任务，全部历史投注及待核对记录保留。此操作不会退款、重发或结算订单。") }
    }
    private func remove() async {
        guard let deletion,!deleting else { return };deleting = true;error = nil;defer { deleting = false }
        do {
            try await deletion.delete(in:session)
            await session.load([Endpoints.tasks,Endpoints.summary]);dismiss()
        } catch { self.error = error.localizedDescription+"；未自动重试，请核对任务列表。" }
    }
}

struct NativeReadList: View {
    let title:String
    let path:String
    var body: some View { NativeScroll { NativeReadListBody(title:title,path:path) }.navigationTitle(title) }
}

struct NativeReadListBody: View {
    let title:String
    let path:String
    @EnvironmentObject private var session:NativeSession
    var body: some View {
        let resource = session.resource(path), rows = resource.value["items"].rows
        VStack(alignment:.leading,spacing:14) {
            Text(title).font(.system(size:17,weight:.semibold))
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            ForEach(Array(rows.enumerated()),id:\.offset) { item in
                VStack(alignment:.leading,spacing:8) {
                    HStack { Text(item.element["issue"].isNull ? item.element["nbr"].isNull ? item.element["event"].text : item.element["nbr"].text : item.element["issue"].text).fontWeight(.semibold);Spacer();Text(item.element["amount"].isNull ? "" : Display.money(item.element["amount"],cents:true)) }
                    if !item.element["delivery"].isNull {
                        HStack { Text(Display.orderStatus(item.element));Spacer();Text(Display.money(item.element["pnl"],cents:true)).foregroundStyle(Blue.pnl(item.element["pnl"])) }
                    } else { Text(item.element["number"].isNull ? item.element["detail"].text : item.element["number"].text) }
                    Divider().overlay(Blue.divider)
                }.font(.system(size:13))
            }
            if resource.loadedAt != nil && rows.isEmpty {
                if path == Endpoints.telegram { Text(resource.value["connected"].flag ? "已连接" : "未连接") }
                else if path == "/healthz" { Text(resource.value["status"].text) }
                else { Text("暂无记录").foregroundStyle(Blue.muted) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(20).blueGlass().task(id:path) { await session.load(path) }
    }
}
