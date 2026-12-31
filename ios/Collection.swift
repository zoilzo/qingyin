import SwiftUI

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
