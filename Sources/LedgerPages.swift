import SwiftUI
import Charts

enum LedgerDates {
    static var calendar:Calendar { var c = Calendar(identifier:.gregorian);c.timeZone = TimeZone(identifier:"Asia/Shanghai")!;c.firstWeekday = 2;return c }
    static func key(_ date:Date)->String { let f = DateFormatter();f.calendar = calendar;f.timeZone = calendar.timeZone;f.dateFormat = "yyyy-MM-dd";f.locale = Locale(identifier:"en_US_POSIX");return f.string(from:date) }
    static func bounds(_ range:String,_ date:Date)->[String:String] {
        guard range != "all" else { return [:] }
        let component:Calendar.Component = range == "week" ? .weekOfYear : range == "month" ? .month : .day
        guard let interval = calendar.dateInterval(of:component,for:date) else { return [:] }
        return ["start":key(interval.start),"end":key(interval.end.addingTimeInterval(-1))]
    }
}

struct NativeRecords:View {
    var conditionKey = ""
    var taskID = ""
    @EnvironmentObject private var session:NativeSession
    @State private var range:String
    @State private var date:Date
    @State private var filter = ""
    @State private var cursors = [""]
    init(conditionKey:String = "",taskID:String = "",initialRange:String = "all",date:Date = Date()) { self.conditionKey = conditionKey;self.taskID = taskID;_range = State(initialValue:initialRange);_date = State(initialValue:date) }
    private var path:String {
        if !taskID.isEmpty { return Endpoints.query("/api/combination-tasks/"+taskID+"/records",cursors.last == "" ? [:] : ["before":cursors.last ?? ""]) }
        var params = LedgerDates.bounds(range,date);params["filter"] = filter
        if !conditionKey.isEmpty { params["key"] = conditionKey }
        if let cursor = cursors.last,!cursor.isEmpty { params["before"] = cursor }
        return Endpoints.query("/api/client/records",params)
    }
    var body:some View {
        let resource = session.resource(path),data = resource.value
        NativeScroll {
            if taskID.isEmpty {
            Picker("时间范围",selection:$range) { Text("日").tag("day");Text("周").tag("week");Text("月").tag("month");Text("全部").tag("all") }.pickerStyle(.segmented)
            if range != "all" { DatePicker("记录日期",selection:$date,in:...Date(),displayedComponents:.date).environment(\.timeZone,LedgerDates.calendar.timeZone).frame(minHeight:44) }
            Picker("记录筛选",selection:$filter) { Text("全部").tag("");Text("待核对").tag("pending");Text("已结算").tag("settled") }.pickerStyle(.segmented).accessibilityIdentifier("records-filter")
            HStack {
                BlueMetric(label:"已结算盈亏",value:Display.money(data["summary"]["confirmed_pnl"],cents:true),color:Blue.pnl(data["summary"]["confirmed_pnl"]))
                BlueMetric(label:"记录笔数",value:data["summary"]["count"].text)
                BlueMetric(label:"待核对",value:data["summary"]["pending"].text)
            }.padding(20).blueGlass()
            }
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            LazyVStack(spacing:12) {
                ForEach(data["items"].rows,id:\.selfID) { row in
                    NavigationLink { NativeRecordDetail(row:row) } label:{ NativeRecordRow(row:row) }.buttonStyle(.plain).accessibilityIdentifier("record-"+row["id"].text)
                }
            }
            if resource.loadedAt != nil,data["items"].rows.isEmpty { Text("当前日期和筛选下暂无记录").font(.footnote).foregroundStyle(Blue.muted) }
            HStack {
                Button("上一页") { cursors.removeLast() }.disabled(cursors.count <= 1 || resource.loading)
                Spacer();Text("第 \(cursors.count) 页").font(.footnote);Spacer()
                Button("下一页") { if !data["next_before"].isNull { cursors.append(data["next_before"].text) } }.disabled(resource.loading || !data["has_more"].flag || data["next_before"].isNull).accessibilityIdentifier("records-next")
            }.frame(minHeight:44)
        }.id(path).background { BlueCanvas(home:false) }.navigationTitle("投注记录").accessibilityIdentifier("native-records")
            .onChange(of:filter) { _,_ in cursors = [""] }.onChange(of:range) { _,_ in cursors = [""] }.onChange(of:date) { _,_ in cursors = [""] }
            .nativeReads([path]).refreshable { await session.load(path) }
    }
}

struct NativeRecordRow:View {
    let row:JSONValue
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                VStack(alignment:.leading,spacing:6) { Text(row["issue"].text+" 期").fontWeight(.semibold);Text(row["task_name"].text+" · "+Display.orderStatus(row)).font(.footnote).foregroundStyle(Blue.muted) };Spacer()
                VStack(alignment:.trailing,spacing:6) { Text(Display.money(row["pnl"],cents:true)).fontWeight(.semibold).foregroundStyle(Blue.pnl(row["pnl"]));Text("投入 "+Display.money(row["amount"],cents:true)).font(.footnote).foregroundStyle(Blue.muted) }
            }
            Divider().overlay(Blue.divider)
            HStack { Text(Display.prediction(row));Spacer();Text("开奖 "+row["actual"].text) }.font(.footnote).foregroundStyle(Blue.muted)
        }.padding(18).blueGlass()
    }
}

struct NativeRecordDetail:View {
    let row:JSONValue
    @EnvironmentObject private var session:NativeSession
    @State private var history = false
    var path:String { "/api/client/records/"+row["id"].text+"/events" }
    var body:some View {
        NativeScroll {
            VStack(spacing:14) { Text(Display.orderStatus(row)).font(.footnote);Text(Display.money(row["pnl"],cents:true)).font(.largeTitle.weight(.semibold)).foregroundStyle(Blue.pnl(row["pnl"]));Text("本期盈亏 · 元").font(.footnote).foregroundStyle(Blue.muted) }.frame(maxWidth:.infinity).padding(24)
            HStack {
                BlueMetric(label:"投入金额 · 元",value:Display.money(row["amount"],cents:true))
                BlueMetric(label:"返还金额 · 元",value:row["pnl"].decimal.flatMap { pnl in row["amount"].decimal.map { Display.money(.number($0+pnl),cents:true) } } ?? "—")
            }.padding(20).blueGlass()
            Picker("记录内容",selection:$history) { Text("订单详情").tag(false);Text("处理记录").tag(true) }.pickerStyle(.segmented)
            if history { NativeReadListBody(title:"处理记录",path:path) }
            else {
                VStack(spacing:16) {
                    LabeledContent("期号",value:row["issue"].text);LabeledContent("任务",value:row["task_name"].text)
                    LabeledContent("投注时间",value:row["created_at"].text);LabeledContent("开奖结果",value:row["actual"].text)
                    LabeledContent("订单编号",value:row["id"].text);LabeledContent("投递状态",value:Display.orderStatus(row))
                }.font(.footnote).padding(20).blueGlass()
            }
        }.background { BlueCanvas(home:false) }.navigationTitle("投注详情").accessibilityIdentifier("native-record-detail")
    }
}

struct NativeAssetCalendar:View {
    let month:Date
    @EnvironmentObject private var session:NativeSession
    private var days:[Date] {
        let c = LedgerDates.calendar,start = c.dateInterval(of:.month,for:month)!.start
        return (0..<(c.range(of:.day,in:.month,for:month)?.count ?? 0)).compactMap { c.date(byAdding:.day,value:$0,to:start) }
    }
    private var path:String { "/api/client/calendar?month="+String(LedgerDates.key(month).prefix(7)) }
    var body:some View {
        let resource = session.resource(path)
        VStack(spacing:12) {
            Text(String(LedgerDates.key(month).prefix(7))).font(.headline)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:7),spacing:6) {
                ForEach(["一","二","三","四","五","六","日"],id:\.self) { Text($0).font(.caption).foregroundStyle(Blue.muted) }
                ForEach(0..<((LedgerDates.calendar.component(.weekday,from:days.first ?? month)+5)%7),id:\.self) { _ in Color.clear.frame(height:44) }
                ForEach(days,id:\.self) { day in
                    let row = resource.value["items"].rows.first { $0["day"].text == LedgerDates.key(day) } ?? .null
                    NavigationLink { NativeRecords(initialRange:"day",date:day) } label:{
                        VStack(spacing:5) { Text("\(LedgerDates.calendar.component(.day,from:day))").font(.system(size:13));Text(Display.money(row["confirmed_pnl"],cents:true)).font(.system(size:8)).foregroundStyle(Blue.pnl(row["confirmed_pnl"])).lineLimit(1).minimumScaleFactor(0.6) }.frame(maxWidth:.infinity,minHeight:44)
                    }.disabled(LedgerDates.key(day)>LedgerDates.key(Date())).accessibilityLabel(LedgerDates.key(day)+"，待核对 \(row["pending"].integer ?? 0) 笔")
                }
            }
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
        }.padding(16).blueGlass().task(id:path) { await session.load(path) }
    }
}
