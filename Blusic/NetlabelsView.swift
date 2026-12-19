import SwiftUI

struct NetlabelsLink: View {
    var body: some View {
        NavigationLink { NetlabelsView() } label: {
            HStack(spacing: 14) {
                Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(.mint)
                    .frame(width: 50, height: 50).background(.mint.opacity(0.13), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("Explorer en FLAC").font(.headline)
                    Text("Labels indépendants · Internet Archive").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }.padding(15).surface()
        }.buttonStyle(.plain).accessibilityIdentifier("open-netlabels")
    }
}

struct NetlabelsView: View {
    @Environment(LibraryStore.self) private var library
    @State private var query = ""
    @State private var albums: [NetlabelRelease] = []
    @State private var loading = false
    @State private var message: String?
    @State private var retry = 0
    private var offline: Bool { library.settings.usesOfflinePlaybackOnly }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text("Albums sous licence Creative Commons, proposés par les Netlabels d’Internet Archive. Ce catalogue est indépendant de YouTube Music.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if offline {
                    Label("Mode hors ligne activé", systemImage: "wifi.slash")
                } else {
                    LibrarySearchField(text: $query, prompt: "Album, artiste ou style")
                    if loading { ProgressView().frame(maxWidth: .infinity) }
                    else if let message {
                        Text(message).foregroundStyle(.secondary)
                        Button("Réessayer") { retry += 1 }
                    } else if albums.isEmpty {
                        EmptyState(symbol: "opticaldisc", title: "Aucun album trouvé", message: "Essaie un nom plus court ou un autre style.")
                    } else {
                        SectionHeading(title: query.isEmpty ? "Les plus téléchargés" : "Albums")
                        ForEach(albums) { album in
                            NavigationLink { NetlabelAlbumView(album: album) } label: {
                                HStack(spacing: 14) {
                                    ArtworkView(track: nil, size: 74, radius: 12, artworkURL: album.cover)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(album.title).font(.headline).lineLimit(2)
                                        Text(album.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        Text(album.licenseName).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.pagePadding().padding(.vertical, 16)
        }.background(Palette.background).navigationTitle("Netlabels · FLAC")
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
            .scrollDismissesKeyboard(.interactively)
            .task(id: "\(offline)|\(retry)|\(query)") {
                albums = []; message = nil; loading = !offline
                guard !offline else { return }
                do {
                    if !query.isEmpty { try await Task.sleep(for: .milliseconds(500)) }
                    let results = try await Netlabels.search(query)
                    try Task.checkCancellation()
                    albums = results
                } catch {
                    guard !Task.isCancelled else { return }
                    message = "Internet Archive ne répond pas. \(error.localizedDescription)"
                }
                loading = false
            }
    }
}

private struct NetlabelAlbumView: View {
    @Environment(LibraryStore.self) private var library
    let album: NetlabelRelease
    @State private var tracks: [NetlabelTrack] = []
    @State private var pending: NetlabelTrack?
    @State private var loading = true
    @State private var message: String?
    @State private var retry = 0
    @State private var transfer: Task<Void, Never>?
    private var offline: Bool { library.settings.usesOfflinePlaybackOnly }
    private var saved: [String: Track] {
        var index: [String: Track] = [:]
        for track in library.tracks where track.source == .local && track.musicCatalog == "netlabels" {
            if let key = track.archiveFile { index[key] = track }
        }
        return index
    }
    var body: some View {
        let index = saved
        ScrollView {
            LazyVStack(spacing: 16) {
                ArtworkView(track: nil, size: 178, radius: 20, artworkURL: album.cover, maximumPixels: 512)
                Text(album.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(album.artist).foregroundStyle(.secondary)
                ViewThatFits {
                    HStack(spacing: 20) { links }
                    VStack { links }
                }.font(.subheadline)
                Text("Télécharge un titre pour l’ajouter à ta bibliothèque. Soryn vérifie le fichier complet avant la première écoute. Reste sur cette page pendant le transfert.")
                    .font(.caption).foregroundStyle(.secondary)
                if let message {
                    Text(message).font(.subheadline)
                    if tracks.isEmpty && !offline { Button("Réessayer") { retry += 1 } }
                }
                if loading { ProgressView() }
                ForEach(tracks) { song in
                    if let local = index[song.id] {
                        TrackRow(track: local, context: tracks.compactMap { index[$0.id] })
                    } else {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(song.title).font(.headline).lineLimit(3)
                                Text("\(song.duration.clock) · \(ByteCountFormatter.string(fromByteCount: song.bytes, countStyle: .file))")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            if pending?.id == song.id {
                                ProgressView()
                                IconButton(symbol: "xmark", label: "Annuler le téléchargement") { transfer?.cancel() }
                            } else {
                                IconButton(symbol: "arrow.down.circle", label: "Télécharger \(song.title) en FLAC") { save(song) }
                                    .disabled(pending != nil || offline)
                            }
                        }
                    }
                }
            }.pagePadding().padding(.vertical, 20)
        }.background(Palette.background).navigationTitle("Album FLAC").navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .onDisappear { transfer?.cancel() }
            .task(id: "\(offline)|\(retry)") {
                if offline { transfer?.cancel(); message = "Mode hors ligne activé"; loading = false; return }
                message = nil; loading = true
                do {
                    let songs = try await Netlabels.list(album)
                    try Task.checkCancellation()
                    tracks = songs
                    if songs.isEmpty { message = "Aucun FLAC public compatible pour cet album." }
                } catch {
                    guard !Task.isCancelled else { return }
                    message = error.localizedDescription
                }
                loading = false
            }
    }
    @ViewBuilder private var links: some View {
        Link("Publication", destination: album.page)
        Link(album.licenseName, destination: album.license)
    }
    private func save(_ song: NetlabelTrack) {
        guard !offline, pending == nil, saved[song.id] == nil else { return }
        pending = song; message = nil
        transfer = Task { @MainActor in
            defer { pending = nil; transfer = nil }
            do {
                let result = try await Netlabels.download(song, directory: LibraryStore.audioDirectory)
                guard !Task.isCancelled, !offline, saved[song.id] == nil else {
                    if let url = library.nativeURL(for: result) { try? FileManager.default.removeItem(at: url) }
                    if let cover = result.artworkURL, cover.isFileURL { try? FileManager.default.removeItem(at: cover) }
                    return
                }
                library.add(result)
                library.notice = "FLAC vérifié · ajouté à la bibliothèque"
            } catch {
                if !Task.isCancelled { message = error.localizedDescription }
            }
        }
    }
}
