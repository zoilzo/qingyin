import Foundation

struct Hit: Identifiable, Codable, Equatable {
    let source, key, title, artist, album: String
    let seconds: Double
    var art = ""
    var score = 0
    var reasons = [String]()
    var id: String { "online:\(source):\(key)" }
    var label: String { ["qqmusic":"QQ 音乐","netease":"网易云","kuwo":"酷我"][source] ?? source }
}

enum Match {
    static func norm(_ value: String) -> String {
        let simple = value.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? value
        return simple.lowercased().replacingOccurrences(of: #"【[^】]*】|\([^)]*\)|（[^）]*）|\[[^\]]*\]|[^\p{L}\p{N}]"#, with: "", options: .regularExpression)
    }

    static func version(_ s: String) -> Bool {
        s.range(of: #"(?i)现场|現場|演唱会|翻唱|伴奏|混音|纯音乐|加速|慢速|\b(live|remix|instrumental|cover|mix|dj|acoustic)\b"#, options: .regularExpression) != nil
    }

    // OnlineMeta.score, Android c61f9fc. Integer points keep ties deterministic.
    static func rank(_ hit: Hit, _ song: Song, hint: String = "") -> Hit? {
        var h = hit
        let a = norm(song.title), b = norm(h.title)
        guard !a.isEmpty, !b.isEmpty, a.contains(b) || b.contains(a) else { return nil }
        let name = a == b ? 55 : (a.hasPrefix(b) || b.hasPrefix(a) ? 40 : 30)
        var points = name
        var why = [name == 55 ? "同名" : "部分同名"]
        let who = song.artist == "未知歌手" ? "" : norm(song.artist)
        let by = h.artist.components(separatedBy: CharacterSet(charactersIn: "/、&")).map(norm).filter { !$0.isEmpty }
        let hinted = by.contains { norm(hint).contains($0) }
        let delta = abs(song.length - h.seconds)
        let timed = song.length > 0 && h.seconds > 0
        if version(h.title) && !version(song.title) && !(hinted && timed && delta <= 3) {
            points -= 55
            why.append("版本有差异")
        }
        if who.isEmpty { points += hinted ? 35 : 10; why.append("歌手待核") }
        else if by.contains(who) { points += 35; why.append("同歌手") }
        else if by.contains(where: { who.contains($0) || $0.contains(who) }) { points += 20; why.append("歌手部分一致") }
        else { points -= 55; why.append("不同歌手") }
        let fragment = "片段|试听|剪辑|铃声|串烧"
        if !version(h.title) && h.title.range(of: fragment, options: .regularExpression) != nil &&
            song.title.range(of: fragment, options: .regularExpression) == nil { points -= 55; why.append("片段") }
        if h.album.range(of: "(?i)演唱会|现场|\\blive\\b", options: .regularExpression) != nil {
            points -= 25; why.append("现场专辑")
        }
        if timed {
            points += delta <= 3 ? 15 : (delta <= 8 ? 3 : (who.isEmpty ? 0 : -15))
            why.append(String(format: "相差 %.1f 秒", delta))
        }
        h.score = points
        h.reasons = why
        return h
    }

    static func candidates(_ raw: [Hit], song: Song) -> [Hit] {
        let hits = raw.compactMap { rank($0, song) }.filter { $0.score >= 0 }
        return hits.map { h -> Hit in
            var result = h
            let votes = Set(hits.filter { $0.score >= 48 && norm($0.title) == norm(h.title) &&
                norm($0.artist) == norm(h.artist) && version($0.title) == version(h.title) }.map(\.source))
            if votes.count > 1 && h.score >= 48 {
                result.score += (votes.count - 1) * 10
                result.reasons.append("\(votes.count) 源一致")
            }
            return result
        }.sorted { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
    }
}

struct Line: Equatable {
    let time: Double
    var text: String
}

enum LRC {
    static func parse(_ raw: String) -> [Line] {
        let stamp = try! NSRegularExpression(pattern: #"\[(\d{1,3}):([0-5]\d(?:[.:]\d{1,3})?)\]"#)
        var lines = [Line]()
        var offset = 0.0
        for row in raw.components(separatedBy: .newlines) {
            if row.lowercased().hasPrefix("[offset:"), let ms = Double(row.dropFirst(8).dropLast()), ms.isFinite {
                offset = ms / 1000
            }
            let ns = row as NSString
            let matches = stamp.matches(in: row, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: NSMaxRange(last.range)).trimmingCharacters(in: .whitespaces)
            if text.isEmpty { continue }
            for m in matches {
                let minutes = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                lines.append(Line(time: minutes * 60 + seconds, text: text))
            }
        }
        return lines.map { Line(time: max(0,$0.time - offset),text:$0.text) }.sorted { $0.time < $1.time }
    }
    static func fit(_ lines: [Line], _ duration: Double) -> Int {
        guard let last = lines.last?.time, last > 0 else { return 0 }
        if duration <= 0 { return 25 }
        let diff = abs(last-duration)
        if diff <= 4 { return 45 }
        if diff <= 12 { return 30 }
        if diff <= 25 { return 15 }
        if last < duration * 0.5 { return -35 }
        return diff <= 60 ? 0 : -20
    }
    static func index(_ lines: [Line], _ at: Double) -> Int {
        var lo = 0, hi = lines.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= at { lo = mid + 1 } else { hi = mid }
        }
        return lo - 1
    }
}

struct Details: Codable, Equatable {
    var hit: Hit?
    var confirmed = false
    var lyrics = ""
    var translation = ""
    var offset = 0.0
    var note = ""
    var lyricSource = ""
    mutating func accept(_ proposal: Hit, manual: Bool) -> Bool {
        guard manual || (!confirmed && proposal.score >= 60) else { return false }
        hit = proposal
        confirmed = manual
        return true
    }
}
