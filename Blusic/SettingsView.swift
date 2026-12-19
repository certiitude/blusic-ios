import SwiftUI

struct SettingsView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var instanceAddress = ""
    @State private var exportURL: URL?
    @State private var sharing = false
    @State private var instanceStatus: String?
    @State private var checkingInstance = false
    @State private var relayAddress = ""
    @State private var relayKey = ""
    @State private var relayStatus: String?
    private let accents = ["blue", "violet", "rose", "mint", "orange", "white"]

    var body: some View {
        Form {
            Section {
                HStack(spacing: 18) {
                    ZStack { RoundedRectangle(cornerRadius: 18).fill(.black).frame(width: 68, height: 68); BlusicMark().foregroundStyle(.white).frame(width: 48, height: 48) }
                    VStack(alignment: .leading, spacing: 5) {
                        Text("soryn.").font(.system(size: 29, weight: .bold, design: .rounded)).tracking(-1)
                        Text(library.settings.usesOfflinePlaybackOnly ? "Lecture hors ligne" : "Lecture en ligne et hors ligne").font(.subheadline).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 8)
            }.listRowBackground(Color.clear)
            Section {
                Picker("Format préféré", selection: Binding(get: { library.settings.audioQuality.rawValue }, set: { value in library.settings.opusAudio = value == "opus"; library.settings.highQualityAudio = value == "high" })) {
                    Text("AAC standard").tag("standard")
                    Text("AAC · meilleur disponible").tag("high")
                    Text("HQ · Opus natif VBR").tag("opus")
                }
                    .accessibilityIdentifier("audio-high-quality")
            } header: { Text("YouTube Music") } footer: {
                Text("Opus conserve les paquets d’origine à débit variable. Le lecteur indique le débit moyen ou « Secours AAC ». Ce choix ne modifie ni tes FLAC ni les anciens téléchargements.")
            }
            Section {
                NavigationLink { SoundSettingsView() } label: { Label("Son et effets", systemImage: "slider.horizontal.3") }
                NavigationLink { Form { playback }.navigationTitle("Lecture") } label: { Label("Lecture et transitions", systemImage: "play.circle") }
                NavigationLink { Form { appearance }.navigationTitle("Apparence") } label: { Label("Apparence et fond rythmé", systemImage: "paintpalette") }
                NavigationLink { Form { sources }.navigationTitle("Sources audio") } label: { Label("Sources audio", systemImage: "antenna.radiowaves.left.and.right") }
            }
            collection
        }
        .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Terminé") { dismiss() } } }
        .onAppear {
            instanceAddress = library.settings.invidiousAddress
            relayAddress = library.settings.youtubeiRelayAddress ?? ""
            relayKey = RelayKeychain.read(server: relayAddress) ?? ""
        }
        .sheet(isPresented: $sharing) { if let exportURL { ShareSheet(items: [exportURL]) } }
    }

    @ViewBuilder private var appearance: some View {
        @Bindable var library = library
            Section("Interface") {
                Picker("Apparence", selection: $library.settings.appearance) {
                    Text("Sombre").tag("dark"); Text("Claire").tag("light"); Text("Système").tag("system")
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Couleur d’accent")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 2)]) {
                        ForEach(accents, id: \.self) { accent in
                            Button { library.settings.accent = accent; library.haptic() } label: {
                                Circle().fill(color(accent)).frame(width: 32, height: 32)
                                    .overlay { if library.settings.accent == accent { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(accent == "white" ? Palette.background : .black.opacity(0.65)) } }
                            }.frame(width: 44, height: 44).buttonStyle(.plain).accessibilityLabel("Accent \(accent)").accessibilityAddTraits(library.settings.accent == accent ? .isSelected : [])
                        }
                    }
                }.padding(.vertical, 7)
                VStack(alignment: .leading) {
                    Text("Arrondi des pochettes")
                    Slider(value: $library.settings.artworkRadius, in: 0...36, step: 1).accessibilityLabel("Arrondi des pochettes")
                }
                Toggle("Animations des pochettes", isOn: $library.settings.animateArtwork)
                ReactiveBackgroundControls()
                Toggle("Retours haptiques", isOn: $library.settings.haptics)
                Toggle("Listes compactes", isOn: $library.settings.compactRows)
            }
    }
    @ViewBuilder private var playback: some View {
        @Bindable var library = library
            Section("Écoute") {
                Toggle("AutoMix · transitions intelligentes", isOn: Binding(get: { library.settings.usesAutoMix }, set: { library.settings.autoMixEnabled = $0 }))
                    .accessibilityIdentifier("audio-automix")
                Text("Analyse locale du rythme et des entrées/sorties. Si les tempos sont fiables et proches, Soryn aligne les battements estimés et adapte temporairement le tempo (±4 %) sans changer la hauteur. Sinon : fondu doux. Nécessite le fichier complet et peut prolonger la première préparation. Pas de séparation des voix ni de garantie sur chaque morceau.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Lecture hors ligne uniquement", isOn: Binding(get: { library.settings.usesOfflinePlaybackOnly }, set: { library.settings.offlinePlaybackOnly = $0 }))
                    .accessibilityIdentifier("offline-playback-only")
                Text("La recherche et la lecture se limitent à tes titres disponibles. Les téléchargements manuels et la synchronisation restent indépendants.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Normalisation audio", isOn: Binding(get: { library.settings.usesAudioNormalization }, set: { library.settings.audioNormalization = $0 }))
                    .accessibilityIdentifier("audio-normalization")
                Text("Équilibre le volume des morceaux vers −16 LUFS, avec une marge de crête et une amplification limitée. Gain fixe à la lecture : pas de compression de la dynamique ni de réencodage. Analyse locale mise en cache ; la première lecture peut demander une préparation supplémentaire. S’applique au prochain titre.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Le suivant est préparé 45 secondes avant la fin. En cas d’échec, les essais continuent sans limite de nombre, avec une pause progressive de 1 à 10 secondes, tant que le titre reste le suivant. Le fichier prêt est réutilisé pour le fondu.").font(.caption).foregroundStyle(.secondary)
                Toggle("Fondu classique entre les titres", isOn: Binding(get: { library.settings.crossfadeEnabled ?? false }, set: { library.settings.crossfadeEnabled = $0 })).disabled(library.settings.usesAutoMix)
                if library.settings.usesCrossfade && !library.settings.usesAutoMix {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Durée du fondu", value: String(format: "%.1f s", library.settings.crossfadeSeconds))
                        Slider(value: Binding(get: { library.settings.crossfadeSeconds }, set: { library.settings.crossfadeDuration = $0 }), in: 0.5...8, step: 0.5)
                            .accessibilityLabel("Durée du fondu entre les titres")
                        Text("Le titre précédent continue pendant la préparation du suivant, puis leurs volumes se croisent. Une source indisponible peut empêcher le chevauchement.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Toggle("Retrouver la file au lancement", isOn: $library.settings.restoreQueue)
                Text("Lecture native en arrière-plan, commandes sur l’écran verrouillé, Bluetooth et AirPlay. Import WAV, ALAC, FLAC, AIFF, AAC et MP3 non protégés, selon le décodage pris en charge par iOS.")
                    .font(.caption).foregroundStyle(.secondary)
            }
    }
    @ViewBuilder private var sources: some View {
            Section("Sources audio") {
                Picker("Accès à l’audio", selection: Binding(get: { library.settings.audioSourceMode }, set: { library.settings.onlineAudioMode = $0 })) {
                    Text("Automatique · accès le plus rapide").tag("auto")
                    Text("YouTube direct").tag("direct")
                    Text("Relais Invidious").tag("invidious")
                    Text("youtubei.js · sur cet iPhone + relais").tag("youtubei")
                }
                Text("Automatique et youtubei.js essaient d’abord le moteur youtubei.js/SABR embarqué sur cet iPhone, puis les secours configurés. Le fichier AAC préparé est lu par le moteur audio natif, sans lecteur vidéo.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Les requêtes youtubei.js peuvent partir directement de cet iPhone pour éviter de dépendre du réseau du relais. Une première préparation peut prendre davantage de temps ; elle reste annulable et limitée à 50 secondes, 20 secondes pour les anciens accès seuls.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TextField("https://ton-instance.example", text: $instanceAddress)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityLabel("Adresse de l’instance Invidious")
                Toggle("Instances de secours automatiques", isOn: Binding(get: { library.settings.usesInvidiousFallback }, set: { library.settings.invidiousAutomaticFallback = $0 }))
                Button("Enregistrer l’instance") {
                    do {
                        let url = try InvidiousService.instanceURL(instanceAddress)
                        library.settings.invidiousInstance = url.absoluteString
                        instanceStatus = "Instance enregistrée : \(url.host ?? url.absoluteString)"
                    } catch { instanceStatus = error.localizedDescription }
                }
                Button {
                    Task {
                        checkingInstance = true
                        defer { checkingInstance = false }
                        do {
                            let service = try InvidiousService(address: instanceAddress, automaticFallback: false)
                            instanceStatus = try await service.checkConnection()
                        } catch { instanceStatus = error.localizedDescription }
                    }
                } label: { HStack { Text("Tester cette instance"); if checkingInstance { Spacer(); ProgressView() } } }.disabled(checkingInstance)
                Button("Revenir à l’instance par défaut") {
                    library.settings.invidiousInstance = nil
                    instanceAddress = InvidiousService.defaultInstance
                    instanceStatus = nil
                }
                if let instanceStatus { Text(instanceStatus).font(.caption).foregroundStyle(.secondary) }
                Link("Instances publiques Invidious", destination: URL(string: "https://docs.invidious.io/instances/")!)
                Text("La recherche interroge les chansons de YouTube Music. Cette instance sert de relais AAC/M4A dans le mode automatique, ou de source principale en mode Invidious. Les appels d’API sont limités à 5 secondes par instance.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Invidious") } footer: { Text("Service communautaire non officiel : certaines instances bloquent l’API et certains titres sont indisponibles. La qualité AAC est compressée, pas lossless. Les serveurs de secours proviennent de l’annuaire public du projet et doivent annoncer leur API comme active.") }
            Section("Relais youtubei.js") {
                if let bundled = BundledRelayConfiguration.load() {
                    LabeledContent("Relais préconfiguré", value: bundled.server.host ?? "Soryn")
                    Text("Accès application sans date d’expiration ni quota d’écoutes Soryn. Les limites de Render Free et les restrictions de YouTube restent applicables.").font(.caption).foregroundStyle(.secondary)
                    Button("Utiliser le relais Soryn préconfiguré") {
                        do {
                            try RelayKeychain.save(bundled.applicationAccess, server: bundled.server.absoluteString)
                            library.settings.youtubeiRelayAddress = bundled.server.absoluteString
                            library.settings.youtubeiRelayDisabled = false
                            library.settings.onlineAudioMode = "auto"
                            relayAddress = bundled.server.absoluteString; relayKey = bundled.applicationAccess
                            relayStatus = "Relais Soryn activé ; lecteur audio natif conservé."
                        } catch { relayStatus = error.localizedDescription }
                    }
                }
                TextField("https://ton-relais.example", text: $relayAddress).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Clé d’accès au relais", text: $relayKey)
                Button("Enregistrer le relais") {
                    do {
                        let server = try InvidiousService.instanceURL(relayAddress).absoluteString
                        guard relayKey.count >= 24 else { throw BlusicError.message("La clé doit contenir au moins 24 caractères.") }
                        try RelayKeychain.save(relayKey, server: server)
                        library.settings.youtubeiRelayAddress = server
                        library.settings.youtubeiRelayDisabled = false
                        relayStatus = "Relais configuré pour le mode automatique. Sa disponibilité audio dépend du fournisseur."
                    } catch { relayStatus = error.localizedDescription }
                }
                Button("Désactiver ce relais") { library.settings.youtubeiRelayDisabled = true; library.settings.youtubeiRelayAddress = nil; if library.settings.audioSourceMode == "youtubei" { library.settings.onlineAudioMode = "auto" }; relayAddress = ""; relayKey = ""; relayStatus = nil }
                if let relayStatus { Text(relayStatus).font(.caption).foregroundStyle(.secondary) }
                Text("Le relais utilise youtubei.js et vérifie le fichier complet avant de relayer l’audio au lecteur natif. L’IPA contient un accès application, copié dans le trousseau et exclu des sauvegardes JSON ; elle ne contient ni la clé d’administration Render ni la clé maître du serveur. Le fournisseur peut encore refuser certains titres.").font(.caption).foregroundStyle(.secondary)
            }
    }
    @ViewBuilder private var collection: some View {
            Section("Bibliothèque") {
                NavigationLink { SorynAccountView() } label: { Label("Compte facultatif · synchronisation Internet", systemImage: "person.crop.circle") }
                NavigationLink { SorynSyncView() } label: { Label("Synchroniser avec Windows", systemImage: "desktopcomputer.and.iphone") }
                NavigationLink { DownloadsView() } label: { Label("Téléchargements hors ligne", systemImage: "arrow.down.circle") }
                NavigationLink { ManageFilesView() } label: { Label("Gérer les fichiers importés", systemImage: "internaldrive") }
                Button {
                    do { exportURL = try library.exportBackup(); sharing = true }
                    catch { library.error = error.localizedDescription }
                } label: { Label("Exporter la bibliothèque JSON", systemImage: "square.and.arrow.up") }
                Text("La sauvegarde contient les playlists, favoris, paroles et statistiques. Conserve séparément les fichiers audio. Restauration via Bibliothèque → + → Importer une playlist → Choisir un fichier.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("À propos") {
                NavigationLink("Confidentialité et sources") { privacy }
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            }
    }
    private func color(_ accent: String) -> Color { var settings = AppSettings(); settings.accent = accent; return settings.color }
    private var privacy: some View {
        List {
            Section("Sur ton iPhone") { Text("Le compte Soryn reste facultatif. Aucune publicité ajoutée ni outil de mesure d’audience. Fichiers, favoris, réglages, paroles et historique sont enregistrés dans le conteneur de l’application. Les sauvegardes iCloud de l’iPhone peuvent les inclure selon tes réglages système. La synchronisation Windows est facultative, locale et chiffrée ; ses détails sont affichés dans Synchroniser avec Windows. Si tu connectes un compte, la bibliothèque de métadonnées est aussi synchronisée par HTTPS avec le service de comptes Soryn ; les fichiers audio ne sont pas transférés. La session est conservée dans le trousseau. Se déconnecter ou supprimer son compte ne supprime pas la bibliothèque locale.") }
            Section("Connexions externes") {
                Text("Netlabels est un catalogue séparé. À son ouverture, les recherches et les demandes de pochettes sont envoyées à Internet Archive. Un téléchargement enregistre le FLAC, la référence de publication et sa licence sur l’iPhone. Les recherches YouTube Music ne sont pas envoyées à Internet Archive.")
                Link("Internet Archive · Netlabels", destination: URL(string: "https://archive.org/details/netlabels")!)
                Text("La recherche de chansons transmet la requête à music.youtube.com, sans connexion au compte Google. L’accès audio direct transmet l’identifiant de chanson à www.youtube.com avec un contexte de client iOS, puis lit un flux HTTPS Google. Le mode automatique peut aussi contacter l’instance Invidious choisie ; le mode direct n’utilise pas ce relais pour la lecture. Les imports YouTube utilisent Invidious. En cas de panne du relais, le secours consulte api.invidious.io et peut contacter d’autres instances publiques. Les pochettes peuvent contacter Google. Les fichiers validés sont mis en cache, avec une expiration de 24 heures pour la qualité normale ou de 10 minutes pour un flux bas débit. Une recherche de paroles transmet le titre et l’artiste à LRCLIB. Le lecteur vidéo officiel n’est ouvert que sur demande depuis le menu d’un titre.")
                Text("Le résolveur embarqué, notamment le mode Opus, prépare l’audio sur l’iPhone en contactant YouTube et les services Google d’attestation et de diffusion. Il utilise des contextes anonymes Android ou Web et une session éphémère, pas les cookies de ton compte Google ou de Safari. Le moteur WebKit ne lit aucune vidéo : seuls les octets audio validés vont au lecteur natif. Le relais AAC configuré peut servir de secours si l’Opus est indisponible.")
                Text("La radio transmet l’identifiant du morceau de départ à YouTube Music pour obtenir des chansons apparentées. Le classement selon tes favoris et tes écoutes se fait localement ; les titres écartés sont mémorisés sur cet iPhone. AutoMix analyse les fichiers audio sur l’appareil et conserve un cache local de rythme et de silences. Aucune analyse PCM, grille rythmique ou liste de goûts n’est envoyée à un service d’IA.")
                Link("Documentation Invidious", destination: URL(string: "https://docs.invidious.io/")!)
                Link("Confidentialité Google", destination: URL(string: "https://policies.google.com/privacy")!)
                Link("Conditions YouTube", destination: URL(string: "https://www.youtube.com/t/terms")!)
                Link("LRCLIB", destination: URL(string: "https://lrclib.net")!)
            }
            Section("Crédits") {
                Text("Identité visuelle Soryn fournie par le créateur. Pochettes et quatre instrumentaux de démonstration créés pour ce projet (anciennement Blusic Studio). Les paroles obtenues via LRCLIB et les contenus YouTube appartiennent à leurs titulaires respectifs.")
                Text("Les fichiers lossless restent sans réencodage avec les effets désactivés et la vitesse normale. Les effets, le mixage iOS et la sortie audio peuvent convertir le signal. Aucune conversion MP3 → lossless et aucune garantie bit-perfect.")
            }
        }.font(.subheadline).navigationTitle("En toute transparence").navigationBarTitleDisplayMode(.inline)
    }
}

struct ManageFilesView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AudioPlayer.self) private var player
    @State private var removing: Track?
    private var imported: [Track] { library.tracks.filter { $0.source == .local } }
    var body: some View {
        List {
            if imported.isEmpty { EmptyState(symbol: "internaldrive", title: "Rien à ranger", message: "Les fichiers que tu importes apparaîtront ici.") }
            ForEach(imported) { track in
                VStack(alignment: .leading, spacing: 5) { Text(track.title).font(.headline); Text(track.subtitle).font(.caption).foregroundStyle(.secondary) }
                    .swipeActions { Button("Supprimer", role: .destructive) { removing = track } }
            }
        }
        .navigationTitle("Fichiers importés")
        .confirmationDialog("Supprimer ce fichier de Soryn ?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Supprimer le fichier et ses références", role: .destructive) {
                if let removing { player.forget(removing.id); library.remove(removing) }
                removing = nil
            }
        } message: { Text("Le fichier original dans Fichiers n’est pas supprimé.") }
    }
}
