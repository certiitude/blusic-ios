import SwiftUI

struct HomeView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var discovery = CatalogSearchModel()
    @State private var mood = "Soul"
    @State private var refreshID = 0
    private let moods = ["Soul", "Rap français", "Électronique", "Jazz", "Indie", "Piano"]
    private var offline: Bool { library.settings.usesOfflinePlaybackOnly }
    private var requestKey: String { "\(mood)|\(offline)|\(refreshID)" }

    var body: some View {
        let recents = eligible(library.recentTracks, limit: 12)
        let favorites = eligible(library.likedTracks, limit: 12)
        let mostPlayed = eligible(library.mostPlayedTracks, limit: 12)
        let originals = library.tracks.filter { $0.source == .bundled }
        let current = eligible([player.current].compactMap { $0 }, limit: 1).first
        let selection = !recents.isEmpty ? recents : !favorites.isEmpty ? favorites : originals
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 26) {
                if let track = current ?? selection.first {
                    featured(track, context: selection)
                }
                shortcuts
                if !recents.isEmpty {
                    MusicShelf(title: "Écoutes récentes", subtitle: "", tracks: recents)
                }
                if !favorites.isEmpty {
                    MusicShelf(title: "Tes favoris", subtitle: "", tracks: favorites)
                }
                if !offline { discoverySection }
                if !mostPlayed.isEmpty {
                    MusicShelf(title: "En boucle", subtitle: "Par temps d’écoute", tracks: mostPlayed, ranked: true)
                }
                let local = eligible(library.tracks.filter { $0.source != .bundled && library.downloads.isAvailable($0) }, limit: 12)
                if !local.isEmpty { MusicShelf(title: "Sur cet iPhone", subtitle: "", tracks: local) }
                if !originals.isEmpty { MusicShelf(title: "Premières ondes", subtitle: "Les instrumentaux de Soryn", tracks: originals) }
            }.pagePadding().padding(.top, 14).padding(.bottom, 28)
        }
        .refreshable { refreshID += 1 }
        .task(id: requestKey) {
            await discovery.search(mood, offline: offline, immediately: true, refresh: refreshID > 0)
        }
        .onDisappear { discovery.cancel() }
    }

    private func eligible(_ tracks: [Track], limit: Int) -> [Track] {
        Array(tracks.lazy.filter { !offline || library.downloads.isAvailable($0) }.prefix(limit))
    }

    private func featured(_ track: Track, context: [Track]) -> some View {
        let current = PlaybackIdentity.matches(player.current, track)
        let playing = current && player.isPlaying
        let loading = current && player.isLoading
        let label = loading ? "Chargement" : playing ? "À l’écoute" : current ? "En pause" : track.source == .bundled ? "Original Soryn" : "À réécouter"
        return Button {
            if current { player.toggle() } else { player.play(track, in: context) }
            library.haptic()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Label(label.uppercased(), systemImage: playing ? "waveform" : "opticaldisc")
                    .font(.caption2.weight(.bold)).tracking(1.3).padding(.horizontal, 12).padding(.vertical, 9)
                    .background(.black.opacity(0.55), in: Capsule())
                Spacer(minLength: 80)
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(track.title).font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .tracking(-1).lineLimit(typeSize.isAccessibilitySize ? 3 : 2).minimumScaleFactor(0.8)
                        Text(track.subtitle).font(.headline.weight(.medium)).lineLimit(2).foregroundStyle(.white.opacity(0.85))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: loading ? "xmark" : playing ? "pause.fill" : "play.fill")
                        .font(.title2.bold()).foregroundStyle(.black).frame(width: 56, height: 56).background(.white, in: Circle())
                }
            }.padding(20).frame(maxWidth: .infinity, minHeight: 254)
                .multilineTextAlignment(.leading).foregroundStyle(.white)
                .background {
                    ArtworkView(track: track, radius: 0, square: false)
                        .scaleEffect(track.source == .bundled ? 1.32 : 1)
                        .clipped()
                        .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.08), location: 0),
                                                       .init(color: .black.opacity(0.12), location: 0.32),
                                                       .init(color: .black.opacity(0.88), location: 1)],
                                                startPoint: .top, endPoint: .bottom))
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(.white.opacity(0.12), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 7)
        }.buttonStyle(.plain).contextMenu { TrackActions(track: track) }
            .accessibilityLabel("\(loading ? "Annuler" : playing ? "Pause" : "Écouter") · \(track.title), \(track.subtitle)")
            .accessibilityIdentifier("home-resume")
    }

    private var shortcuts: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            NavigationLink { RadioView() } label: {
                shortcut(player.radio.active ? "En radio" : "Radio", symbol: "dot.radiowaves.left.and.right", color: library.settings.color)
            }.accessibilityIdentifier("open-personal-radio")
            NavigationLink { TrackCollectionView(title: "Favoris", subtitle: "Tes titres préférés", trackIDs: [], kind: .favorites) } label: {
                shortcut("Favoris", symbol: "heart.fill", color: .pink)
            }
            NavigationLink { DownloadsView() } label: {
                shortcut("Hors ligne", symbol: "arrow.down.circle.fill", color: .mint)
            }
        }.buttonStyle(.plain)
    }

    private func shortcut(_ title: String, symbol: String, color: Color) -> some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 9))
        return layout {
            Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(color)
            Text(title).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.85)
        }.frame(maxWidth: .infinity, minHeight: 52).padding(.vertical, 12).surface(radius: 18)
    }

    private var discoverySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Explorer", subtitle: "YouTube Music")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(moods, id: \.self) { value in FilterPill(title: value, selected: mood == value) { mood = value } } }
            }.scrollClipDisabled()
            if discovery.loading {
                ProgressView("Recherche de titres…").frame(maxWidth: .infinity).padding(.vertical, 24)
            } else if let error = discovery.error {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Découverte indisponible", systemImage: "wifi.exclamationmark").font(.headline)
                    Text(error).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    Button("Réessayer") { refreshID += 1 }.buttonStyle(.bordered)
                }.padding(18).surface()
            } else {
                let songs = Array(discovery.tracks.prefix(12))
                ForEach(Array(songs.prefix(4))) { TrackRow(track: $0, context: songs) }
                if songs.isEmpty { Text("Aucun titre dans ce style.").foregroundStyle(.secondary) }
            }
            NetlabelsLink()
        }
    }
}
