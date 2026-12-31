import SwiftUI
import UniformTypeIdentifiers
import ImageIO

extension Details {
    static func url(_ id: UUID) -> URL { Files.folder.appendingPathComponent(id.uuidString + ".json") }
    static func load(_ id: UUID) throws -> Details {
        guard FileManager.default.fileExists(atPath:url(id).path) else { return Details() }
        return try JSONDecoder().decode(Details.self, from:Data(contentsOf:url(id)))
    }
    func write(_ id: UUID) throws {
        try JSONEncoder().encode(self).write(to:Self.url(id), options:.atomic)
    }
}

struct Studio: View {
    @ObservedObject var player: Player
    let song: Song
    @State private var details = Details()
    @State private var title = ""
    @State private var artist = ""
    @State private var album = ""
    @State private var hits = [Hit]()
    @State private var lines = [Line]()
    @State private var message = ""
    @State private var busy = false
    @State private var readOnly = false
    @State private var picking = false
    @State private var open = true
    @State private var tab = 0
    @State private var pending: Hit?
    @State private var replaceLyrics = false
    @Environment(\.presentationMode) private var presentation

    private var active: Int { LRC.index(lines,player.library.seconds + details.offset) }
    private var current: Bool { song.id == player.library.selected?.id }
    var body: some View {
        NavigationView {
            VStack {
                Picker("工具",selection:$tab) {
                    Text("歌词").tag(0)
                    Text("智能匹配").tag(1)
                    Text("编辑与笔记").tag(2)
                }.pickerStyle(SegmentedPickerStyle()).padding(.horizontal)
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).font(.footnote).foregroundColor(.secondary).padding(.horizontal) }
                if !current { Text("已切歌，请关闭后重新打开").padding() }
                else if !readOnly {
                    if tab == 0 { lyricPanel }
                    else if tab == 1 { matchPanel }
                    else { editPanel }
                }
            }.navigationTitle(song.title).navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("关闭") { presentation.wrappedValue.dismiss() })
        }.navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            open = true
            title = song.title; artist = song.artist; album = song.album
            do { details = try Details.load(song.id); refresh() }
            catch { readOnly = true; message = "无法读取已有记录，已停止写入。" }
        }
        .onDisappear { open = false }
        .fileImporter(isPresented:$picking, allowedContentTypes:[.plainText,UTType(filenameExtension:"lrc") ?? .data]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max) < 1_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
                let text = try String(contentsOf:url,encoding:.utf8)
                guard !text.isEmpty else { throw URLError(.zeroByteResource) }
                details.lyrics = text; details.translation = ""; details.lyricSource = "手动导入"
                details.offset = 0; details.confirmed = true; save()
            } catch { message = "请选择 1 MB 以内的 UTF-8 歌词。" }
        }
    }
    private var lyricPanel: some View {
        VStack {
            HStack {
                Button("在线歌词") {
                    if details.lyrics.isEmpty { fetch() } else { replaceLyrics = true }
                }.alert(isPresented:$replaceLyrics) {
                    Alert(title:Text("找到新歌词后替换现有歌词？"),primaryButton:.default(Text("替换")) { fetch() },secondaryButton:.cancel())
                }
                Spacer()
                Button("导入 LRC") { picking = true }
            }.padding(.horizontal).disabled(busy)
            if lines.isEmpty {
                ScrollView { Text(details.lyrics.isEmpty ? "在线匹配会向 QQ 音乐、网易云、酷我发送歌名和歌手。也可以直接导入自己的歌词。" : details.lyrics).padding() }
            } else {
                Text(details.lyricSource).font(.caption).foregroundColor(.secondary)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing:22) {
                            ForEach(lines.indices,id:\.self) { i in
                                Button(action:{ player.seek(lines[i].time - details.offset) }) {
                                    Text(lines[i].text).font(i == active ? .title3.bold() : .body)
                                        .foregroundColor(i == active ? .blue : .secondary)
                                }.id(i)
                            }
                        }.padding(.vertical,100).padding(.horizontal)
                    }.onChange(of:active) { i in if i >= 0 { withAnimation { proxy.scrollTo(i,anchor:.center) } } }
                    .onAppear { if active >= 0 { proxy.scrollTo(active,anchor:.center) } }
                }
            }
            HStack {
                Button("慢 0.5") { details.offset -= 0.5; save() }
                Spacer()
                Button(String(format:"%+.1f 秒 · 重置",details.offset)) { details.offset = 0; save() }
                Spacer()
                Button("快 0.5") { details.offset += 0.5; save() }
            }.padding().disabled(busy)
            HStack(spacing:40) {
                Button(action:{ player.next(-1) }) { Image(systemName:"backward.fill") }
                Button(action:player.toggle) { Image(systemName:player.playing ? "pause.fill":"play.fill") }
                Button(action:{ player.next(1) }) { Image(systemName:"forward.fill") }
            }.font(.title2).padding(.bottom)
        }
    }
    private var matchPanel: some View {
        Form {
            Section(header:Text("仅发送歌名和歌手到 QQ 音乐、网易云、酷我")) {
                TextField("歌名",text:$title)
                TextField("歌手",text:$artist)
                Button("联网识别") { search(false) }
                Button("自动补全缺失信息") { search(true) }.disabled(details.confirmed)
                if details.confirmed { Label("手动确认已锁定",systemImage:"lock.fill") }
            }
            ForEach(hits) { hit in
                VStack(alignment:.leading,spacing:7) {
                    Text(hit.title).font(.headline)
                    Text(hit.artist + " · " + hit.album)
                    Text("\(hit.label) · \(hit.score) 分 · " + hit.reasons.joined(separator:"、")).font(.caption)
                    Button("选用此结果") { pending = hit }
                }.padding(.vertical,4)
            }
        }.disabled(busy).alert(item:$pending) { h in
            Alert(title:Text("确认采用《\(h.title)》？"),message:Text("更新标题、歌手、专辑及可用封面，保留歌词和原音频。"),
                primaryButton:.default(Text("确认")) { busy = true; Task { await apply(h,true) } },secondaryButton:.cancel())
        }
    }
    private var editPanel: some View {
        Form {
            Section(header:Text("手动修改将锁定自动匹配")) {
                TextField("歌名",text:$title); TextField("歌手",text:$artist); TextField("专辑",text:$album)
                Button("保存并锁定") {
                    if details.hit?.title != title || details.hit?.artist != artist { details.hit = nil }
                    details.confirmed = true; save(true)
                }.disabled(title.trimmingCharacters(in:.whitespaces).isEmpty)
            }
            Section(header:Text("私人笔记 · 只存本机")) {
                TextEditor(text:$details.note).frame(minHeight:110)
                Button("保存笔记") { save() }
            }
            Section(header:Text("歌词文本")) {
                TextEditor(text:$details.lyrics).frame(minHeight:160)
                Button("保存手动歌词") {
                    details.confirmed = true; details.translation = ""; details.lyricSource = "手动编辑"; save()
                }
            }
        }.disabled(busy)
    }
    private func refresh() {
        var parsed = LRC.parse(details.lyrics)
        let tr = LRC.parse(details.translation)
        for i in parsed.indices {
            let t = parsed[i].time
            let j = LRC.index(tr,t + 0.25)
            if j >= 0 && abs(tr[j].time-t) <= 0.25 && tr[j].text != parsed[i].text { parsed[i].text += "\n"+tr[j].text }
        }
        lines = parsed
    }
    private func save(_ tags: Bool = false) {
        guard current, open, !readOnly else { return }
        do {
            try details.write(song.id)
            if tags { player.retag(song.id,title,artist,album) }
            refresh(); message = "已保存"
        } catch { message = "保存失败，请检查存储空间。" }
    }
    private func search(_ auto: Bool) {
        busy = true; message = ""
        let query = Song(id:song.id,file:song.file,title:auto ? song.title:title,artist:auto ? song.artist:artist,album:album,length:song.length)
        Task {
            hits = await Catalog.search(query)
            if auto, let best = Match.consensus(hits), best.score >= 60 { await apply(best,false); return }
            message = hits.isEmpty ? "来源不可用或无结果，可手动编辑。" : (auto ? "分数不足，请手动选择。" : "分数用于排序，点选后确认。")
            busy = false
        }
    }
    @MainActor private func apply(_ h: Hit,_ manual: Bool) async {
        defer { busy = false }
        let data = await Catalog.image(h)
        guard current, open, let stored = try? Details.load(song.id),
              manual || !stored.confirmed, details.accept(h,manual:manual) else { return }
        if manual || song.artist.isEmpty || song.artist == "未知歌手" { artist = h.artist.isEmpty ? song.artist : h.artist }
        else { artist = song.artist }
        title = manual ? h.title:song.title
        album = manual || song.album.isEmpty ? h.album:song.album
        if let data = data, manual || player.cover == nil,
           let source = CGImageSourceCreateWithData(data as CFData,nil),
           let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1000] as CFDictionary) {
            try? UIImage(cgImage:image).jpegData(compressionQuality:0.9)?.write(to:Files.picture(song.id),options:.atomic)
        }
        save(true)
    }
    private func fetch() {
        busy = true
        Task {
            defer { busy = false }
            var choices = [Hit]()
            if let hit = details.hit { choices = [hit] }
            else { choices = await Catalog.search(song).filter { $0.score >= 50 } }
            guard let (hit,text,tr) = await Catalog.bestLyrics(choices,duration:song.length), current, open else {
                message = "未找到合适时间轴，请先匹配版本或导入 LRC。"; return
            }
            details.lyrics = text; details.translation = tr; details.offset = 0
            details.lyricSource = hit.label + " · " + hit.artist
            save()
        }
    }
}

struct DayMix {
    static func title(_ hour: Int) -> String {
        switch hour {
        case 5...8: return "清晨 · 慢慢醒"
        case 9...11: return "上午 · 专注模式"
        case 12...13: return "午后 · 松一口气"
        case 14...17: return "下午 · 提神"
        case 18...20: return "傍晚 · 收工"
        case 21...23: return "夜 · 安静一点"
        default: return "深夜 · 只剩音乐"
        }
    }
    static func make(_ songs: [Song], shelf: Shelf, seed: Int) -> [UUID] {
        let favorites = Set(shelf.favorites)
        let artists = Set(songs.filter{favorites.contains($0.id)}.map(\.artist))
        let played = Set(shelf.recent.prefix(10))
        let hour = Int(Date().timeIntervalSince1970/3600)
        let scored = songs.map { s -> (UUID,Int) in
            let value = s.id.uuidString.utf8.reduce(UInt64(hour+seed)) { ($0 ^ UInt64($1)) &* 1099511628211 }
            var score = Int(value % 100)
            if favorites.contains(s.id) { score += 20 }
            if artists.contains(s.artist) { score += 15 }
            if played.contains(s.id) { score -= 25 }
            return (s.id,score)
        }
        return scored.sorted{$0.1 > $1.1}.prefix(25).map{$0.0}
    }
}

struct BatchMatch: View {
    @ObservedObject var player: Player
    @State private var job: Task<Void,Never>?
    @State private var status = "跳过手动确认的歌曲，只补充缺少的歌手、专辑和封面。"
    @State private var lyrics = false
    @State private var confirmed = false
    var body: some View {
        Form {
            Text("将逐首发送歌名、歌手到 QQ 音乐、网易云和酷我，不发送音频。已有的歌词和手动标签保留。请在前台等待。")
            Toggle("同时填补空白歌词",isOn:$lyrics).disabled(job != nil)
            Text(status)
            if job == nil { Button("批量补全") { confirmed = true } }
            else { Button("停止") { job?.cancel() } }
        }.navigationTitle("曲库整理").onDisappear { job?.cancel() }
        .alert(isPresented:$confirmed) {
            Alert(title:Text("为曲库联网匹配？"),primaryButton:.default(Text("开始")) {
                job = Task { await run() }
            },secondaryButton:.cancel())
        }
    }
    @MainActor private func run() async {
        defer { job = nil }
        let songs = player.library.songs
        var count = 0, missed = 0
        for (i,s) in songs.enumerated() {
            if Task.isCancelled { break }
            status = "\(i+1)/\(songs.count) · " + s.title
            guard var d = try? Details.load(s.id), !d.confirmed else { continue }
            let art = Files.picture(s.id)
            let missing = !FileManager.default.fileExists(atPath:art.path)
            guard missing || s.artist == "未知歌手" || s.album.isEmpty || (lyrics && d.lyrics.isEmpty) else { continue }
            let original = d
            let all = await Catalog.search(s)
            guard let h = Match.consensus(all),d.accept(h,manual:false) else { missed += 1; continue }
            if lyrics && d.lyrics.isEmpty && !Task.isCancelled,
               let (found,lrc,tr) = await Catalog.bestLyrics(all.filter{$0.score >= 50},duration:s.length) {
                d.lyrics = lrc; d.translation = tr; d.lyricSource = found.label
            }
            let data = missing && !Task.isCancelled ? await Catalog.image(h) : nil
            guard !Task.isCancelled, (try? Details.load(s.id)) == original,
                  player.library.songs.contains(s) else { continue }
            do {
                try d.write(s.id)
                if let data = data,let image = thumbnail(data) { try? image.write(to:art,options:.withoutOverwriting) }
                let singer = s.artist == "未知歌手" && !h.artist.isEmpty ? h.artist : s.artist
                player.retag(s.id,s.title,singer,s.album.isEmpty ? h.album:s.album)
                count += 1
            } catch { missed += 1 }
            try? await Task.sleep(nanoseconds:350_000_000)
        }
        status = (Task.isCancelled ? "已停止":"完成") + " · 匹配 \(count) 首，未匹配或写入失败 \(missed) 首"
    }
}

func thumbnail(_ data: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData,nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1000] as CFDictionary) else { return nil }
    return UIImage(cgImage:image).jpegData(compressionQuality:0.9)
}
