import SwiftUI

struct PlayerView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = "artwork"
    #if DEBUG
    init(previewArguments: [String] = ProcessInfo.processInfo.arguments) {
        if previewArguments.contains("--blusic-lyrics") { _mode = State(initialValue: "lyrics") }
        else if previewArguments.contains("--blusic-queue") { _mode = State(initialValue: "queue") }
    }
    #endif
    @State private var showSound = false
    @State private var showSleep = false
    @State private var showDetails = false
    @State private var confirmClearQueue = false
    @State private var showPrevious = false
    @State private var queueEditing: EditMode = .inactive

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ReactivePlayerBackground()
                if mode == "queue" {
                    queueLayout
                } else if mode == "lyrics", let track = player.current {
                    lyricsLayout(track)
                } else {
                  ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Capsule().fill(.white.opacity(0.28)).frame(width: 36, height: 5).padding(.top, 12)
                        header.padding(.top, 6).padding(.bottom, 12)
                        if let track = player.current {
                            let size = min(geometry.size.width - 62, max(150, geometry.size.height - 466))
                            Group {
                                    ArtworkView(track: track, size: size, radius: library.settings.artworkRadius)
                                        .overlay(RoundedRectangle(cornerRadius: library.settings.artworkRadius).stroke(.white.opacity(0.14), lineWidth: 0.7))
                                        .shadow(color: .black.opacity(0.3), radius: 25, y: 17)
                                        .scaleEffect(player.isPlaying || !library.settings.animateArtwork || reduceMotion ? 1 : 0.92)
                                        .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8), value: player.isPlaying)
                                        .id(track.id).transition(.opacity)
                                        .accessibilityHidden(false)
                                        .accessibilityLabel("Pochette de \(track.title)")
                                        .accessibilityAction(named: "Ajouter ou retirer des favoris") { library.toggleFavorite(track) }
                                        .onTapGesture(count: 2) { library.toggleFavorite(track) }
                                        .frame(maxWidth: .infinity).frame(height: size + 20)
                            }.animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: track.id).padding(.bottom, 10)

                            metadata(track).padding(.bottom, 2)
                            if player.isLoading {
                                VStack(spacing: 8) {
                                    if let fraction = player.loadingProgress { ProgressView(value: fraction).tint(.white) }
                                    HStack {
                                        Text(player.loadingMessage).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                                        Spacer(minLength: 6)
                                        if let fraction = player.loadingProgress { Text("\(Int(fraction * 100)) %").font(.caption.monospacedDigit()) }
                                        Button("Annuler") { player.pause() }.font(.caption.bold())
                                    }
                                }.padding(.bottom, 16)
                            } else if let error = player.error {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(error).font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(4)
                                    Button("Réessayer") { player.play(track) }.font(.caption.bold())
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 14)
                            }
                            progress.padding(.bottom, 8)
                            transport.padding(.bottom, 12)
                            HStack(spacing: 12) {
                                Image(systemName: "speaker.fill").font(.system(size: 11))
                                Slider(value: Binding(get: { Double(library.settings.volume) }, set: { library.settings.volume = Float($0) }), in: 0...1)
                                    .tint(.white.opacity(0.75)).accessibilityLabel("Volume du lecteur")
                                Image(systemName: "speaker.wave.3.fill").font(.system(size: 13))
                            }.foregroundStyle(.white.opacity(0.72)).padding(.horizontal, 7).padding(.bottom, 12)
                            tools
                            if geometry.size.height >= 730, !player.shuffle, player.repeatMode != .one, !player.stopAtEnd, let next = player.queueTimeline.upcoming.first {
                                Button { mode = "queue" } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(track: next, size: 38, radius: 8)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("À SUIVRE").font(.caption2.bold()).tracking(1).foregroundStyle(.white.opacity(0.7))
                                            Text("\(next.title) · \(next.subtitle)").font(.subheadline.weight(.medium)).lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right").font(.caption)
                                    }.padding(.vertical, 12).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                            if let deadline = player.sleepDeadline {
                                HStack(spacing: 6) {
                                    Image(systemName: "moon.zzz.fill")
                                    Text("Arrêt à \(deadline.formatted(date: .omitted, time: .shortened))")
                                }.font(.caption).foregroundStyle(.white.opacity(0.6)).padding(.top, 14)
                            } else if player.stopAtEnd {
                                Text("Arrêt à la fin du titre").font(.caption).foregroundStyle(.white.opacity(0.6)).padding(.top, 14)
                            }
                        }
                    }.padding(.horizontal, 28).padding(.bottom, 20).frame(maxWidth: .infinity).frame(minHeight: geometry.size.height, alignment: .top)
                  }
                }
            }
        }
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .sheet(isPresented: $showSound) { NavigationStack { SoundSettingsView() }.presentationDetents([.large]) }
        .sheet(isPresented: $showSleep) { SleepTimerView().presentationDetents([.height(380)]) }
        .sheet(isPresented: $showDetails) { NavigationStack { PlaybackDetailsView() } }
        .confirmationDialog("Vider les titres à suivre ?", isPresented: $confirmClearQueue, titleVisibility: .visible) {
            Button("Vider la suite", role: .destructive) { player.radio.stop(); player.clearQueue() }
        } message: { Text("Le titre en cours continue. La radio sera arrêtée, sans supprimer de musique.") }
    }
    private func lyricsLayout(_ track: Track) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(.white.opacity(0.28)).frame(width: 36, height: 5).padding(.top, 12)
            header.padding(.top, 6).padding(.bottom, 8)
            HStack(spacing: 12) {
                ArtworkView(track: track, size: 46, radius: 10)
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title).font(.headline).lineLimit(1)
                    Text(track.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer(minLength: 0)
                IconButton(symbol: library.isFavorite(track) ? "heart.fill" : "heart", label: "Favori") { library.toggleFavorite(track) }
            }.padding(.bottom, 8)
            LyricsView(track: track).frame(maxWidth: .infinity, maxHeight: .infinity).layoutPriority(1)
                .accessibilityIdentifier("expanded-lyrics")
            if player.isLoading {
                HStack { ProgressView().tint(.white); Text(player.loadingMessage).font(.caption).lineLimit(1) }.padding(.vertical, 4)
            } else if let error = player.error {
                HStack {
                    Text(error).font(.caption).lineLimit(2)
                    Button("Réessayer") { player.play(track) }.font(.caption.bold())
                }.padding(.vertical, 4)
            }
            progress.padding(.top, 4)
            transport.frame(height: 72)
            tools.padding(.bottom, 8)
        }.padding(.horizontal, 28)
    }
    private var header: some View {
        HStack {
            IconButton(symbol: "chevron.down", label: "Fermer le lecteur") { dismiss() }
            Spacer()
            VStack(spacing: 5) {
                Text(mode == "lyrics" ? "PAROLES" : mode == "queue" ? "FILE D’ATTENTE" : player.radio.active ? "RADIO" : "À L’ÉCOUTE")
                    .font(.caption2.bold()).tracking(1.5).lineLimit(1)
                if let track = player.current {
                    Text(track.album.isEmpty ? track.sourceLabel : track.album)
                        .font(.caption).foregroundStyle(.white.opacity(0.76)).lineLimit(1)
                }
            }
            Spacer()
            Menu {
                if let track = player.current { TrackActions(track: track) }
                if player.radio.active {
                    Button("Moins de ce titre", systemImage: "hand.thumbsdown") { player.radio.dislikeCurrent() }
                    Button("Arrêter la radio", systemImage: "stop.circle") { player.radio.stop() }
                }
                Button { showSleep = true } label: { Label("Minuterie de sommeil", systemImage: "moon.zzz") }
                Button { showSound = true } label: { Label("Réglages audio", systemImage: "slider.horizontal.3") }
                if player.loopA == nil { Button("Définir le début de boucle A") { player.loopA = player.position } }
                else if player.loopB == nil { Button("Définir la fin de boucle B") { if player.position > (player.loopA ?? 0) { player.loopB = player.position } } }
                else { Button("Désactiver la boucle A–B") { player.loopA = nil; player.loopB = nil } }
            } label: { Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44) }.tint(.white)
                .accessibilityLabel("Options de lecture")
        }.padding(.horizontal, -10)
    }
    private func metadata(_ track: Track) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title).font(.system(.title2, design: .rounded, weight: .bold)).tracking(-0.5).lineLimit(2)
                if let artistID = track.artistID {
                    Button { library.requestedArtist = MusicArtist(id: artistID, name: track.subtitle) } label: {
                        HStack(spacing: 5) {
                            Text(track.subtitle).lineLimit(1)
                            Image(systemName: "chevron.right").font(.caption2)
                        }.font(.body).foregroundStyle(.white.opacity(0.87))
                    }.buttonStyle(.plain)
                } else {
                    Text(track.subtitle).font(.body).foregroundStyle(.white.opacity(0.87)).lineLimit(1)
                }
                Button { showDetails = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform")
                        Text(player.isTransitioning ? (library.settings.usesAutoMix ? "Transition AutoMix" : "Fondu en cours") : player.formatLabel.isEmpty ? track.sourceLabel : player.formatLabel)
                        if player.loopB != nil { Text("· A–B") }
                        Image(systemName: "chevron.right").font(.caption2)
                    }.font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.87)).lineLimit(2)
                        .multilineTextAlignment(.leading).padding(.horizontal, 11).padding(.vertical, 6)
                        .background(.white.opacity(0.1), in: Capsule()).frame(minHeight: 44)
                }.buttonStyle(.plain).accessibilityHint("Afficher les détails audio")
            }
            Spacer(minLength: 0)
            IconButton(symbol: library.isFavorite(track) ? "heart.fill" : "heart", label: library.isFavorite(track) ? "Retirer des favoris" : "Ajouter aux favoris") { library.toggleFavorite(track) }
                .foregroundStyle(library.isFavorite(track) ? Color.pink : Color.white).background(.white.opacity(0.12), in: Circle())
        }
    }
    private var progress: some View {
        PlaybackProgressView()
    }
    private var transport: some View {
        HStack {
            IconButton(symbol: "shuffle", label: player.shuffle ? "Désactiver l’aléatoire" : "Lecture aléatoire") { player.shuffle.toggle(); library.haptic() }
                .foregroundStyle(player.shuffle ? library.settings.color : .white.opacity(0.45))
            Spacer(minLength: 5)
            IconButton(symbol: "backward.end.fill", label: "Titre précédent") { player.previous() }.font(.title)
            Spacer(minLength: 5)
            Button { player.toggle(); library.haptic() } label: {
                ZStack {
                    Circle().fill(.white.opacity(0.95)).frame(width: 66, height: 66)
                    if player.isLoading { Image(systemName: "xmark").font(.system(size: 22, weight: .semibold)).foregroundStyle(.black) }
                    else { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 27, weight: .semibold)).foregroundStyle(.black).offset(x: player.isPlaying ? 0 : 2) }
                }
            }.buttonStyle(.plain).accessibilityLabel(player.isLoading ? "Annuler le chargement" : player.isPlaying ? "Pause" : "Lire")
            Spacer(minLength: 5)
            IconButton(symbol: "forward.end.fill", label: "Titre suivant") { player.next() }
            Spacer(minLength: 5)
            IconButton(symbol: player.repeatMode.icon, label: "Répétition : \(player.repeatMode.rawValue)") { player.repeatMode.cycle(); library.haptic() }
                .foregroundStyle(player.repeatMode == .off ? .white.opacity(0.45) : library.settings.color)
        }.padding(.horizontal, -6)
    }
    private var tools: some View {
        HStack {
            IconButton(symbol: "quote.bubble", label: "Paroles") { mode = mode == "lyrics" ? "artwork" : "lyrics" }
                .background(mode == "lyrics" ? .white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 13))
            Spacer()
            IconButton(symbol: "slider.horizontal.3", label: "Égaliseur, tonalité et vitesse") { showSound = true }
            Spacer()
            AirPlayPicker().frame(width: 44, height: 44).accessibilityLabel("AirPlay et sortie audio")
            Spacer()
            IconButton(symbol: "list.bullet", label: "File d’attente") { mode = mode == "queue" ? "artwork" : "queue" }
                .background(mode == "queue" ? .white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 13))
        }.foregroundStyle(.white.opacity(0.88)).padding(.horizontal, 12).padding(.vertical, 3)
            .background(.white.opacity(0.09), in: Capsule())
    }
    private var queueLayout: some View {
        let timeline = player.queueTimeline
        let upcoming = timeline.upcoming
        let previous = timeline.previous
        return VStack(spacing: 0) {
            Capsule().fill(.white.opacity(0.28)).frame(width: 36, height: 5).padding(.top, 12)
            header.padding(.top, 6)
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("À suivre").font(.title2.bold())
                    Text("\(upcoming.count) titre\(upcoming.count == 1 ? "" : "s")" + (player.shuffle ? " · aléatoire" : queueEditing.isEditing ? " · glisse pour réordonner" : "")).font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                if !upcoming.isEmpty || queueEditing.isEditing {
                    Button(queueEditing.isEditing ? "Terminé" : "Modifier") {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            queueEditing = queueEditing.isEditing ? .inactive : .active
                        }
                    }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                }
                IconButton(symbol: "trash", label: "Vider la suite") { confirmClearQueue = true }
                    .disabled(upcoming.isEmpty && !player.radio.active)
            }.padding(.vertical, 12)
            List {
                if let track = player.current {
                    Section("À l’écoute") { TrackRow(track: track) { player.toggle() }.listRowBackground(Color.clear) }
                }
                Section(player.radio.active ? "Ta radio continue" : "Les prochains titres") {
                    if upcoming.isEmpty {
                        Text("Ajoute un titre avec « Écouter ensuite » depuis son menu.").font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
                    }
                    ForEach(upcoming) { track in
                        TrackRow(track: track, showMenu: !queueEditing.isEditing) { player.playQueued(track) }
                            .listRowBackground(Color.clear).moveDisabled(player.shuffle)
                    }.onDelete { player.removeUpcoming(at: $0) }.onMove { player.moveUpcoming(from: $0, to: $1) }
                }
                if !previous.isEmpty {
                    Section {
                        DisclosureGroup(player.shuffle ? "Déjà écoutés dans ce cycle" : "Précédents dans la file", isExpanded: $showPrevious) {
                            if showPrevious {
                                ForEach(previous) { track in TrackRow(track: track) { player.playQueued(track) } }
                            }
                        }.listRowBackground(Color.clear)
                    }
                }
            }.listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode, $queueEditing)
                .environment(\.defaultMinListHeaderHeight, 24)
                .padding(.horizontal, -12)
                .onChange(of: upcoming.isEmpty) { _, empty in if empty { queueEditing = .inactive } }
                .accessibilityIdentifier("playback-queue")
            progress.padding(.top, 8)
            transport.frame(height: 80)
            tools.padding(.bottom, 8)
        }.padding(.horizontal, 24)
    }
}

private struct PlaybackProgressView: View {
    @Environment(AudioPlayer.self) private var player
    @State private var scrubbing = false
    @State private var scrubPosition = 0.0
    @State private var scrubTrackID: UUID?
    var body: some View {
        VStack(spacing: 3) {
            Slider(value: Binding(get: { scrubbing ? scrubPosition : min(player.position, max(0.01, player.duration)) }, set: { scrubPosition = $0 }),
                   in: 0...max(0.01, player.duration), onEditingChanged: { editing in
                if editing { scrubPosition = player.position; scrubTrackID = player.current?.id; scrubbing = true }
                else { scrubbing = false; if scrubTrackID == player.current?.id { player.seek(to: scrubPosition) } }
            }).tint(.white).disabled(player.current?.isNative != true).accessibilityLabel("Position de lecture")
            HStack {
                Text((scrubbing ? scrubPosition : player.position).clock)
                Spacer()
                Text("−" + max(0, player.duration - (scrubbing ? scrubPosition : player.position)).clock)
            }.font(.caption.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
        }
        .onChange(of: player.current?.id) { _, _ in scrubbing = false; scrubTrackID = nil }
    }
}

private struct PlaybackDetailsView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            if let track = player.current {
                Section("Le titre") {
                    LabeledContent("Titre", value: track.title)
                    LabeledContent("Artiste", value: track.subtitle)
                    Label(library.downloads.isAvailable(track) ? "Disponible hors ligne" : "Connexion nécessaire", systemImage: library.downloads.isAvailable(track) ? "checkmark.circle.fill" : "network")
                    if let page = track.archivePage {
                        Link("Internet Archive · publication", destination: page)
                        if let url = track.archiveLicense, let license = Netlabels.license(url.absoluteString) {
                            Link("Licence Creative Commons", destination: license)
                        }
                    }
                }
            }
            Section("Format et lecture") {
                Text(player.formatLabel.isEmpty ? "Format en cours de détection" : player.formatLabel)
                if let latency = player.firstAudioLatency { LabeledContent("Démarrage mesuré", value: String(format: "%.1f s", latency)) }
                if let status = player.normalizationMessage { Text(status) }
                if let status = player.autoMixMessage { Text(status) }
                if let status = player.upcomingPreparationStatus { Text(status) }
                Text("Le format du fichier ne garantit pas une sortie bit-perfect. iOS et la liaison audio peuvent convertir le signal.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Fond rythmé") {
                Text(!library.settings.usesReactiveBackground ? "Désactivé dans tes réglages." : player.isStreaming ? (player.reactiveBackgroundMessage ?? "Connexion de l’analyse au flux…") : "Réagit au PCM du moteur natif quand le lecteur est visible. Suspendu en pause et avec la réduction des animations.")
                    .font(.subheadline)
            }
        }.navigationTitle("Détails audio").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Terminé") { dismiss() } } }
    }
}

struct SleepTimerView: View {
    @Environment(AudioPlayer.self) private var player
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 23) {
            Image(systemName: "moon.zzz.fill").font(.system(size: 30)).foregroundStyle(.indigo).padding(.top, 30)
            Text("La musique s’endort avec toi.").font(.title3.bold())
            HStack(spacing: 12) {
                ForEach([15, 30, 45, 60], id: \.self) { minutes in
                    Button { player.setSleep(minutes: minutes); dismiss() } label: {
                        VStack(spacing: 5) { Text("\(minutes)").font(.title2.bold()); Text("min").font(.caption) }.frame(maxWidth: .infinity).padding(.vertical, 16).surface(radius: 16)
                    }.buttonStyle(.plain)
                }
            }
            Button("À la fin du titre") { player.setSleep(minutes: nil); player.stopAtEnd = true; dismiss() }
            Button("Désactiver la minuterie", role: .destructive) { player.setSleep(minutes: nil); dismiss() }.font(.subheadline)
            Spacer(minLength: 0)
        }.padding(.horizontal, 24).frame(maxWidth: .infinity).background(Palette.background)
    }
}
