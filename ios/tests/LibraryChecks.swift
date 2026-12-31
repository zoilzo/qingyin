import Foundation

@main struct Checks {
    static func main() throws {
        let key = "io.qingyin.test." + UUID().uuidString
        let store = UserDefaults(suiteName: key)!
        defer { store.removePersistentDomain(forName: key) }
        var state = Library.restore(store)
        precondition(state.selected == nil)
        for label in ["Live", "Remix", "翻唱", "伴奏", "混音"] {
            let file = "【QQ音乐】北岸 - 夏末 (\(label)) [无损].flac"
            let value = Song.names(file: file, title: nil, artist: nil)
            precondition(value == ("夏末 (\(label))", "北岸"))
        }
        precondition(Song.names(file: "A - B.mp3", title: "标题", artist: "歌手") == ("标题", "歌手"))
        precondition(Song.names(file: "Dawn - Live.wav", title: nil, artist: nil).0 == "Dawn - Live")
        let song = Song(id: UUID(), file: "test.m4a", title: "测试", artist: "甲", album: "乙", length: 90)
        var h = Hit(source:"qqmusic",key:"a",title:"测试",artist:"甲",album:"乙",seconds:91)
        precondition(Match.rank(h,song)?.score == 105)
        h = Hit(source:"qqmusic",key:"a",title:"测试",artist:"甲",album:"乙",seconds:98)
        precondition(Match.rank(h,song)?.score == 93)
        h = Hit(source:"qqmusic",key:"a",title:"测试",artist:"甲",album:"乙",seconds:101)
        precondition(Match.rank(h,song)?.score == 75)
        h.score = 59
        var d = Details()
        precondition(!d.accept(h,manual:false))
        precondition(d.accept(h,manual:true))
        let encoded = try JSONEncoder().encode(d)
        var recovered = try JSONDecoder().decode(Details.self,from:encoded)
        h.score = 105
        precondition(!recovered.accept(h,manual:false) && recovered == d)
        let timed = LRC.parse("[offset:100]\n[00:03.50][00:08.50]A\n[01:28.000]B")
        precondition(timed.count == 3 && timed[0].time == 3.4)
        precondition(LRC.index(timed,0) == -1 && LRC.index(timed,8.4) == 1)
        precondition(LRC.fit(timed,90) == 45 && LRC.fit(timed,200) == -35)
        print("PASS 2.47.4 rank, manual lock, lyric offset and fit")
        let ne: Object = ["result":["songs":[["name":"测试","id":12,"duration":91000,"artists":[["name":"甲"]],"album":["name":"乙"]]]]]
        let qq: Object = ["data":["song":["list":[["songname":"测试","songmid":"ab","interval":91,"singer":[["name":"甲"]],"albumname":"乙"]]]]]
        let kw: Object = ["abslist":[["MUSICRID":"MUSIC_123","SONGNAME":"测试","ARTIST":"甲","ALBUM":"乙","DURATION":"91"]]]
        let raw = Catalog.parse(ne,"netease")+Catalog.parse(qq,"qqmusic")+Catalog.parse(kw,"kuwo")
        precondition(raw.count == 3 && Set(raw.map(\.id)).count == 3)
        precondition(Match.consensus(Match.candidates(raw,song:song))?.score == 125)
        precondition(Catalog.parse([:],"netease").isEmpty)
        precondition(Match.norm("测试 (Live)") == "测试")
        precondition(Match.norm("测试 (下)") != "测试")
        precondition(LRC.parse("[ar:test]\n[00:90]bad").isEmpty)
        print("PASS three metadata response formats, voting and malformed inputs")
        state.songs = [song]
        state.seconds = 42.5
        state.mode = 3
        state.volume = 0.23
        state.persist(store)
        var loaded = Library.restore(store)
        precondition(loaded.songs == [song] && loaded.seconds == 42.5 && loaded.mode == 3 && loaded.volume == 0.23)
        loaded.index = -2
        loaded.volume = .nan
        loaded.mode = 8
        loaded.normalize()
        precondition(loaded.index == 0 && loaded.volume == 0.75 && loaded.mode == 1 && loaded.seconds == 0)
        print("PASS metadata, persistence and restore checks")
    }
}
