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
