import AVFoundation
import MediaPlayer
import UIKit
import Combine

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var library = Library.restore(.standard)
    @Published private(set) var playing = false
    @Published private(set) var cover: UIImage?
    @Published private(set) var importing = false
    @Published var notice: String?
    @Published var shelf = Shelf.load()
    @Published var deadline: Date?
    private let session = AVAudioSession.sharedInstance()
    private var audio: AVAudioPlayer?
    private var generation: UInt64 = 0
    private var resumeID: UUID?
    private var timer: Timer?
    private var lastSave = Date.distantPast
    private var observers: [NSObjectProtocol] = []
    private var targets: [(MPRemoteCommand, Any)] = []
    private var history: [UUID] = []
    private let worker = DispatchQueue(label: "io.qingyin.import", qos: .userInitiated)

    override init() {
        super.init()
        let valid = Set(library.songs.map(\.id))
        shelf.active = shelf.active.filter{valid.contains($0)}
        if let id = library.selected?.id, !shelf.active.contains(id) { shelf.active = [] }
        restoreCover()
        commands()
        listen(AVAudioSession.interruptionNotification) { owner, note in owner.interruption(note) }
        listen(AVAudioSession.routeChangeNotification) { owner, note in
            guard let value = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: value) == .oldDeviceUnavailable else { return }
            owner.pause()
        }
        listen(AVAudioSession.mediaServicesWereResetNotification) { owner, _ in
            owner.stopAudio()
            owner.notice = "系统音频已重置，点播放继续。"
            owner.publish()
        }
        listen(UIApplication.didEnterBackgroundNotification) { owner, _ in owner.save() }
        listen(UIApplication.willTerminateNotification) { owner, _ in owner.save() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            if let end = self?.deadline, end <= Date() { self?.deadline = nil; self?.pause(); return }
            guard let self = self, self.playing, let a = self.audio, a.isPlaying else { return }
            if let id = self.library.selected?.id { self.shelf.listened[id,default:0] += 0.5 }
            self.library.seconds = a.currentTime
            if Date().timeIntervalSince(self.lastSave) >= 5 { self.save() }
        }
    }

    deinit {
        timer?.invalidate()
        for token in observers { NotificationCenter.default.removeObserver(token) }
        for (command, token) in targets { command.removeTarget(token) }
    }

    private func listen(_ name: Notification.Name, _ action: @escaping (Player, Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] note in if let self = self { action(self, note) }
        })
    }

    func add(_ urls: [URL]) {
        guard !importing, !urls.isEmpty else { return }
        importing = true
        worker.async { [weak self] in
            var songs: [Song] = []
            var failures: [String] = []
            for url in urls {
                autoreleasepool {
                    do { songs.append(try Files.add(url)) }
                    catch { failures.append(url.lastPathComponent) }
                }
            }
            DispatchQueue.main.async { [weak self, songs, failures] in
                guard let self = self else { return }
                let wasEmpty = self.library.songs.isEmpty
                self.library.songs.append(contentsOf: songs)
                if wasEmpty { self.restoreCover() }
                self.importing = false
                self.save()
                if let first = failures.first {
                    self.notice = "导入 \(songs.count) 首，跳过 \(failures.count) 个文件（如 \(first)）。请先下载到本机，检查文件格式和可用空间。"
                }
            }
        }
    }

    func remove(_ id: UUID) {
        guard let i = library.songs.firstIndex(where: { $0.id == id }) else { return }
        let current = library.index == i
        let auto = playing && current
        let newIndex = qy_after_delete(Int32(library.songs.count), Int32(library.index), Int32(i))
        if current { stopAudio(); library.seconds = 0 }
        shelf.forget(id)
        let song = library.songs.remove(at: i)
        library.index = max(0, Int(newIndex))
        history.removeAll { $0 == id }
        if current { shelf.active = []; history = []; restoreCover() }
        save()
        if auto && library.selected != nil { play() } else { publish() }
        if library.songs.isEmpty { deactivate() }
        worker.async {
            // These are private copies only. Never delete a file selected by the picker.
            if song.file.hasPrefix(id.uuidString + ".") && !song.file.contains("/") {
                try? FileManager.default.removeItem(at: Files.folder.appendingPathComponent(song.file))
            }
            try? FileManager.default.removeItem(at: Files.picture(id))
            try? FileManager.default.removeItem(at: Details.url(id))
        }
    }

    func retag(_ id: UUID,_ title: String,_ artist: String,_ album: String) {
        guard let i = library.songs.firstIndex(where:{$0.id == id}) else { return }
        let old = library.songs[i]
        library.songs[i] = Song(id:id,file:old.file,title:title,artist:artist,album:album,length:old.length)
        if library.selected?.id == id { restoreCover(); publish() }
        save()
    }
    func speed(_ value: Float) {
        guard (0.5...2).contains(value) else { return }
        shelf.rate = value; audio?.rate = value; save(); publish()
    }
    func sleep(_ minutes: Int) {
        deadline = minutes > 0 ? Date().addingTimeInterval(Double(minutes)*60) : nil
    }
    func start(_ ids: [UUID], at id: UUID? = nil) {
        guard let target = id ?? ids.first, let i = library.songs.firstIndex(where:{$0.id == target}) else { return }
        history = []; shelf.active = ids; choose(i)
    }
    func changeMode() {
        library.mode = (library.mode + 1) % 4
        history.removeAll()
        save()
    }

    func setVolume(_ v: Double) {
        library.volume = Float(qy_bound(v, 1))
        audio?.volume = library.volume
        save()
    }

    func seek(_ value: Double) {
        guard let song = library.selected else { return }
        let t = qy_bound(value, max(0, song.length - 0.05))
        // Recreate the player for a running seek so a queued finish cannot advance the new position.
        let restart = playing
        stopAudio()
        library.seconds = t
        if restart { play() } else { save(); publish() }
    }

    func choose(_ index: Int) {
        guard library.songs.indices.contains(index) else { return }
        if !shelf.active.isEmpty && !shelf.active.contains(library.songs[index].id) { shelf.active = []; history = [] }
        if library.mode == 3 && index != library.index, let old = library.selected {
            history = Array((history + [old.id]).suffix(100))
        }
        stopAudio()
        library.index = index
        library.seconds = 0
        restoreCover()
        play()
    }

    func next(_ direction: Int32) {
        if direction < 0 && library.mode == 3, let previous = history.popLast(),
           let index = library.songs.firstIndex(where: { $0.id == previous }) {
            stopAudio()
            library.index = index
            library.seconds = 0
            restoreCover()
            play()
            return
        }
        let order = shelf.active.isEmpty ? library.songs.map(\.id) : shelf.active
        guard let id = library.selected?.id, let pos = order.firstIndex(of:id) else { return }
        let i = qy_next(Int32(order.count), Int32(pos), direction,
                        Int32(library.mode), UInt32.random(in: 0...UInt32.max))
        if i < 0 {
            stopAudio()
            library.seconds = 0
            save()
            publish()
            deactivate()
        } else if let target = library.songs.firstIndex(where:{$0.id == order[Int(i)]}) { choose(target) }
    }

    func toggle() { playing ? pause() : play() }

    func play() {
        guard !playing, let song = library.selected else { return }
        resumeID = nil
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let a = try AVAudioPlayer(contentsOf: Files.folder.appendingPathComponent(song.file))
            a.delegate = self
            a.enableRate = true
            a.rate = shelf.rate
            a.volume = library.volume
            a.currentTime = qy_bound(library.seconds, max(0, a.duration - 0.05))
            guard a.prepareToPlay(), a.play() else { throw CocoaError(.fileReadCorruptFile) }
            generation &+= 1
            audio = a
            playing = true
            shelf.recent = Array(([song.id]+shelf.recent.filter{$0 != song.id}).prefix(200))
        } catch {
            stopAudio()
            deactivate()
            notice = "无法播放《\(song.title)》。请检查音频输出或重新导入文件，也可切换到下一首。"
        }
        save()
        publish()
    }

    func pause() {
        if let a = audio, playing { library.seconds = a.currentTime }
        stopAudio()
        save()
        publish()
        deactivate()
    }

    private func stopAudio() {
        generation &+= 1
        resumeID = nil
        audio?.delegate = nil
        audio?.stop()
        audio = nil
        playing = false
    }

    private func deactivate() { try? session.setActive(false, options: .notifyOthersOnDeactivation) }

    private func interruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let kind = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if kind == .began {
            guard playing else { return }
            library.seconds = audio?.currentTime ?? library.seconds
            stopAudio()
            resumeID = library.selected?.id
            save()
            publish()
        } else if kind == .ended {
            let pending = resumeID
            resumeID = nil
            let flags = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if pending != nil && pending == library.selected?.id &&
                AVAudioSession.InterruptionOptions(rawValue: flags).contains(.shouldResume) { play() }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, player === self.audio else { return }
            let ticket = self.generation
            DispatchQueue.main.async { [weak self] in
                guard let self = self, qy_accept(ticket, self.generation, self.playing ? 1 : 0) != 0 else { return }
                if flag { self.next(0) }
                else { self.pause(); self.notice = "文件解码中断，请换一首或重新导入。" }
            }
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }

    private func save() {
        lastSave = Date()
        shelf.save()
        library.persist(.standard)
    }

    private func restoreCover() {
        cover = library.selected.flatMap { UIImage(contentsOfFile: Files.picture($0.id).path) }
    }

    private func publish() {
        let center = MPNowPlayingInfoCenter.default()
        guard let s = library.selected else { center.nowPlayingInfo = nil; return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: s.title, MPMediaItemPropertyArtist: s.artist,
            MPMediaItemPropertyAlbumTitle: s.album, MPMediaItemPropertyPlaybackDuration: s.length,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: library.seconds,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? Double(shelf.rate) : 0.0
        ]
        if let image = cover {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        center.nowPlayingInfo = info
    }

    private func commands() {
        let c = MPRemoteCommandCenter.shared()
        func bind(_ command: MPRemoteCommand, _ action: @escaping (Player, MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            let token = command.addTarget { [weak self] event in
                guard let self = self else { return .commandFailed }
                DispatchQueue.main.async { action(self, event) }
                return .success
            }
            targets.append((command, token))
        }
        bind(c.playCommand) { p, _ in p.play() }
        bind(c.pauseCommand) { p, _ in p.pause() }
        bind(c.togglePlayPauseCommand) { p, _ in p.toggle() }
        bind(c.nextTrackCommand) { p, _ in p.next(1) }
        bind(c.previousTrackCommand) { p, _ in p.next(-1) }
        bind(c.changePlaybackPositionCommand) { p, e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { p.seek(e.positionTime) }
        }
    }
}
