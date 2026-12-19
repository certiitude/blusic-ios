import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showAudioImport = false
    @State private var showPlaylistImport = false
    @State private var showCreate = false
    @State private var playlistName = ""
    @State private var section = "Playlists"
    @State private var query = ""
    @State private var sort = LibrarySort.added
    @State private var favoritesOnly = false
    @State private var playlistToDelete: Playlist?
    private let sections = ["Playlists", "Albums", "Titres", "Artistes", "Hors ligne", "Netlabels"]
    @State private var removeLocal: Track?
    private var downloadSummary: String {
        let count = library.downloads.uniqueTrackCount, pending = library.downloads.pendingCount
        let stored = count == 0 ? "Aucun téléchargement" : "\(count) titre\(count == 1 ? "" : "s") · \(ByteCountFormatter.string(fromByteCount: library.downloads.totalBytes, countStyle: .file))"
        return pending > 0 ? (count == 0 ? "" : stored + " · ") + "\(pending) en cours" : stored
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        PageHeading(title: "Bibliothèque", detail: "\(library.tracks.count) titre\(library.tracks.count == 1 ? "" : "s") · \(library.playlists.count) playlist\(library.playlists.count == 1 ? "" : "s")")
                        Spacer()
                        Menu {
                            Button { showAudioImport = true } label: { Label("Importer des fichiers audio", systemImage: "square.and.arrow.down") }
                            Button { showPlaylistImport = true } label: { Label("Importer une playlist", systemImage: "arrow.down.doc") }
                            Button { showCreate = true } label: { Label("Créer une playlist", systemImage: "plus") }
                        } label: { Image(systemName: "plus").font(.title3.weight(.medium)).frame(width: 44, height: 44).blusicGlass(radius: 22) }
                            .accessibilityLabel("Ajouter à la bibliothèque")
                    }
                }.padding(.top, 10)

                if query.isEmpty {
                let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    NavigationLink { TrackCollectionView(title: "Titres favoris", subtitle: "Ta sélection", trackIDs: [], kind: .favorites) } label: {
                        smartCard("Favoris", count: library.likedTracks.count, symbol: "heart.fill", colors: [.pink.opacity(0.8), .purple.opacity(0.6)])
                    }
                    NavigationLink { TrackCollectionView(title: "Récemment ajoutés", subtitle: "Du plus récent au plus ancien", trackIDs: [], kind: .added) } label: {
                        smartCard("Ajouts récents", count: library.tracks.count, symbol: "sparkles", colors: [.blue.opacity(0.8), .cyan.opacity(0.5)])
                    }
                }.buttonStyle(.plain)

                NavigationLink { DownloadsView() } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(library.settings.color)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Téléchargements").font(.headline)
                            Text(downloadSummary)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }.padding(16).surface()
                }.buttonStyle(.plain).accessibilityIdentifier("open-downloads")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sections, id: \.self) { item in
                            FilterPill(title: item, selected: section == item) { section = item; query = "" }
                        }
                    }
                }.scrollClipDisabled()
                LibrarySearchField(text: $query, prompt: section == "Playlists" ? "Une playlist…" : section == "Artistes" ? "Un artiste…" : "Titre, artiste, album…")
                switch section {
                case "Playlists": playlists
                case "Albums": albums
                case "Artistes": artists
                case "Netlabels": netlabels
                default:
                    HStack {
                        FilterPill(title: "Favoris", symbol: "heart.fill", selected: favoritesOnly) { favoritesOnly.toggle() }
                        Spacer()
                        Menu {
                            Picker("Trier les titres", selection: $sort) { ForEach(LibrarySort.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        } label: { Label(sort.rawValue, systemImage: "arrow.up.arrow.down").font(.caption.weight(.semibold)).frame(minHeight: 44) }
                    }
                    let base = favoritesOnly ? library.likedTracks : library.tracks
                    let tracks = LibraryBrowse.filter(section == "Hors ligne" ? base.filter { library.downloads.isAvailable($0) } : base, query: query, sort: sort)
                    if tracks.isEmpty { EmptyState(symbol: "music.note", title: query.isEmpty ? "Un espace à remplir" : "Aucun titre correspondant", message: query.isEmpty ? "Ajoute des fichiers, télécharge tes titres ou retire le filtre Favoris." : "Essaie un autre mot ou un autre filtre.") }
                    ForEach(tracks) { TrackRow(track: $0, context: tracks) }
                }
            }.pagePadding().padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Supprimer cette copie FLAC ?", isPresented: Binding(get: { removeLocal != nil }, set: { if !$0 { removeLocal = nil } }), titleVisibility: .visible, presenting: removeLocal) { track in
            Button("Supprimer de l’iPhone", role: .destructive) { player.forget(track.id); library.remove(track) }
        } message: { track in
            Text("« \(track.title) » sera aussi retiré de tes favoris et de tes playlists.")
        }
        .confirmationDialog("Supprimer « \(playlistToDelete?.name ?? "") » ?", isPresented: Binding(get: { playlistToDelete != nil }, set: { if !$0 { playlistToDelete = nil } }), titleVisibility: .visible) {
            Button("Supprimer la playlist", role: .destructive) {
                if let playlistToDelete { library.playlists.removeAll { $0.id == playlistToDelete.id } }
                playlistToDelete = nil
            }
        } message: { Text("Les titres et les fichiers audio restent dans ta bibliothèque.") }
        .alert("Nouvelle playlist", isPresented: $showCreate) {
            TextField("Le nom de ta playlist", text: $playlistName)
            Button("Créer") {
                let name = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { library.createPlaylist(name); playlistName = "" }
            }
            Button("Annuler", role: .cancel) { playlistName = "" }
        }
        .sheet(isPresented: $showPlaylistImport) { NavigationStack { ImportPlaylistView() } }
        .fileImporter(isPresented: $showAudioImport, allowedContentTypes: [.audio, UTType(filenameExtension: "flac") ?? .audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await library.importAudio(urls) }
            case .failure(let error): library.error = error.localizedDescription
            }
        }
    }
    private var albums: some View {
        let results = LibraryBrowse.albums(library.tracks, query: query)
        return VStack(alignment: .leading, spacing: 16) {
            if results.isEmpty {
                EmptyState(symbol: "opticaldisc", title: "Aucun album", message: "Les titres qui indiquent un album apparaissent ici.")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize >= .xxLarge ? 240 : 138), spacing: 16)], alignment: .leading, spacing: 22) {
                ForEach(results) { album in
                    NavigationLink {
                        TrackCollectionView(title: album.title, subtitle: album.artist, trackIDs: album.tracks.map(\.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ArtworkView(track: album.tracks.first, radius: library.settings.artworkRadius)
                            Text(album.title).font(.headline).lineLimit(2)
                            Text(album.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }.multilineTextAlignment(.leading)
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    private var netlabels: some View {
        let tracks = LibraryBrowse.filter(library.tracks.filter { $0.source == .local && $0.archivePage != nil }, query: query)
        return VStack(alignment: .leading, spacing: 10) {
            if !library.settings.usesOfflinePlaybackOnly { NetlabelsLink() }
            if tracks.isEmpty { Text("Aucun FLAC Netlabels dans cette sélection.").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(tracks) { song in
                HStack(spacing: 0) {
                    TrackRow(track: song, context: tracks)
                    IconButton(symbol: "trash", label: "Supprimer \(song.title)") { removeLocal = song }.foregroundStyle(.secondary)
                }
            }
        }
    }
    private var playlists: some View {
        LazyVStack(spacing: 16) {
            let matches = library.playlists.filter { query.isEmpty || SearchTerms.key($0.name).contains(SearchTerms.key(query)) }
            if matches.isEmpty {
                EmptyState(symbol: "rectangle.stack", title: query.isEmpty ? "Ta prochaine sélection commence ici" : "Aucune playlist trouvée", message: query.isEmpty ? "Crée une playlist avec + ou importe une sélection existante." : "Essaie un autre nom.")
            }
            ForEach(matches) { playlist in
                NavigationLink {
                    TrackCollectionView(title: playlist.name, subtitle: playlist.detail, trackIDs: playlist.trackIDs, kind: .playlist(playlist.id))
                } label: {
                    HStack(spacing: 15) {
                        PlaylistArtwork(tracks: library.tracks(in: playlist, limit: 4)).frame(width: 72, height: 72)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(playlist.name).font(.system(size: 16, weight: .semibold))
                            Text("\(playlist.trackIDs.count) titres · Playlist").font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                    }
                }.buttonStyle(.plain)
                    .contextMenu {
                        Button("Télécharger la playlist", systemImage: "arrow.down.circle") { library.downloads.enqueue(library.tracks(in: playlist)) }
                        Button("Supprimer la playlist", role: .destructive) { playlistToDelete = playlist }
                    }
            }
            Button { showPlaylistImport = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.doc").font(.title2).foregroundStyle(library.settings.color)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Toute ta musique, réunie.").font(.system(size: 14, weight: .semibold))
                        Text("YouTube, CSV, M3U et sauvegardes.").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.padding(18).surface()
            }.buttonStyle(.plain).padding(.top, 8)
        }
    }
    private var artists: some View {
        let followed = library.followedArtists.filter { query.isEmpty || SearchTerms.key($0.name).contains(SearchTerms.key(query)) }
        let followedNames = Set(followed.map { SearchTerms.key($0.name) })
        let names = Array(Set(library.tracks.map(\.subtitle))).filter {
            !followedNames.contains(SearchTerms.key($0)) && (query.isEmpty || SearchTerms.key($0).contains(SearchTerms.key(query)))
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return LazyVStack(spacing: 20) {
            if followed.isEmpty && names.isEmpty { EmptyState(symbol: "person.crop.circle", title: "Aucun artiste ici", message: "Retrouve un artiste dans la recherche ou importe sa musique.") }
            ForEach(followed) { artist in
                NavigationLink { ArtistView(name: artist.name, artistID: artist.id, initialArtworkURL: artist.artworkURL) } label: {
                    HStack(spacing: 14) {
                        ArtworkView(track: nil, size: 64, radius: 32, artworkURL: artist.artworkURL)
                        VStack(alignment: .leading, spacing: 5) { Text(artist.name).font(.headline); Text("Suivi dans Soryn").font(.caption).foregroundStyle(.secondary) }
                        Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
            }
            ForEach(names, id: \.self) { name in
                NavigationLink { ArtistView(name: name) } label: {
                    HStack(spacing: 14) {
                        ArtworkView(track: library.tracks.first { $0.subtitle == name }, size: 64, radius: 32)
                        Text(name).font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
            }
        }
    }
    private func smartCard(_ title: String, count: Int, symbol: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(.title3.weight(.bold)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                Text("\(count) titre\(count == 1 ? "" : "s")").font(.caption).foregroundStyle(.white.opacity(0.9))
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .background(.black).clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct PlaylistArtwork: View {
    var tracks: [Track]
    var body: some View {
        GeometryReader { geometry in
            if tracks.isEmpty {
                ZStack {
                    LinearGradient(colors: [.indigo.opacity(0.6), .blue.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note.list").font(.system(size: geometry.size.width * 0.32)).foregroundStyle(.white)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 2), GridItem(.flexible(), spacing: 2)], spacing: 2) {
                    ForEach(0..<4) { index in ArtworkView(track: tracks[index % tracks.count], size: (geometry.size.width - 2) / 2, radius: 0) }
                }
            }
        }.clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

enum CollectionKind: Equatable {
    case favorites, recent, added, playlist(UUID), fixed
}

struct TrackCollectionView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dismiss) private var dismiss
    var title: String
    var subtitle: String
    var trackIDs: [UUID]
    var kind: CollectionKind = .fixed
    @State private var sort = "Ordre original"
    @State private var query = ""
    @State private var rename = false
    @State private var name = ""
    @State private var exporting: URL?
    @State private var showShare = false
    @State private var addingTracks = false
    @State private var confirmDeletion = false

    private var playlist: Playlist? {
        if case let .playlist(id) = kind { return library.playlists.first { $0.id == id } }; return nil
    }
    private var resolvedTitle: String { playlist?.name ?? title }
    private var tracks: [Track] {
        var items: [Track]
        switch kind {
        case .favorites: items = library.likedTracks
        case .recent: items = library.recentTracks
        case .added: items = library.tracks.sorted { $0.addedAt > $1.addedAt }
        case .playlist: items = playlist.map { library.tracks(in: $0) } ?? []
        case .fixed: items = trackIDs.compactMap { library.track($0) }
        }
        if !query.isEmpty { items = items.filter { "\($0.title) \($0.subtitle)".localizedStandardContains(query) } }
        switch sort {
        case "Titre": items.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case "Artiste": items.sort { $0.subtitle.localizedStandardCompare($1.subtitle) == .orderedAscending }
        case "Plus récents": items.sort { $0.addedAt > $1.addedAt }
        default: break
        }
        return items
    }
    var body: some View {
        let items = tracks
        List {
            Section {
                VStack(spacing: 18) {
                    Group {
                        if kind == .fixed { ArtworkView(track: items.first, radius: 18) }
                        else { PlaylistArtwork(tracks: Array(items.prefix(4))) }
                    }.frame(width: 180, height: 180).shadow(color: .black.opacity(0.2), radius: 20, y: 12)
                    VStack(spacing: 7) {
                        Text(resolvedTitle).font(.system(size: 29, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Text("\(items.count) titres · \(Int(items.reduce(0) { $0 + $1.duration } / 60)) min").font(.caption).foregroundStyle(.tertiary)
                    }
                    HStack(spacing: 12) {
                        Button { if let first = items.first { player.shuffle = false; player.play(first, in: items) } } label: {
                            Label("Écouter", systemImage: "play.fill").frame(maxWidth: .infinity).padding(.vertical, 13)
                        }.buttonStyle(.plain).foregroundStyle(Palette.background).background(.primary, in: RoundedRectangle(cornerRadius: 14))
                        Button { if let first = items.randomElement() { player.shuffle = true; player.play(first, in: items) } } label: {
                            Label("Aléatoire", systemImage: "shuffle").frame(maxWidth: .infinity).padding(.vertical, 13)
                        }.buttonStyle(.plain).foregroundStyle(library.settings.color).surface(radius: 14)
                    }.font(.system(size: 14, weight: .semibold)).disabled(items.isEmpty)
                    if items.contains(where: { !$0.isOffline }) {
                    Button { library.downloads.enqueue(items) } label: {
                        Label("Télécharger cette sélection", systemImage: "arrow.down.circle").font(.subheadline.weight(.semibold))
                    }.disabled(items.isEmpty).accessibilityIdentifier("download-collection")
                    }
                    let available = items.filter { library.downloads.isAvailable($0) }.count
                    if available > 0 { Text("\(available)/\(items.count) disponibles hors ligne").font(.caption).foregroundStyle(.secondary) }
                }.padding(.vertical, 20)
            }.listRowBackground(Color.clear).listRowSeparator(.hidden)
            Section {
                if items.isEmpty { EmptyState(symbol: "music.note", title: "Un espace à remplir", message: "Ajoute des morceaux depuis le menu d’un titre ou le bouton +.") }
                ForEach(items) { TrackRow(track: $0, context: items).listRowBackground(Color.clear) }
                    .onDelete(perform: playlist == nil ? nil : delete)
                    .onMove(perform: playlist == nil || sort != "Ordre original" || !query.isEmpty ? nil : move)
            } header: {
                HStack {
                    Text("Titres")
                    Spacer()
                    Menu {
                        Picker("Trier", selection: $sort) { ForEach(["Ordre original", "Titre", "Artiste", "Plus récents"], id: \.self) { Text($0) } }
                    } label: { Image(systemName: "arrow.up.arrow.down") }
                }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $query, prompt: "Dans cette sélection")
        .toolbar {
            if playlist != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { addingTracks = true } label: { Label("Ajouter des titres", systemImage: "plus") }
                        Button { name = resolvedTitle; rename = true } label: { Label("Renommer", systemImage: "pencil") }
                        Button { exportCSV() } label: { Label("Exporter en CSV", systemImage: "square.and.arrow.up") }
                         Button("Supprimer la playlist", role: .destructive) {
                             confirmDeletion = true
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
        .alert("Renommer", isPresented: $rename) {
            TextField("Nom", text: $name)
            Button("Enregistrer") {
                if let playlist, let i = library.playlists.firstIndex(where: { $0.id == playlist.id }), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { library.playlists[i].name = name }
            }
            Button("Annuler", role: .cancel) {}
        }
        .confirmationDialog("Supprimer cette playlist ?", isPresented: $confirmDeletion, titleVisibility: .visible) {
            Button("Supprimer la playlist", role: .destructive) {
                if let playlist { library.playlists.removeAll { $0.id == playlist.id }; dismiss() }
            }
        } message: { Text("Les titres et les fichiers audio sont conservés.") }
        .sheet(isPresented: $showShare) { if let exporting { ShareSheet(items: [exporting]) } }
        .sheet(isPresented: $addingTracks) {
            NavigationStack {
                List(library.tracks) { track in
                    Button { if let playlist { library.add(track, to: playlist) } } label: {
                        HStack { Text(track.title); Spacer(); Image(systemName: playlist?.trackIDs.contains(track.id) == true ? "checkmark.circle.fill" : "plus.circle") }
                    }
                }.navigationTitle("Ajouter des titres").toolbar { Button("Terminé") { addingTracks = false } }
            }
        }
    }
    private func delete(_ offsets: IndexSet) {
        guard let playlist, let index = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        let ids = Set(offsets.map { tracks[$0].id })
        library.playlists[index].trackIDs.removeAll { ids.contains($0) }
    }
    private func move(_ offsets: IndexSet, _ destination: Int) {
        guard let playlist, let index = library.playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        library.playlists[index].trackIDs.move(fromOffsets: offsets, toOffset: destination)
    }
    private func exportCSV() {
        func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let rows = tracks.map { track -> String in
            let link = track.isYouTubeContent ? "https://\(track.musicCatalog == "youtube-music" ? "music.youtube.com" : "www.youtube.com")/watch?v=\(track.location)" : track.source == .remote ? track.location : ""
            return [track.title, track.artist, track.album, link].map(quote).joined(separator: ",")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Blusic-playlist.csv")
        do {
            try ("title,artist,album,url\n" + rows.joined(separator: "\n")).write(to: url, atomically: true, encoding: .utf8)
            exporting = url; showShare = true
        } catch { library.error = error.localizedDescription }
    }
}

struct ArtistView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    var name: String
    var artistID: String? = nil
    var initialArtworkURL: URL? = nil
    @State private var profile: ArtistProfile?
    @State private var loading = false
    @State private var error: String?
    private var tracks: [Track] { profile?.tracks ?? library.tracks.filter { $0.subtitle == name } }
    private var artist: MusicArtist { profile?.artist ?? MusicArtist(id: artistID ?? "", name: name, artworkURL: initialArtworkURL) }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                ZStack(alignment: .bottomLeading) {
                    ArtworkView(track: tracks.first, radius: 0, artworkURL: artist.artworkURL, square: false).frame(height: 300).clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    VStack(alignment: .leading, spacing: 10) {
                        Label(profile == nil ? "TA BIBLIOTHÈQUE" : "YOUTUBE MUSIC", systemImage: "music.note").font(.system(size: 10, weight: .bold)).tracking(1)
                        Text(artist.name).font(.system(size: 36, weight: .bold)).tracking(-1)
                    }.padding(23).foregroundStyle(.white)
                }.frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 24))
                HStack {
                    Button { if let track = tracks.first { player.play(track, in: tracks) } } label: {
                        Label("Écouter", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 9)
                    }.buttonStyle(.borderedProminent).tint(library.settings.color).disabled(tracks.isEmpty)
                    if !artist.id.isEmpty {
                        Button { library.toggleFollow(artist) } label: {
                            Label(library.followedArtists.contains(where: { $0.id == artist.id }) ? "Suivi" : "Suivre", systemImage: "person.badge.plus")
                        }.buttonStyle(.bordered)
                    }
                }
                if loading { ProgressView("Chargement du profil…") }
                if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
                if let bio = profile?.biography, !bio.isEmpty {
                    VStack(alignment: .leading, spacing: 9) { Text("À propos").font(.headline); Text(bio).font(.subheadline).foregroundStyle(.secondary).lineLimit(8) }.padding(16).surface(radius: 12)
                }
                SectionHeading(title: "Titres", subtitle: profile == nil ? "Dans ta collection" : "Chansons du catalogue")
                ForEach(tracks) { TrackRow(track: $0, context: tracks) }
            }.pagePadding().padding(.bottom, 24)
        }.background(Palette.background).navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
        .task(id: artistID ?? name) {
            loading = true; error = nil
            defer { loading = false }
            do {
                let service = MusicCatalogService()
                let target: MusicArtist
                if let artistID { target = MusicArtist(id: artistID, name: name, artworkURL: initialArtworkURL) }
                else {
                    let found = try await service.searchArtists(name)
                    guard let match = found.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) ?? found.first else { return }
                    target = match
                }
                profile = try await service.artist(target)
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
