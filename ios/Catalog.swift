import Foundation

typealias Object = [String: Any]
extension Dictionary where Key == String, Value == Any {
    func str(_ key: String) -> String { self[key] as? String ?? (self[key] as? NSNumber)?.stringValue ?? "" }
    func obj(_ key: String) -> Object { self[key] as? Object ?? [:] }
    func rows(_ key: String) -> [Object] { self[key] as? [Object] ?? [] }
}

final class Transport: NSObject, URLSessionTaskDelegate {
    static let shared = Transport()
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForResource = 18
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    private let lock = NSLock()
    private func current() -> URLSession {
        lock.lock(); defer { lock.unlock() }
        return session
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func send(_ request: URLRequest, limit: Int = 3_000_000) async throws -> (Data,Int) {
        try await withCheckedThrowingContinuation { continuation in
            current().dataTask(with: request) { data, response, error in
                guard let data = data, data.count <= limit, let http = response as? HTTPURLResponse else {
                    continuation.resume(throwing: error ?? URLError(.badServerResponse)); return
                }
                continuation.resume(returning: (data,http.statusCode))
            }.resume()
        }
    }
}

enum Catalog {
    static func get(_ address: String, _ referer: String) async -> Object {
        guard let url = URL(string: address) else { return [:] }
        var request = URLRequest(url: url)
        request.setValue(referer,forHTTPHeaderField:"Referer")
        guard let (data,status) = try? await Transport.shared.send(request), status == 200,
              let body = String(data:data,encoding:.utf8), let start = body.firstIndex(of:"{"),
              let end = body.lastIndex(of:"}"), start < end else { return [:] }
        return (try? JSONSerialization.jsonObject(with:Data(body[start...end].utf8)) as? Object) ?? [:]
    }

    static func parse(_ input: Object, _ provider: String) -> [Hit] {
        var raw = [Hit]()
        if provider == "netease" {
            for x in input.obj("result").rows("songs").prefix(12) {
                let album = x.obj("album")
                raw.append(Hit(source:provider,key:x.str("id"),title:x.str("name"),
                    artist:x.rows("artists").map{$0.str("name")}.joined(separator:"/"),album:album.str("name"),
                    seconds:(Double(x.str("duration")) ?? 0)/1000,art:album.str("picUrl").replacingOccurrences(of:"http://",with:"https://")))
            }
        } else if provider == "qqmusic" {
            for x in input.obj("data").obj("song").rows("list").prefix(12) {
                let mid = x.str("albummid")
                raw.append(Hit(source:provider,key:x.str("songmid"),title:x.str("songname"),
                    artist:x.rows("singer").map{$0.str("name")}.joined(separator:"/"),album:x.str("albumname"),
                    seconds:Double(x.str("interval")) ?? 0,art:mid.isEmpty ? "" : "https://y.qq.com/music/photo_new/T002R500x500M000\(mid).jpg"))
            }
        } else {
            for x in input.rows("abslist").prefix(12) {
                raw.append(Hit(source:provider,key:x.str("MUSICRID").replacingOccurrences(of:"MUSIC_",with:""),
                    title:x.str("SONGNAME").isEmpty ? x.str("NAME") : x.str("SONGNAME"),
                    artist:x.str("ARTIST").replacingOccurrences(of:"&",with:"/"),album:x.str("ALBUM"),
                    seconds:Double(x.str("DURATION")) ?? 0))
            }
        }
        return raw.filter { !$0.title.isEmpty && $0.seconds.isFinite && (0...86400).contains($0.seconds) &&
            $0.key.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil }
    }

    static func search(_ song: Song) async -> [Hit] {
        let text = song.title + (song.artist == "未知歌手" ? "" : " " + song.artist)
        let q = text.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? ""
        async let qq = get("https://c.y.qq.com/soso/fcgi-bin/client_search_cp?w=\(q)&format=json&n=12&p=1&cr=1&aggr=0&platform=yqq","https://y.qq.com/")
        async let ne = get("https://music.163.com/api/search/get/web?s=\(q)&type=1&offset=0&limit=12&total=true","https://music.163.com/")
        async let kw = get("https://search.kuwo.cn/r.s?client=kt&all=\(q)&pn=0&rn=12&ft=music&encoding=utf8&rformat=json&mobi=1","https://www.kuwo.cn/")
        let all = await (qq,ne,kw)
        return Match.candidates(parse(all.0,"qqmusic")+parse(all.1,"netease")+parse(all.2,"kuwo"),song:song)
    }

    static func lyrics(_ h: Hit) async -> (String,String) {
        if h.source == "netease" {
            let data = await get("https://music.163.com/api/song/lyric?id=\(h.key)&lv=1&kv=1&tv=-1","https://music.163.com/")
            return (data.obj("lrc").str("lyric"),data.obj("tlyric").str("lyric"))
        }
        if h.source == "qqmusic" {
            let data = await get("https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=\(h.key)&format=json&nobase64=1&g_tk=5381","https://y.qq.com/portal/player.html")
            return (data.str("lyric"),data.str("trans"))
        }
        let data = await get("https://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId=\(h.key)&httpsStatus=1","https://m.kuwo.cn/")
        let rows = data.obj("data").rows("lrclist").compactMap { row -> String? in
            guard let t = Double(row.str("time")), (0...59999).contains(t) else { return nil }
            return String(format:"[%02d:%02d.%03d]",Int(t)/60,Int(t)%60,Int(t*1000)%1000)+row.str("lineLyric")
        }
        return (rows.joined(separator:"\n"),"")
    }

    static func bestLyrics(_ hits: [Hit], duration: Double) async -> (Hit,String,String)? {
        var best: (Hit,String,String)?
        var score = Int.min
        for hit in hits.prefix(4) {
            if Task.isCancelled { return nil }
            let (text,translation) = await lyrics(hit)
            let lines = LRC.parse(text)
            guard let last = lines.last, last.time <= duration + 5, lines.count >= 2 else { continue }
            let value = hit.score + LRC.fit(lines,duration)
            if value > score { best = (hit,text,translation); score = value }
            if hit.score >= 90 && value >= 115 { break }
        }
        return best
    }
    static func image(_ hit: Hit) async -> Data? {
        guard let url = URL(string: hit.art), url.scheme == "https", let host = url.host,
              host == "y.qq.com" || host.hasSuffix(".music.126.net"),
              let (data,status) = try? await Transport.shared.send(URLRequest(url:url),limit:8_000_000),
              status == 200 else { return nil }
        return data
    }
}
