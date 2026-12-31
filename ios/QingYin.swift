import SwiftUI
import UniformTypeIdentifiers

@main
struct QingYin: App {
    @StateObject private var player = Player()
    @AppStorage("theme") private var theme = 0
    var body: some Scene {
        WindowGroup { Home(player: player).preferredColorScheme(theme == 0 ? nil : (theme == 1 ? .light : .dark)) }
    }
}

struct Home: View {
    @ObservedObject var player: Player
    @State private var studio: Song?
    @State private var collection = false
    @State private var account = false
    @State private var picker = false
    @State private var removal: Song?
    @State private var search = ""
    @State private var draft: Double?
    @State private var dragID: UUID?
    private let ocean = Color(red: 0.09, green: 0.42, blue: 0.84)
    private let modes = ["顺序", "列表循环", "单曲循环", "随机"]
    private let symbols = ["arrow.right", "repeat", "repeat.1", "shuffle"]
    private var state: Library { player.library }
    private var filtered: [Song] {
        state.songs.filter { search.isEmpty || [$0.title, $0.artist, $0.album].joined(separator: " ").localizedCaseInsensitiveContains(search) }
    }
    private func clock(_ value: Double) -> String {
        let total = Int(max(0, min(3599999, value)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("轻音").font(.largeTitle.bold())
                Spacer()
                Button(action:{ collection = true }) { Image(systemName:"music.note.list").frame(width:38,height:44) }.accessibilityLabel("我的音乐")
                Button(action:{ account = true }) { Image(systemName:"person.crop.circle").frame(width:38,height:44) }.accessibilityLabel("账号中心")
                if player.importing { ProgressView() }
                Button(action: { picker = true }) {
                    Label("导入", systemImage: "plus").font(.headline).padding(.horizontal, 14)
                        .padding(.vertical, 10).foregroundColor(.white).background(ocean).clipShape(Capsule())
                }.disabled(player.importing)
            }.padding(.horizontal, 20).padding(.vertical, 10)
            if let song = state.selected {
                ScrollView {
                    VStack(spacing: 18) {
                        deck(song)
                        Button(action:{ studio = song }) {
                            Label("歌词 · 智能匹配 · 编辑",systemImage:"text.alignleft")
                        }
                        HStack {
                            Text("播放队列").font(.headline)
                            Text("\(state.songs.count)").foregroundColor(.secondary)
                            Spacer()
                        }
                        HStack {
                            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                            TextField("搜索本地歌名、歌手或专辑", text: $search)
                            if !search.isEmpty { Button("清除") { search = "" } }
                        }.padding(12).background(Color(.secondarySystemBackground)).cornerRadius(12)
                        LazyVStack(spacing: 0) {
                            ForEach(filtered) { item in row(item) }
                            if filtered.isEmpty { Text("队列里没有匹配的歌曲").foregroundColor(.secondary) }
                        }
                    }.padding(.horizontal, 20).padding(.bottom, 36)
                }
            } else {
                Spacer()
                Image("Mark").resizable().scaledToFit().frame(width: 118, height: 118).cornerRadius(26)
                Text("从你的音乐开始").font(.title2.bold()).padding(.top, 20)
                Text("点右上角「导入」，从「文件」选择音频。\n轻音将保存本地副本，原文件保持不变。")
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                    .padding(.top, 8).padding(.horizontal)
                Spacer()
            }
        }
        .accentColor(ocean)
        .sheet(item:$studio) { song in Studio(player:player,song:song) }
        .sheet(isPresented:$collection) { CollectionPanel(player:player) }
        .sheet(isPresented:$account) { AccountPanel(player:player) }
        .fileImporter(isPresented: $picker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): player.add(urls)
            case .failure(let error): player.notice = error.localizedDescription
            }
        }
        .alert(isPresented: Binding(get: { player.notice != nil }, set: { if !$0 { player.notice = nil } })) {
            Alert(title: Text("轻音"), message: Text(player.notice ?? ""), dismissButton: .default(Text("好")))
        }
        .onChange(of: state.selected?.id) { _ in draft = nil; dragID = nil }
    }

    private func deck(_ item: Song) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                Group {
                    if let image = player.cover { Image(uiImage: image).resizable() }
                    else { Image("Mark").resizable() }
                }.scaledToFill().frame(width: 94, height: 94).clipped().cornerRadius(20)
                VStack(alignment: .leading, spacing: 6) {
                    Text(player.playing ? "正在播放" : "待播放").font(.caption.bold()).foregroundColor(ocean)
                    Text(item.title).font(.title3.bold()).lineLimit(2)
                    Text([item.artist, item.album].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            VStack(spacing: 0) {
                Slider(value: Binding(get: { draft ?? state.seconds }, set: { draft = $0 }),
                       in: 0...max(0.1, item.length), onEditingChanged: { moving in
                    if moving { dragID = item.id }
                    else {
                        if dragID == state.selected?.id, let value = draft { player.seek(value) }
                        draft = nil
                        dragID = nil
                    }
                }).accessibilityLabel(Text("播放进度"))
                HStack {
                    Text(clock(draft ?? state.seconds))
                    Spacer()
                    Text(clock(item.length))
                }.font(.system(.caption, design: .monospaced)).foregroundColor(.secondary)
            }
            HStack(spacing: 40) {
                Button(action: { player.next(-1) }) { Image(systemName: "backward.fill").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text("上一首"))
                Button(action: { player.toggle() }) {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill").frame(width: 64, height: 64)
                        .foregroundColor(.white).background(ocean).clipShape(Circle())
                }.accessibilityLabel(Text(player.playing ? "暂停" : "播放"))
                Button(action: { player.next(1) }) { Image(systemName: "forward.fill").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text("下一首"))
            }.font(.title2)
            HStack(spacing: 12) {
                Button(action: player.changeMode) {
                    Label(modes[state.mode], systemImage: symbols[state.mode]).font(.subheadline)
                }.fixedSize()
                Image(systemName: "speaker.wave.2").foregroundColor(.secondary)
                Slider(value: Binding(get: { Double(state.volume) }, set: player.setVolume))
                    .accessibilityLabel(Text("轻音音量"))
            }
        }.padding(18).background(LinearGradient(gradient: Gradient(colors: [
            ocean.opacity(0.13), Color(.secondarySystemBackground)
        ]), startPoint: .topLeading, endPoint: .bottomTrailing)).cornerRadius(24)
        .alert(item: $removal) { track in
            Alert(title: Text("移除《\(track.title)》？"), message: Text("只删除轻音内的副本，保留原文件。"),
                  primaryButton: .destructive(Text("移除")) { player.remove(track.id) }, secondaryButton: .cancel(Text("取消")))
        }
    }

    private func row(_ track: Song) -> some View {
        HStack {
            Button(action: {
                if let index = state.songs.firstIndex(where: { $0.id == track.id }) { player.choose(index) }
            }) {
                HStack(spacing: 12) {
                    Image(systemName: track.id == state.selected?.id ? "waveform" : "music.note")
                        .frame(width: 26).foregroundColor(ocean)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title).font(.headline).foregroundColor(.primary).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(clock(track.length)).font(.caption).foregroundColor(.secondary)
                }.contentShape(Rectangle())
            }
            Button(action: { player.shelf.toggle(track.id) }) {
                Image(systemName:player.shelf.favorites.contains(track.id) ? "heart.fill":"heart").foregroundColor(.pink).frame(width:38,height:44)
            }.accessibilityLabel(Text("收藏" + track.title))
            Menu {
                Button("移除本地副本") { removal = track }
                ForEach(player.shelf.lists.keys.sorted(),id:\.self) { name in
                    Button((player.shelf.lists[name]?.contains(track.id) == true ? "移出 ":"加入 ") + name) { player.shelf.toggle(track.id,list:name) }
                }
            } label:  {
                Image(systemName: "ellipsis").foregroundColor(.secondary).frame(width: 44, height: 50)
            }.accessibilityLabel(Text("更多" + track.title))
        }.padding(.vertical, 6)
    }
}
