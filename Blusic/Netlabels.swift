import AVFoundation
import CryptoKit
import Foundation
import UIKit

/// This catalogue is independent of YouTube. No matching by song title, no
/// replacement of an existing source, and no audio requests while browsing.
struct NetlabelRelease: Identifiable, Sendable {
    let id: String
    let title: String
    let artist: String
    let license: URL
    var page: URL { Netlabels.base.appendingPathComponent("details/\(id)") }
    var cover: URL { Netlabels.base.appendingPathComponent("services/img/\(id)") }
    var licenseName: String {
        let parts = license.pathComponents
        return "CC " + (parts[2] == "zero" ? "0" : parts[2].uppercased()) + " " + parts[3]
    }
}

struct NetlabelTrack: Identifiable, Sendable {
    let release: NetlabelRelease
    let name: String
    let title: String
    let artist: String
    let bytes: Int64
    let duration: Double
    let checksum: String
    var id: String { release.id + "/" + name }
    var url: URL { Netlabels.base.appendingPathComponent("download/\(release.id)").appendingPathComponent(name) }
}

enum Netlabels {
    static let base = URL(string: "https://archive.org")!
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 300
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()
    static func searchURL(_ query: String) throws -> URL {
        var terms = "collection:netlabels AND mediatype:audio AND format:Flac AND licenseurl:(*creativecommons.org*) AND NOT access-restricted-item:true"
        let words = SearchTerms.clean(query).split { !$0.isLetter && !$0.isNumber }
        for word in words.prefix(8) { terms += " AND (title:\"\(word)\" OR creator:\"\(word)\" OR subject:\"\(word)\")" }
        var url = URLComponents(string: "https://archive.org/advancedsearch.php")!
        url.queryItems = [URLQueryItem(name: "q", value: terms),
                          URLQueryItem(name: "fl[]", value: "identifier,title,creator,licenseurl"),
                          URLQueryItem(name: "rows", value: "36"), URLQueryItem(name: "sort[]", value: "downloads desc"),
                          URLQueryItem(name: "output", value: "json")]
        guard let result = url.url else { throw URLError(.badURL) }
        return result
    }
    static func license(_ value: String) -> URL? {
        guard value.range(of: #"^https?://creativecommons\.org/(licenses/by(-nc)?(-sa|-nd)?/([1234]\.0|2\.5)|publicdomain/zero/1\.0)/?$"#,
                          options: .regularExpression) != nil else { return nil }
        return URL(string: value.replacingOccurrences(of: "http://", with: "https://"))
    }
    private static func text(_ value: Any?) -> String {
        let raw = value as? String ?? (value as? [String])?.first ?? ""
        return String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
    }
    private static func release(_ record: [String: Any]) -> NetlabelRelease? {
        guard let id = record["identifier"] as? String,
              id.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,99}$"#, options: .regularExpression) != nil,
              let license = license(text(record["licenseurl"])) else { return nil }
        let title = text(record["title"]), artist = text(record["creator"])
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        return NetlabelRelease(id: id, title: title, artist: artist, license: license)
    }
    static func releases(_ data: Data) throws -> [NetlabelRelease] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let response = root["response"] as? [String: Any],
              let records = response["docs"] as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
        var seen = Set<String>()
        return records.compactMap(release).filter { seen.insert($0.id).inserted }
    }
    static func tracks(_ data: Data, for item: NetlabelRelease) throws -> [NetlabelTrack] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let metadata = root["metadata"] as? [String: Any],
              let current = release(metadata), current.id == item.id, current.license == item.license,
              metadata["access-restricted-item"] == nil, root["is_dark"] == nil,
              metadata["noindex"] == nil, metadata["mediatype"] as? String == "audio",
              (metadata["collection"] as? [String] ?? [text(metadata["collection"])]).contains("netlabels"),
              let files = root["files"] as? [[String: Any]] else {
            throw BlusicError.message("Publication retirée, restreinte ou licence modifiée.")
        }
        var originals: [String: [String: Any]] = [:]
        for file in files where text(file["source"]) == "original" && file["private"] == nil {
            if let name = file["name"] as? String { originals[name] = file }
        }
        var seen = Set<String>()
        return files.compactMap { file -> NetlabelTrack? in
            guard let name = file["name"] as? String, name.lowercased().hasSuffix(".flac"),
                  !name.contains("/"), !name.contains("\\"), !name.contains("%"), !name.hasPrefix("."),
                  name.rangeOfCharacter(from: .controlCharacters) == nil,
                  file["private"] == nil, text(file["format"]).lowercased() == "flac",
                  let bytes = Int64(text(file["size"])), (1...300_000_000).contains(bytes),
                  let seconds = Double(text(file["length"])), (0.1...7200).contains(seconds),
                  let checksum = file["sha1"] as? String,
                  checksum.range(of: "^[0-9a-f]{40}$", options: .regularExpression) != nil else { return nil }
            let parent: [String: Any]
            if text(file["source"]) == "original" { parent = file }
            else {
                guard text(file["source"]) == "derivative", let original = originals[text(file["original"])],
                      ["WAVE", "AIFF", "FLAC"].contains(text(original["format"]).uppercased()) else { return nil }
                parent = original
            }
            guard seen.insert(name).inserted else { return nil }
            let title = text(parent["title"]), artist = text(parent["creator"])
            return NetlabelTrack(release: current, name: name,
                title: title.isEmpty ? String(name.dropLast(5)).replacingOccurrences(of: "_", with: " ") : title,
                artist: artist.isEmpty ? current.artist : artist, bytes: bytes, duration: seconds, checksum: checksum)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private static func metadata(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 8_000_000 else { throw URLError(.badServerResponse) }
        return data
    }
    static func search(_ query: String) async throws -> [NetlabelRelease] {
        try await releases(metadata(searchURL(query)))
    }
    static func list(_ release: NetlabelRelease) async throws -> [NetlabelTrack] {
        try await tracks(metadata(base.appendingPathComponent("metadata/\(release.id)")), for: release)
    }
    static func validate(_ url: URL, track: NetlabelTrack) throws -> Double {
        guard try url.resourceValues(forKeys: [.fileSizeKey]).fileSize == Int(track.bytes) else {
            throw BlusicError.message("Fichier incomplet. Réessaie le téléchargement.")
        }
        // Compare with the Archive's published file checksum, then inspect the
        // actual codec and duration. A matching filename alone proves nothing.
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var digest = Insecure.SHA1()
        while let block = try file.read(upToCount: 256 * 1024), !block.isEmpty {
            try Task.checkCancellation()
            digest.update(data: block)
        }
        guard digest.finalize().map({ String(format: "%02x", $0) }).joined() == track.checksum else {
            throw BlusicError.message("Le fichier diffère de la version publiée.")
        }
        let inspection = try NativeAudioInspection.inspect(url, expectedDuration: track.duration)
        guard inspection.formatID == kAudioFormatFLAC, abs(inspection.duration - track.duration) < 1 else {
            throw BlusicError.message("Le format ou la durée ne correspond pas au FLAC annoncé.")
        }
        let audio = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 8192) else { throw URLError(.cannotDecodeRawData) }
        while audio.framePosition < audio.length {
            try Task.checkCancellation()
            try audio.read(into: buffer)
            guard buffer.frameLength > 0 else { throw URLError(.cannotDecodeRawData) }
        }
        return inspection.duration
    }
    static func download(_ track: NetlabelTrack, directory: URL) async throws -> Track {
        try Task.checkCancellation()
        if let free = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           free < track.bytes + 20_000_000 { throw BlusicError.message("Espace insuffisant sur cet iPhone.") }
        let (temp, response) = try await session.download(from: track.url)
        defer { try? FileManager.default.removeItem(at: temp) }
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              let host = response.url?.host?.lowercased(), host == "archive.org" || host.hasSuffix(".archive.org") else {
            throw BlusicError.message("Le fichier n’est pas accessible sur Internet Archive.")
        }
        let destination = directory.appendingPathComponent(UUID().uuidString + ".flac")
        try FileManager.default.moveItem(at: temp, to: destination)
        do {
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: destination.path)
            let duration = try validate(destination, track: track)
            try Task.checkCancellation()
            // Reuse the album art that the browsing view already requested.
            // A missing cover should never prevent importing a verified FLAC.
            let request = ArtworkRequest(url: track.release.cover, pixels: 512)
            let image = await ArtworkImageCache.shared.image(for: request, allowNetwork: false)
            try Task.checkCancellation()
            var cover = track.release.cover
            if let data = image?.jpegData(compressionQuality: 0.9) {
                let local = destination.appendingPathExtension("jpg")
                do {
                    try data.write(to: local, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    cover = local
                } catch { /* Leave the public cover URL as a fallback. */ }
            }
            return Track(title: track.title, artist: track.artist, album: track.release.title, duration: duration,
                         source: .local, location: destination.lastPathComponent, artworkURL: cover,
                         musicCatalog: "netlabels", archiveFile: track.id, archiveLicense: track.release.license)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
