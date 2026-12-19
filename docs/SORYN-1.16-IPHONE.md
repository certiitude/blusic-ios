# Soryn 1.16.0 · iPhone

Build 23, iOS 17 ou supérieur, identifiant `app.blusic.ios`. Les métadonnées
Netlabels sont facultatives. La bibliothèque reste au format 1, avec les mêmes
références de favoris, de playlists et de fichiers locaux.

## Utilisation

- **Accueil** : lecture ou pause depuis la pochette, raccourcis vers la radio,
  les favoris et les téléchargements. Un premier lancement peut lire directement
  les instrumentaux embarqués. La découverte YouTube Music reste accessible.
- **Recherche** : champ fixe, filtres titres/artistes et bibliothèque. La carte
  **Explorer en FLAC** ouvre un catalogue séparé. La requête YouTube Music
  n’y est jamais recopiée. La recherche Netlabels porte sur les titres des
  publications, les artistes et les styles, avec au plus 36 résultats avant filtrage.
- **Bibliothèque → Albums** : regroupement par artiste et nom d’album. Chercher
  un morceau conserve le reste de l’album. L’ordre est celui de la bibliothèque,
  faute de numéros de piste fiables sur toutes les sources. Les compilations
  multi-artistes peuvent être réparties entre plusieurs groupes.
- **Lecteur** : double toucher sur la pochette pour les favoris, format du fichier
  ouvrant les détails audio et aperçu de la suite dans l’ordre normal. Le fond
  utilise deux cadrages de la pochette. Les variations suivent les mesures du
  moteur natif ou du flux progressif compatible, à 24 images/s maximum.
- **Réglages** : accès séparés au son, à la lecture, à l’apparence et aux sources.
  Le réglage AAC/Opus s’applique uniquement à YouTube Music.

## FLAC gratuit : périmètre et vérification

L’application consulte directement la [recherche Internet Archive](https://archive.org/advancedsearch.php)
et [les métadonnées publiques](https://archive.org/developers/metadata-schema/index.html)
de la [collection Netlabels](https://archive.org/details/netlabels). Les appels
testés ne demandent ni compte, ni clé d’API, ni PC. La disponibilité des fichiers
reste sous le contrôle de l’hébergeur et des ayants droit.

Les éléments restreints, les licences non reconnues et les fichiers privés sont
écartés. L’écran de l’album fournit un lien vers la publication et sa licence.
Le téléchargement se fait titre par titre, sur demande, en gardant la page
ouverte. Quitter la page annule le transfert. Limites de sélection : 300 Mo et
2 heures par piste. Une publication peut être référencée sans fichier compatible.

Soryn accepte les FLAC identifiés comme originaux et les dérivés dont le parent
public est un WAVE, AIFF ou FLAC original. Avant l’ajout aux fichiers locaux,
il compare la taille et la somme de contrôle du service, vérifie le codec et la
durée, puis décode le fichier entier avec AVAudioFile. Les octets restent ceux
du fichier téléchargé. La somme de contrôle détecte une erreur de transfert ;
elle ne certifie pas l’origine du master. Le menu partage la page du label.
Les titres restent lisibles hors ligne dans **Bibliothèque → Netlabels**.
Les fichiers audio restent sur l’iPhone, hors des sauvegardes JSON.

### Contrôle indépendant du 19 décembre 2026

La recherche « Boogie Belgique » a renvoyé `DWK217` et `DWK260`. Pour
[Forever & Ever, Nightwalker (Vol. 1)](https://archive.org/details/DWK217)
de Boogie Belgique, licence [CC BY-NC-ND 3.0](https://creativecommons.org/licenses/by-nc-nd/3.0/),
le WAV parent (61 760 508 octets) et le FLAC (30 564 044 octets) ont été
téléchargés intégralement et décodés avec libsndfile sous Windows.

- 15 439 046 trames stéréo, 44 100 Hz, 16 bits, soit environ 350,09 secondes.
- 61 756 184 octets PCM comparés, tous identiques.
- SHA-256 du PCM entrelacé little-endian :
  `7998caa6f27bc0ce32bb27ba96e379ee992b1832d7f4eee0cfa0c2a093b89229`.

Reproduction : `python tools/check_netlabels.py` avec `soundfile` installé
(environ 92 Mo de trafic). Aucun extrait de cette œuvre n’est livré avec Soryn.
Le test hors réseau utilise une seconde de PCM synthétique encodée en FLAC.

Ce résultat vaut pour ce morceau. Il ne prouve ni l’historique de production
de tous les masters, ni une sortie bit-perfect sur Bluetooth ou avec effets.
[Jamendo](https://developer.jamendo.com/v3.0/tracks) documente aussi le FLAC,
avec un identifiant développeur et des autorisations de téléchargement par titre.
Aucune API gratuite vérifiée ne fournit les mêmes enregistrements que tout le
catalogue YouTube Music en lossless. Les sources AAC et Opus restent distinctes.

## Validation Apple

Le workflow `ios.yml` sépare l’IPA arm64, les tests déterministes, les essais
réseau et les captures sur simulateur. La suite Netlabels vérifie notamment
la licence, le filtrage, la détection d’un FLAC endommagé et le décodage natif.
`testLiveNetlabelsCatalogAndNativeFLACWithoutCredentials` vérifie le parcours
réseau avec le même morceau. Les captures utilisent la bibliothèque locale de
démonstration. Une capture ne démontre ni la lecture réseau ni la synchronisation
musicale. L’installation sur iPhone nécessite toujours une signature Apple.
