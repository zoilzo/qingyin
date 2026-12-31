import AVFoundation
import UIKit
import ImageIO

enum Files {
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Audio", isDirectory: true)
    }

    static func picture(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".jpg") }

    static func add(_ source: URL) throws -> Song {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                               attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let id = UUID()
        let ext = source.pathExtension.lowercased()
        guard !ext.isEmpty, ext.count <= 10, ext.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let dest = folder.appendingPathComponent(id.uuidString).appendingPathExtension(ext)
        var completed = false
        defer { if !completed { try? fm.removeItem(at: dest) } }
        var problem: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &problem) { local in
            do {
                guard try local.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw CocoaError(.fileReadUnknown)
                }
                try fm.copyItem(at: local, to: dest)
            } catch { copyError = error }
        }
        if let error = problem { throw error }
        if let error = copyError { throw error }
        try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                             ofItemAtPath: dest.path)
        let player = try AVAudioPlayer(contentsOf: dest)
        guard player.duration.isFinite, player.duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
        let tags = AVURLAsset(url: dest).commonMetadata
        func tag(_ key: AVMetadataKey) -> AVMetadataItem? { tags.first { $0.commonKey == key } }
        let names = Song.names(file: source.lastPathComponent, title: tag(.commonKeyTitle)?.stringValue,
                               artist: tag(.commonKeyArtist)?.stringValue)
        if let data = tag(.commonKeyArtwork)?.dataValue, data.count < 24_000_000,
           let input = CGImageSourceCreateWithData(data as CFData, nil),
           let thumb = CGImageSourceCreateThumbnailAtIndex(input, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 800
           ] as CFDictionary) {
            try? UIImage(cgImage: thumb).jpegData(compressionQuality: 0.9)?.write(to: picture(id), options: .atomic)
        }
        completed = true
        return Song(id: id, file: dest.lastPathComponent, title: names.0, artist: names.1,
                    album: tag(.commonKeyAlbumName)?.stringValue ?? "", length: player.duration)
    }
}
