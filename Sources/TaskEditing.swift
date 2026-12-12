import SwiftUI

struct TaskControlIntent {
    let task:JSONValue
    let authorizationID:UUID
    var running:Bool { task["state"].text == "running" }
    @MainActor func perform(in session:NativeSession) async throws {
        guard let current = session.resource(Endpoints.tasks).value["items"].rows.first(where:{ $0["id"] == task["id"] }),
              current["state"] == task["state"] else { throw CancellationError() }
        _ = try await session.write("/api/tasks/"+task["id"].text,body:["state":.string(running ? "paused" : "running")],method:"PATCH",authorizationID:authorizationID)
    }
    @MainActor func delete(in session:NativeSession) async throws {
        guard let current = session.resource(Endpoints.tasks).value["items"].rows.first(where:{ $0["id"] == task["id"] }),current == task else { throw CancellationError() }
        _ = try await session.write("/api/tasks/"+task["id"].text+"?delete_records=false",body:[:],method:"DELETE",authorizationID:authorizationID)
    }
}

struct NativeTaskDraft {
    static let plans = ["original-long-gap-reference","refinement-challenger","cold-comparator","continuous-baseline"]
    static let planNames = ["长间隔","精细间隔","偏冷遗漏","连续入场"]
    let task:JSONValue
    var name:String
    var key:String
    var plan:String
    var amount:String
    var window:String
    var profit:String
    var loss:String
    init(task:JSONValue = .null) {
        self.task = task
        name = task["name"].isNull ? "" : task["name"].text
        let settings = task["settings"]
        key = settings["key"].isNull ? "" : settings["key"].text
        plan = settings["signal_plan"].isNull ? Self.plans[0] : settings["signal_plan"].text
        amount = settings["amount"].isNull ? "1" : settings["amount"].text
        window = settings["execution_window"].isNull ? "" : settings["execution_window"].text
        profit = settings["profit"].isNull ? "" : settings["profit"].text
        loss = settings["loss"].isNull ? "" : settings["loss"].text
    }
    func payload(conditionName:String) throws -> [String:JSONValue] {
        guard !key.isEmpty,Self.plans.contains(plan) else { throw APIError(status:0,message:"请选择条件和入场方案") }
        guard !amount.isEmpty,amount.allSatisfy({ $0.isASCII && $0.isNumber }),let stake = Int(amount),(1...20000).contains(stake) else {
            throw APIError(status:0,message:"每次起投金额须为 1～20000 的整数")
        }
        guard window.count <= 19,window.first != "0",!window.isEmpty,window.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            throw APIError(status:0,message:"请选择有效的投注窗口")
        }
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let finalName = title.isEmpty ? conditionName : title
        guard !finalName.isEmpty,finalName.count <= 40 else { throw APIError(status:0,message:"任务名称最多 40 个字符") }
        var settings:[String:JSONValue]
        if case .object(let original) = task["settings"] { settings = original }
        else { settings = ["entry":.string("condition"),"budget_mode":.string("principal"),"bet_limit":.null] }
        settings["key"] = .string(key);settings["signal_plan"] = .string(plan)
        settings["amount"] = .number(Decimal(stake));settings["execution_window"] = .string(window)
        settings["profit"] = try optionalMoney(profit);settings["loss"] = try optionalMoney(loss)
        return ["task_id":task["id"],"name":.string(finalName),"settings":.object(settings)]
    }
    private func optionalMoney(_ text:String) throws -> JSONValue {
        if text.isEmpty { return .null }
        let parts = text.split(separator:".",omittingEmptySubsequences:false)
        guard parts.count <= 2,!parts[0].isEmpty,parts[0].allSatisfy({ $0.isASCII && $0.isNumber }),
              parts.count == 1 || (parts[1].count <= 2 && !parts[1].isEmpty && parts[1].allSatisfy({ $0.isASCII && $0.isNumber })),
              let value = Decimal(string:text,locale:Locale(identifier:"en_US_POSIX")),value > 0,value <= 100000000 else {
            throw APIError(status:0,message:"止盈止损须为大于 0、最多两位小数且不超过 100000000 的金额")
        }
        return .number(value)
    }
}

struct NativeTaskEditor:View {
    @EnvironmentObject private var session:NativeSession
    @Environment(\.dismiss) private var dismiss
    @State private var draft:NativeTaskDraft
    @State private var authorizationID:UUID?
    @State private var prepared = false
    @State private var saving = false
    @State private var error:String?
    @FocusState private var focused:String?
    init(task:JSONValue = .null) { _draft = State(initialValue:NativeTaskDraft(task:task)) }
    private var conditionNames:[String:JSONValue] {
        var names:[String:JSONValue] = [:]
        if case .object(let value) = session.resource(Endpoints.tasks).value["favorites"]["names"] { names = value }
        if !draft.task.isNull,names[draft.key] == nil { names[draft.key] = .string(draft.key) }
        return names
    }
    private var windows:[String] {
        var result = session.resource(Endpoints.telegram).value["targets"].rows.map { $0["chat_id"].text }
        if !draft.task.isNull,!draft.window.isEmpty,!result.contains(draft.window) { result.append(draft.window) }
        return result
    }
    private var entryPath:String { Endpoints.query("/api/combination-entry",["key":draft.key,"plan":draft.plan]) }
    var body:some View {
        NativeScroll(bottom:124) {
            VStack(alignment:.leading,spacing:16) {
                Text("收藏条件").font(.footnote).foregroundStyle(Blue.muted)
                Picker("收藏条件",selection:$draft.key) {
                    Text("请选择条件").tag("")
                    ForEach(conditionNames.keys.sorted(),id:\.self) { key in Text(conditionNames[key]?.text ?? key).tag(key) }
                }.disabled(!draft.task.isNull || saving).accessibilityIdentifier("task-condition")
                Text("入场方案").font(.footnote).foregroundStyle(Blue.muted)
                Picker("入场方案",selection:$draft.plan) {
                    ForEach(NativeTaskDraft.plans.indices,id:\.self) { i in Text(NativeTaskDraft.planNames[i]).tag(NativeTaskDraft.plans[i]) }
                }.disabled(saving)
                HStack(alignment:.top,spacing:16) {
                    input("每次起投金额",value:$draft.amount,id:"task-amount",keyboard:.numberPad)
                    VStack(alignment:.leading,spacing:8) {
                        Text("投注窗口").font(.footnote).foregroundStyle(Blue.muted)
                        Picker("投注窗口",selection:$draft.window) {
                            Text("请选择窗口").tag("");ForEach(windows,id:\.self) { Text($0).tag($0) }
                        }.disabled(saving).accessibilityIdentifier("task-window")
                    }
                }
                if windows.isEmpty { Text("连接并添加窗口后可保存；请先在“我的”配置账户连接。 ").font(.footnote).foregroundStyle(Blue.muted) }
                else if !session.resource(Endpoints.telegram).value["connected"].flag { Text("尚未连接，可先保存后连接。").font(.footnote).foregroundStyle(Blue.muted) }
                input("任务名称",value:$draft.name,id:"task-name")
                HStack(alignment:.top,spacing:16) {
                    input("累计止盈",value:$draft.profit,id:"task-profit",keyboard:.decimalPad)
                    input("累计止损",value:$draft.loss,id:"task-loss",keyboard:.decimalPad)
                }
            }.padding(20).blueGlass()
            budget
            if !draft.key.isEmpty { ReadFeedback(resource:session.resource(entryPath)) { Task { await session.load(entryPath) } } }
            ReadFeedback(resource:session.resource(Endpoints.telegram)) { Task { await session.load(Endpoints.telegram) } }
            if let error { Text(error).font(.footnote).foregroundStyle(Blue.profit).accessibilityIdentifier("task-editor-error") }
            Button { Task { await save() } } label: {
                HStack { Spacer();if saving { ProgressView().tint(.white) };Text("保存任务").fontWeight(.semibold);Spacer() }
                    .frame(minHeight:48).background(Blue.accent,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(.white)
            }.disabled(saving || !prepared || draft.key.isEmpty || windows.isEmpty).accessibilityIdentifier("task-save")
        }.background { BlueCanvas(home:false) }
            .toolbarBackground(Color(hex:0xe1effc),for:.navigationBar).toolbarBackground(.visible,for:.navigationBar)
            .navigationTitle(draft.task.isNull ? "新建任务" : "编辑任务").accessibilityIdentifier("native-task-editor")
            .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer();Button("完成") { focused = nil } } }
            .task {
                guard !prepared else { return }
                authorizationID = session.authorizationID
                await session.load([Endpoints.tasks,Endpoints.telegram])
                if draft.key.isEmpty { draft.key = conditionNames.keys.sorted().first ?? "" }
                if draft.window.isEmpty { draft.window = windows.first ?? "" }
                prepared = true
            }
            .task(id:entryPath) { if !draft.key.isEmpty { await session.load(entryPath) } }
    }
    private var budget:some View {
        let value = session.resource(entryPath).value
        let total = value["total_attempts"].isNull ? value["attempts"] : value["total_attempts"]
        let remaining = value["remaining_attempts"].decimal
        let amount = Int(draft.amount).flatMap { (1...20000).contains($0) ? Decimal($0) : nil }
        return VStack(spacing:12) {
            HStack { Text("方案次数");Spacer();Text(total.isNull ? "—" : total.text+" 次") }
            HStack { Text("剩余次数");Spacer();Text(remaining.map { NSDecimalNumber(decimal:$0).stringValue+" 次" } ?? "—") }
            HStack { Text("本金预算");Spacer();Text(amount.flatMap { stake in remaining.map { Display.money(.number(stake * $0))+" 元" } } ?? "—") }
            Text("按起投金额 × 剩余次数估算").font(.footnote).foregroundStyle(Blue.muted)
        }.font(.system(size:14)).padding(20).blueGlass()
    }
    private func input(_ title:String,value:Binding<String>,id:String,keyboard:UIKeyboardType = .default) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(title).font(.footnote).foregroundStyle(Blue.muted)
            TextField(title,text:value).font(.system(size:16)).keyboardType(keyboard).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(10).frame(minHeight:44).background(Blue.soft,in:RoundedRectangle(cornerRadius:10))
                .focused($focused,equals:id).disabled(saving).accessibilityIdentifier(id)
        }
    }
    private func save() async {
        guard !saving,let authorizationID else { return }
        saving = true;error = nil;focused = nil;defer { saving = false }
        do {
            let body = try draft.payload(conditionName:conditionNames[draft.key]?.text ?? "")
            _ = try await session.write("/api/client/tasks",body:body,authorizationID:authorizationID)
            await session.load([Endpoints.tasks,Endpoints.summary]);dismiss()
        } catch is CancellationError { error = "账户或任务已变化，请返回后重新打开配置。" }
        catch { self.error = error.localizedDescription+"；未自动重试，请先核对任务列表。" }
    }
}
