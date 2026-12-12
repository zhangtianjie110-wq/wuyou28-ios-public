import SwiftUI

struct NativeDrawHistory:View {
    @EnvironmentObject private var session:NativeSession
    @State private var issue = ""
    @State private var page = 1
    private var path:String { Endpoints.query("/api/draws",["page":String(page),"page_size":"50","issue":issue]) }
    var body:some View {
        let resource = session.resource(path),data = resource.value
        NativeScroll {
            TextField("搜索期号",text:$issue).font(.system(size:16)).keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled().padding(14).blueGlass(radius:18)
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            LazyVStack(spacing:10) {
                ForEach(data["items"].rows,id:\.selfID) { row in
                    HStack {
                        VStack(alignment:.leading,spacing:6) { Text(row["nbr"].text+" 期").fontWeight(.semibold);Text(row["time"].text).font(.caption).foregroundStyle(Blue.muted) };Spacer()
                        Text(row["number"].text).font(.system(size:14,weight:.medium)).monospacedDigit()
                    }.padding(16).blueGlass(radius:20)
                }
            }
            HStack {
                Button("上一页") { page -= 1 }.disabled(page <= 1 || resource.loading);Spacer()
                Text("第 \(page) 页").font(.footnote);Spacer()
                Button("下一页") { page += 1 }.disabled(resource.loading || page*50 >= (data["total"].integer ?? 0))
            }.frame(minHeight:44)
            if resource.loadedAt != nil,data["items"].rows.isEmpty { Text("暂无匹配开奖").foregroundStyle(Blue.muted) }
        }.background { BlueCanvas(home:false) }.navigationTitle("开奖走势").onChange(of:issue) { _,_ in page = 1 }.nativeReads([path]).refreshable { await session.load(path) }
    }
}

struct NativeOccurrenceDetail:View {
    let key:String
    let issue:String
    @EnvironmentObject private var session:NativeSession
    private var path:String { Endpoints.query("/combination/occurrence-detail.json",["key":key,"issue":issue]) }
    var body:some View {
        let resource = session.resource(path)
        NativeScroll {
            ReadFeedback(resource:resource) { Task { await session.load(path) } }
            ForEach(Array(resource.value["draws"].rows.enumerated()),id:\.offset) { item in
                let row = item.element.rows
                if row.count >= 3 {
                    HStack { VStack(alignment:.leading,spacing:8) { Text(row[0].text+" 期").fontWeight(.semibold);Text(row[1].text).font(.caption).foregroundStyle(Blue.muted) };Spacer();Text(row[2].text).font(.footnote) }.padding(18).blueGlass()
                }
            }
        }.background { BlueCanvas(home:false) }.navigationTitle("出现详情").task(id:path) { await session.load(path) }
    }
}
