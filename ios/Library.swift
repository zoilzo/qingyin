import Foundation

struct Song: Identifiable, Codable, Equatable {
    let id: UUID
    let file: String
    let title: String
    let artist: String
    let album: String
    let length: Double

    static func names(file: String, title: String?, artist: String?) -> (String, String) {
        func clean(_ value: String?) -> String {
            (value ?? "").replacingOccurrences(
                of: #"(?i)[【\[(（]\s*(QQ音乐|网易云音乐|酷狗音乐|酷我音乐|无损|320kbps|flac|hq|sq)\s*[】\])）]"#,
                with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var name = clean(title)
        var singer = clean(artist)
        if ["<unknown>", "未知艺术家", "unknown"].contains(singer.lowercased()) { singer = "" }
        let base = clean((file as NSString).deletingPathExtension)
        if name.isEmpty { name = base }
        if let range = base.range(of: #"\s+[-—–]\s+|_"#, options: .regularExpression) {
            let a = clean(String(base[..<range.lowerBound]))
            let b = clean(String(base[range.upperBound...]))
            let version = b.range(of: #"(?i)^(live|remix|instrumental|现场版?|伴奏|翻唱|混音)$"#, options: .regularExpression)
            if !a.isEmpty && !b.isEmpty && version == nil &&
                (name == base || name == b) && (singer.isEmpty || singer == a) {
                singer = a
                name = b
            }
        }
        return (name.isEmpty ? file : name, singer.isEmpty ? "未知歌手" : singer)
    }
}

struct Library: Codable {
    var songs: [Song] = []
    var index = 0
    var mode = 1
    var volume: Float = 0.75
    var seconds: Double = 0

    var selected: Song? { songs.indices.contains(index) ? songs[index] : nil }

    mutating func normalize() {
        if !songs.indices.contains(index) { index = 0; seconds = 0 }
        if !(0...3).contains(mode) { mode = 1 }
        volume = volume.isFinite ? min(1, max(0, volume)) : 0.75
        seconds = qy_bound(seconds, selected?.length ?? 0)
        if seconds >= (selected?.length ?? 0) { seconds = 0 }
    }

    static func restore(_ defaults: UserDefaults) -> Library {
        guard let data = defaults.data(forKey: "library.v1"),
              var value = try? JSONDecoder().decode(Library.self, from: data) else { return Library() }
        value.normalize()
        return value
    }

    func persist(_ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: "library.v1") }
    }
}
