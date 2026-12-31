import SwiftUI

enum Bridge {
    // No local URL, lyrics, edits, notes, or other private fields may leave the device.
    static func export(_ ids: [UUID]) -> [Object] {
        var seen = Set<String>()
        return ids.compactMap { id -> Object? in
            guard let d = try? Details.load(id), d.confirmed, let hit = d.hit,
                  ["netease","kuwo","qqmusic"].contains(hit.source),seen.insert(hit.id).inserted else { return nil }
            let track: Object = ["source":hit.source,"title":hit.title,"artist":hit.artist,"album":hit.album,
                                 "durationMs":Int(hit.seconds*1000)]
            return ["trackKey":hit.id,"track":track]
        }
    }
    static func resolve(_ items: [Object],_ library: [Song]) -> [UUID] {
        var keys = [String:UUID]()
        for s in library {
            if let d = try? Details.load(s.id),d.confirmed,let hit = d.hit { keys[hit.id] = s.id }
        }
        return items.compactMap { row -> UUID? in
            if let key = keys[row.str("trackKey")] { return key }
            let t = row.obj("track")
            guard !t.str("artist").isEmpty, let ms = Double(t.str("durationMs")),ms > 0 else { return nil }
            let found = library.filter { $0.title == t.str("title") && $0.artist == t.str("artist") &&
                $0.album == t.str("album") && abs($0.length-ms/1000) <= 3 }
            return found.count == 1 ? found[0].id : nil
        }
    }
    static func localList(_ name: String,_ rows: [Object],player: Player) -> String {
        let ids = resolve(rows,player.library.songs)
        guard !ids.isEmpty else { return "本机没有对应音频，云端条目仍保留。" }
        var title = name
        var i = 1
        while player.shelf.lists[title] != nil { i += 1; title = "\(name) (\(i))" }
        player.shelf.lists[title] = ids; player.shelf.save()
        return "已新建「\(title)」，匹配 \(ids.count)/\(rows.count) 首。"
    }
}

struct CloudPanel: View {
    @ObservedObject var player: Player
    @ObservedObject var api: Account
    @State private var selected = ""
    @State private var staged = [Object]()
    @State private var confirm = false
    @State private var loaded = false
    private var favorites: [Object] { active("favorites") }
    private func active(_ key:String) -> [Object] { api.snapshot.rows(key).filter{$0["deleted"] as? Bool != true} }
    private func pull() {
        api.run { api.snapshot = try await api.request("sync"); loaded = true }
    }
    private func upload() {
        api.run {
            let now = Int(Date().timeIntervalSince1970*1000)
            var body = Object()
            if selected.isEmpty {
                let known = Set(api.snapshot.rows("favorites").map{$0.str("trackKey")})
                let fresh = staged.filter{!known.contains($0.str("trackKey"))}
                guard !fresh.isEmpty else { api.status = "没有新收藏，已跳过旧记录与云端删除标记。"; return }
                body["favorites"] = fresh.map { $0.merging(["updatedAt":now,"deleted":false]){a,_ in a} }
            } else {
                let tracks = staged.map { $0.merging(["addedAt":now]){a,_ in a} }
                let list: Object = ["id":UUID().uuidString.lowercased(),"name":selected,"tracks":tracks,"updatedAt":now,"deleted":false]
                body["playlists"] = [list]
            }
            api.snapshot = try await api.request("sync","POST",body)
        }
    }
    var body: some View {
        VStack {
            Status(api:api)
            List {
                Section {
                    Button("读取云端快照",action:pull)
                    Text("仅同步你手动选择并确认的平台条目。不会上传本地文件、歌词或笔记。云端无对应音频的歌曲仍可查看。").font(.caption)
                }
                if loaded {
                    Section(header:Text("从本机添加到云端")) {
                        Picker("来源",selection:$selected) {
                            Text("收藏").tag("")
                            ForEach(player.shelf.lists.keys.sorted(),id:\.self) { Text($0).tag($0) }
                        }.onChange(of:selected) { _ in staged = [] }
                        Button("预览可上传内容") {
                            staged = Bridge.export(selected.isEmpty ? player.shelf.favorites : (player.shelf.lists[selected] ?? []))
                            api.status = "共 \(staged.count) 首已确认的平台曲目"
                        }
                        TrackRows(rows:staged)
                        if !staged.isEmpty {
                            Button(selected.isEmpty ? "追加收藏":"另存为新云歌单") { confirm = true }
                        }
                    }
                    Section(header:Text("云收藏 · \(favorites.count)")) {
                        Button("合并到本机收藏") {
                            let ids = Bridge.resolve(favorites,player.library.songs)
                            for id in ids where !player.shelf.favorites.contains(id) { player.shelf.favorites.append(id) }
                            player.shelf.save(); api.status = "匹配 \(ids.count)/\(favorites.count)，保留已有收藏。"
                        }
                        TrackRows(rows:favorites)
                    }
                    Section(header:Text("云歌单")) {
                        ForEach(active("playlists").indices,id:\.self) { i in
                            let p = active("playlists")[i]
                            DisclosureGroup(p.str("name")) {
                                Button("导入为本地新歌单") {
                                    api.status = Bridge.localList(p.str("name"),p.rows("tracks"),player:player)
                                }
                                TrackRows(rows:p.rows("tracks"))
                            }
                        }
                    }
                    Section(header:Text("云端播放历史")) { TrackRows(rows:active("history")) }
                }
            }.disabled(api.busy)
        }.navigationTitle("云同步").onAppear { if !loaded { pull() } }
        .alert(isPresented:$confirm) {
            Alert(title:Text("将预览中的平台信息添加到当前账号？"),primaryButton:.default(Text("添加"),action:upload),secondaryButton:.cancel())
        }
    }
}

struct TrackRows: View {
    let rows: [Object]
    var body: some View {
        ForEach(rows.indices,id:\.self) { i in
            let t = rows[i].obj("track")
            VStack(alignment:.leading) {
                Text(t.str("title").isEmpty ? rows[i].str("trackKey"):t.str("title"))
                Text(t.str("artist")+" · "+t.str("album")).font(.caption).foregroundColor(.secondary)
            }
        }
    }
}

struct Community: View {
    @ObservedObject var player: Player
    @ObservedObject var api: Account
    @State private var query = ""
    @State private var name = ""
    @State private var intro = ""
    @State private var items = [Object]()
    @State private var staged = [Object]()
    @State private var publish = false
    @State private var next = ""
    @State private var path = ""
    private func load(_ base:String,more:Bool = false) {
        api.run {
            let extra = more ? (base.contains("?") ? "&":"?")+"cursor="+(next.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "") : ""
            let data = try await api.request("community/"+base+extra)
            items = (more ? items : []) + data.rows("items")
            path = base; next = data.str("nextCursor")
        }
    }
    var body: some View {
        VStack {
            Status(api:api)
            List {
                Section {
                    TextField("搜索歌单",text:$query)
                    Button("查看社区歌单") { load(query.isEmpty ? "shares" : "shares?q="+(query.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "")) }
                    NavigationLink("我的社区主页",destination:AuthorPanel(player:player,api:api,id:api.user.str("id")))
                    Button("我的发布") { load("me/shares") }
                }
                Section(header:Text("发布已确认的平台曲目")) {
                    Picker("歌单",selection:$name) {
                        Text("请选择").tag("")
                        ForEach(player.shelf.lists.keys.sorted(),id:\.self) { Text($0).tag($0) }
                    }.onChange(of:name) { _ in staged = [] }
                    TextField("公开介绍",text:$intro)
                    Button("预览公开内容") {
                        staged = Bridge.export(player.shelf.lists[name] ?? [])
                        api.status = "可分享 \(staged.count) 首，未确认的平台信息不会发布。"
                    }.disabled(name.isEmpty)
                    TrackRows(rows:staged)
                    if !staged.isEmpty { Button("提交公开分享") { publish = true } }
                }
                Section(header:Text("歌单")) {
                    ForEach(items.indices,id:\.self) { i in
                        let row = items[i]
                        NavigationLink(destination:SharePanel(player:player,api:api,id:row.str("id"))) {
                            VStack(alignment:.leading) {
                                Text(row.str("name"))
                                Text(row.obj("author").str("nickname")+" · "+row.str("trackCount")+" 首").font(.caption)
                            }
                        }
                    }
                    if !next.isEmpty { Button("加载更多") { load(path,more:true) } }
                }
            }.disabled(api.busy)
        }.navigationTitle("分享社区").onAppear { if path.isEmpty { load("shares") } }
        .alert(isPresented:$publish) {
            Alert(title:Text("公开歌单名、简介、昵称和预览曲目？"),primaryButton:.default(Text("提交")) {
                api.run {
                    _ = try await api.request("community/shares","POST",["name":name,"description":intro,"tracks":staged])
                    staged = []; intro = ""; name = ""; api.status = "已提交，请在我的发布中查看状态。"
                }
            },secondaryButton:.cancel())
        }
    }
}

struct SharePanel: View {
    @ObservedObject var player: Player
    @ObservedObject var api: Account
    let id: String
    @State private var share = Object()
    @State private var remove = false
    @State private var reason = "other"
    @State private var detail = ""
    @Environment(\.presentationMode) private var presentation
    private var path: String { "community/shares/"+id }
    private var author: String { share.obj("author").str("id") }
    private func change(_ key:String,_ endpoint:String) {
        api.run {
            let value = share[key] as? Bool != true
            _ = try await api.request(endpoint,"POST",["on":value])
            share[key] = value
        }
    }
    var body: some View {
        VStack {
            Status(api:api)
            List {
                if !share.isEmpty {
                    Section(header:Text(share.obj("author").str("nickname"))) {
                        NavigationLink("查看作者主页",destination:AnyView(AuthorPanel(player:player,api:api,id:author)))
                        Text(share.str("description"))
                        Button(share["liked"] as? Bool == true ? "取消点赞":"点赞") { change("liked",path+"/like") }
                        Button(share["favorited"] as? Bool == true ? "取消收藏":"收藏歌单") { change("favorited",path+"/favorite") }
                        Button("从本机曲库匹配并新建歌单") {
                            api.status = Bridge.localList(share.str("name"),share.rows("tracks"),player:player)
                        }
                        if author == api.user.str("id") {
                            Button("删除我的分享") { remove = true }.foregroundColor(.red)
                        } else {
                            Button(share["isFollowingAuthor"] as? Bool == true ? "取消关注":"关注作者") {
                                change("isFollowingAuthor","community/users/"+author+"/follow")
                            }
                            DisclosureGroup("举报") {
                                Picker("原因",selection:$reason) {
                                    Text("垃圾信息").tag("spam"); Text("侵权").tag("infringement")
                                    Text("辱骂").tag("abuse"); Text("其他").tag("other")
                                }
                                TextField("说明",text:$detail)
                                Button("提交举报") {
                                    api.run { _ = try await api.request(path+"/report","POST",["reason":reason,"detail":detail]) }
                                }
                            }
                        }
                    }
                    TrackRows(rows:share.rows("tracks"))
                }
            }.disabled(api.busy)
        }.navigationTitle(share.str("name")).onAppear { api.run { share = try await api.request(path) } }
        .alert(isPresented:$remove) {
            Alert(title:Text("删除公开分享？"),primaryButton:.destructive(Text("删除")) {
                api.run { _ = try await api.request(path,"DELETE"); presentation.wrappedValue.dismiss() }
            },secondaryButton:.cancel())
        }
    }
}

struct AuthorPanel: View {
    @ObservedObject var player: Player
    @ObservedObject var api: Account
    let id: String
    @State private var profile = Object()
    @State private var rows = [Object]()
    @State private var kind = "shares"
    @State private var cursor = ""
    @State private var selected = ""
    private var path: String { "community/users/" + (selected.isEmpty ? id : selected) }
    private func load(_ more: Bool = false) {
        let base = path
        api.run {
            if !more {
                rows = []; cursor = ""
                let data = try await api.request(base)
                profile = data.obj("user").isEmpty ? data : data.obj("user")
            }
            let suffix = more ? "?cursor="+(cursor.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "") : ""
            let data = try await api.request(base+"/"+kind+suffix)
            rows += data.rows("items")
            cursor = data.str("nextCursor")
        }
    }
    var body: some View {
        VStack {
            Status(api:api)
            List {
                Section(header:Text(profile.str("nickname"))) {
                    Text("歌单 "+profile.str("shareCount")+" · 关注 "+profile.str("followingCount")+" · 粉丝 "+profile.str("followerCount"))
                    if !selected.isEmpty { Button("返回原主页") { selected = ""; kind = "shares"; load() } }
                    Picker("主页内容",selection:$kind) {
                        Text("歌单").tag("shares"); Text("关注").tag("following"); Text("粉丝").tag("followers")
                    }.pickerStyle(SegmentedPickerStyle()).onChange(of:kind) { _ in load() }
                }
                ForEach(rows.indices,id:\.self) { i in
                    let row = rows[i]
                    if kind == "shares" {
                        NavigationLink(row.str("name"),destination:SharePanel(player:player,api:api,id:row.str("id")))
                    } else {
                        Button(row.str("nickname")) { selected = row.str("id"); kind = "shares"; load() }
                    }
                }
                if !cursor.isEmpty { Button("下一页") { load(true) } }
            }.disabled(api.busy)
        }.navigationTitle("社区主页").onAppear { if profile.isEmpty { load() } }
    }
}
