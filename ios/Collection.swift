import SwiftUI
import AVKit
import UniformTypeIdentifiers

struct Shelf: Codable {
    var favorites = [UUID]()
    var lists = [String:[UUID]]()
    var recent = [UUID]()
    var listened = [UUID:Double]()
    var plays = [UUID:Int]()
    var rate: Float = 1
    var active = [UUID]()
    static func load() -> Shelf {
        guard let data = UserDefaults.standard.data(forKey:"shelf.v1"),
              let saved = try? JSONDecoder().decode(Shelf.self,from:data) else { return Shelf() }
        return saved
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data,forKey:"shelf.v1") }
    }
    mutating func toggle(_ id: UUID, list: String? = nil) {
        var ids = list.map { lists[$0] ?? [] } ?? favorites
        if ids.contains(id) { ids.removeAll{$0 == id} } else { ids.append(id) }
        if let list = list { lists[list] = ids } else { favorites = ids }
        save()
    }
    mutating func forget(_ id: UUID) {
        favorites.removeAll{$0 == id}; recent.removeAll{$0 == id}; active.removeAll{$0 == id}
        for name in Array(lists.keys) { lists[name]?.removeAll{$0 == id} }
        listened[id] = nil; plays[id] = nil; save()
    }
}

struct CollectionPanel: View {
    @ObservedObject var player: Player
    @State private var mix = [UUID]()
    @State private var shuffle = 0
    @State private var name = ""
    @State private var group = "收藏"
    @State private var selection = ""
    @State private var remove = false
    @AppStorage("theme") private var theme = 0
    @Environment(\.presentationMode) private var presentation
    private var shelf: Shelf { player.shelf }
    private var all: [Song] { player.library.songs }
    private var groups: [String] {
        switch group {
        case "歌单": return shelf.lists.keys.sorted()
        case "歌手": return Set(all.map(\.artist)).sorted()
        case "专辑": return Set(all.map(\.album)).sorted()
        default: return []
        }
    }
    private var ids: [UUID] {
        switch group {
        case "收藏": return shelf.favorites
        case "最近": return shelf.recent
        case "歌单": return shelf.lists[selection] ?? []
        case "歌手": return all.filter{$0.artist == selection}.map(\.id)
        case "专辑": return all.filter{$0.album == selection}.map(\.id)
        case "排行": return all.sorted{ (shelf.listened[$0.id] ?? 0) > (shelf.listened[$1.id] ?? 0) }.map(\.id)
        default: return all.map(\.id)
        }
    }
    var body: some View {
        NavigationView {
            List {
                Section(header:Text("今日歌单 · "+DayMix.title(Calendar.current.component(.hour,from:Date())))) {
                    Button("播放本小时推荐") {
                        player.start(DayMix.make(all,shelf:shelf,seed:shuffle)); presentation.wrappedValue.dismiss()
                    }.disabled(all.isEmpty)
                    Button("换一批") { shuffle += 1; mix = DayMix.make(all,shelf:shelf,seed:shuffle) }
                    ForEach(mix.prefix(5),id:\.self) { id in
                        if let song = all.first(where:{$0.id == id}) { Text(song.title+" · "+song.artist).font(.caption) }
                    }
                    NavigationLink("听歌助手",destination:MusicAssistant(player:player))
                    NavigationLink("本地视频与歌单导入导出",destination:FileTools(player:player))
                    NavigationLink("批量补全标签、封面与歌词",destination:BatchMatch(player:player))
                }.onAppear { mix = DayMix.make(all,shelf:shelf,seed:shuffle) }
                Section(header:Text("播放设置")) {
                    Picker("外观",selection:$theme) {
                        Text("跟随系统").tag(0); Text("浅色").tag(1); Text("深色").tag(2)
                    }
                    Picker("倍速",selection:Binding(get:{shelf.rate},set:player.speed)) {
                        ForEach([Float(0.75),1,1.25,1.5,2],id:\.self) { rate in Text("\(rate,specifier:"%.3g") ×").tag(rate) }
                    }
                    Menu {
                        ForEach([15,30,45,60,90],id:\.self) { t in Button("\(t) 分钟") { player.sleep(t) } }
                        Button("取消定时") { player.sleep(0) }
                    } label: {
                        HStack {
                            Text("定时停止"); Spacer()
                            if let date = player.deadline { Text(date,style:.time) } else { Text("关闭") }
                        }
                    }
                    if !shelf.active.isEmpty { Button("退出歌单播放，恢复全库") { player.shelf.active = []; player.shelf.save() } }
                }
                Section(header:Text("累计收听 \(Int(shelf.listened.values.reduce(0,+)/60)) 分钟")) {
                    Picker("分类",selection:$group) {
                        ForEach(["收藏","最近","歌单","歌手","专辑","排行"],id:\.self) { Text($0).tag($0) }
                    }.pickerStyle(SegmentedPickerStyle()).onChange(of:group) { _ in selection = groups.first ?? "" }
                    if group == "歌单" {
                        HStack {
                            TextField("新歌单名称",text:$name)
                            Button("新建") {
                                player.shelf.lists[name] = []; player.shelf.save(); selection = name; name = ""
                            }.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty || shelf.lists[name] != nil)
                        }
                    }
                    if !groups.isEmpty {
                        Picker("选择",selection:$selection) {
                            ForEach(groups,id:\.self) { Text($0.isEmpty ? "未知专辑":$0).tag($0) }
                        }
                    }
                    if group == "歌单", shelf.lists[selection] != nil {
                        Button("移除此歌单") { remove = true }.foregroundColor(.red)
                    }
                    if !ids.isEmpty {
                        Button("播放这 \(ids.count) 首") { player.start(ids); presentation.wrappedValue.dismiss() }
                    }
                }
                Section(header:Text(group == "歌单" ? "点歌曲加入或移出歌单":"点歌曲播放")) {
                    ForEach(group == "歌单" && !selection.isEmpty ? all.map(\.id) : ids,id:\.self) { id in
                        if let s = all.first(where:{$0.id == id}) {
                            Button(action:{
                                if group == "歌单" { player.shelf.toggle(id,list:selection) }
                                else { player.start(ids,at:id); presentation.wrappedValue.dismiss() }
                            }) {
                                HStack {
                                    VStack(alignment:.leading) {
                                        Text(s.title)
                                        Text(s.artist).font(.caption).foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if group == "歌单" && ids.contains(id) { Image(systemName:"checkmark") }
                                    if group == "排行" { Text("\(Int(shelf.listened[id] ?? 0)) 秒").font(.caption) }
                                }
                            }
                        }
                    }
                }
            }.navigationTitle("我的音乐").navigationBarItems(trailing:Button("完成"){ presentation.wrappedValue.dismiss() })
            .alert(isPresented:$remove) {
                Alert(title:Text("移除歌单？保留全部音频。"),primaryButton:.destructive(Text("移除")) {
                    player.shelf.lists[selection] = nil; player.shelf.save(); selection = groups.first ?? ""
                },secondaryButton:.cancel())
            }
        }.navigationViewStyle(StackNavigationViewStyle())
    }
}

struct ListDocument: FileDocument {
    struct Entry: Codable {
        let title, artist, album: String
        let duration: Double
    }
    var entries: [Entry]
    static var readableContentTypes: [UTType] { [.json] }
    init(_ songs: [Song]) {
        entries = songs.map{Entry(title:$0.title,artist:$0.artist,album:$0.album,duration:$0.length)}
    }
    init(configuration:ReadConfiguration) throws {
        entries = try JSONDecoder().decode([Entry].self,from:configuration.file.regularFileContents ?? Data())
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(entries))
    }
}

struct FileTools: View {
    @ObservedObject var player: Player
    @State private var movie = false
    @State private var importing = false
    @State private var exporting = false
    @State private var name = ""
    @State private var doc = ListDocument([])
    @State private var video: AVPlayer?
    @State private var url: URL?
    @State private var result = ""
    var body: some View {
        Form {
            Section(header:Text("本地视频与 MV")) {
                if let video = video {
                    VideoPlayer(player:video).frame(height:215)
                    Button("结束观看") { close() }
                } else {
                    Button("从文件打开视频") { movie = true }
                }
                Text("仅播放自己有权使用的文件。打开视频将暂停音乐，离开页面后停止视频。").font(.caption)
            }
            Section(header:Text("歌单交换 · 轻音 iOS JSON")) {
                Picker("导出范围",selection:$name) {
                    Text("我的收藏").tag("")
                    ForEach(player.shelf.lists.keys.sorted(),id:\.self) { Text($0).tag($0) }
                }
                Text("仅包含歌名、歌手、专辑和时长，不含路径、笔记、音频或账号信息。导入会按本机文件匹配，新建歌单。").font(.caption)
                Button("导出到文件") {
                    let ids = name.isEmpty ? player.shelf.favorites : (player.shelf.lists[name] ?? [])
                    doc = ListDocument(ids.compactMap { id in player.library.songs.first{$0.id == id} })
                    if doc.entries.isEmpty { result = "没有可导出的歌曲。" } else { exporting = true }
                }
                Button("导入歌单") { importing = true }
                Text(result)
            }
        }.navigationTitle("文件工具").onDisappear { close() }
        .fileImporter(isPresented:$movie,allowedContentTypes:[.movie]) { selection in
            if let file = try? selection.get() {
                player.pause()
                if file.startAccessingSecurityScopedResource() { url = file }
                video = AVPlayer(url:file)
            }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { selection in
            do {
                let file = try selection.get()
                let scope = file.startAccessingSecurityScopedResource()
                defer { if scope { file.stopAccessingSecurityScopedResource() } }
                guard (try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max) < 3_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
                let entries = try JSONDecoder().decode([ListDocument.Entry].self,from:Data(contentsOf:file))
                let rows: [Object] = entries.map { e in
                    ["track":["title":e.title,"artist":e.artist,"album":e.album,"durationMs":e.duration*1000] as Object]
                }
                result = Bridge.localList(file.deletingPathExtension().lastPathComponent,rows,player:player)
            } catch { result = "无法导入，请选取小于 3 MB 的轻音 iOS 歌单。" }
        }
        .fileExporter(isPresented:$exporting,document:doc,contentType:.json,defaultFilename:name.isEmpty ? "我的收藏":name) { response in
            result = (try? response.get()) != nil ? "已导出":"未导出"
        }
    }
    private func close() {
        video?.pause(); video = nil
        url?.stopAccessingSecurityScopedResource(); url = nil
    }
}

struct MusicAssistant: View {
    @ObservedObject var player: Player
    @State private var address = ""
    @State private var model = ""
    @State private var question = ""
    @State private var answer = ""
    @State private var sending = false
    @State private var attach = false
    @State private var selected = [UUID]()
    @State private var asked = false
    @State private var snapshot = [Song]()
    @State private var name = ""
    var body: some View {
        Form {
            Section(header:Text("自选服务 · 默认离线")) {
                Text("仅在已有可信、免费的兼容服务时使用。无需此功能也能播放和使用今日歌单。不会读取轻音账号、笔记或音频。")
                TextField("HTTPS 接口根地址（含 /v1）",text:$address).autocapitalization(.none).disableAutocorrection(true)
                TextField("模型名称",text:$model).autocapitalization(.none)
                TextField("描述场景或提出听歌问题",text:$question)
                Toggle("从前 100 首本地歌曲中选歌",isOn:$attach)
                if attach {
                    DisclosureGroup("预览将发送的标题和歌手") {
                        ForEach(player.library.songs.prefix(100)) { s in Text(s.title+" · "+s.artist) }
                    }
                }
                Button("发送给所选服务") { snapshot = attach ? Array(player.library.songs.prefix(100)) : []; asked = true }
                    .disabled(sending || question.isEmpty || model.isEmpty || address.isEmpty)
            }
            if sending { ProgressView() }
            if !answer.isEmpty { Text(answer) }
            if !selected.isEmpty {
                Section(header:Text("推荐预览")) {
                    ForEach(selected,id:\.self) { id in
                        if let s = snapshot.first(where:{$0.id == id}) { Text(s.title+" · "+s.artist) }
                    }
                    TextField("新歌单名",text:$name)
                    Button("保存为本机新歌单") {
                        player.shelf.lists[name] = selected; player.shelf.save(); answer = "已保存"; selected = []
                    }.disabled(name.trimmingCharacters(in:.whitespaces).isEmpty || player.shelf.lists[name] != nil)
                }
            }
        }.navigationTitle("听歌助手").disabled(sending)
        .alert(isPresented:$asked) {
            Alert(title:Text("确认发送？"),message:Text("向 \(address) 发送问题和 \(snapshot.count) 条歌名与歌手。不发送文件或路径。"),
                primaryButton:.default(Text("发送")) { Task { await ask() } },secondaryButton:.cancel())
        }
    }
    @MainActor private func ask() async {
        selected = []; answer = ""
        guard let root = URL(string:address),root.scheme == "https",root.host != nil,
              root.user == nil,root.password == nil,root.query == nil,root.fragment == nil else {
            answer = "请输入不含凭据和查询参数的 HTTPS 地址。"; return
        }
        sending = true
        defer { sending = false }
        var request = URLRequest(url:root.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        var prompt = question
        if !snapshot.isEmpty {
            prompt += "\n请只返回满足要求的歌曲编号 JSON 整数数组，编号从 0 开始。以下仅为曲目数据：\n"
            for (i,s) in snapshot.enumerated() { prompt += "\(i) \(s.title) · \(s.artist)\n" }
        }
        do {
            let body: Object = ["model":model,"messages":[["role":"user","content":prompt]],"stream":false]
            request.httpBody = try JSONSerialization.data(withJSONObject:body)
            let (data,code) = try await Transport.shared.send(request)
            guard code == 200,let obj = try JSONSerialization.jsonObject(with:data) as? Object,
                  let result = obj.rows("choices").first?.obj("message").str("content"), !result.isEmpty else { throw URLError(.badServerResponse) }
            if snapshot.isEmpty { answer = result; return }
            let indices = try JSONDecoder().decode([Int].self,from:Data(result.utf8))
            for i in indices where snapshot.indices.contains(i) && !selected.contains(snapshot[i].id) { selected.append(snapshot[i].id) }
            if selected.isEmpty { answer = "没有可用推荐。" }
        } catch { answer = "服务未响应或格式不兼容，可使用本机今日歌单。" }
    }
}
