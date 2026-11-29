---
name: Time Keeper
colors:
  paper: "#FFFFFF"
  ink: "#111318"
  accent: "#1F3A8A"
typography:
  title: "New York (serif système), .largeTitle semibold"
  body: "SF Pro, .body"
---

# Time Keeper : le système de design

Ce fichier gagne sur tout skill de design. Une correction du propriétaire devient une règle ici, avec sa raison.

## Overview
Un cadran de montre : classique, moderne, épuré. Le jour, c'est le cadran en acier bleui. La nuit, c'est le même cadran dans le noir : seules les aiguilles brillent, comme une montre au lume. Des titres en serif posés sur un fond nu, des filets fins, une seule couleur d'accent. Un outil, pas un coach : jamais de culpabilisation, de jeu ou de récompense. La règle est posée, elle s'applique.

## Colors
Tout est dans `ios/TimeKeeper/Theme.swift`. Une couleur porte un sens, jamais une décoration.

### Le mode sombre : « la nuit au lume »
Le sombre n'est pas le noir d'iOS : il assombrit vraiment l'écran, pour quelqu'un au lit à 23 h. Un fond presque noir teinté de bleu nuit, des cellules à peine plus claires, un texte crème plutôt que blanc, et une seule lumière : le vert pâle du lume (`#A6F2C8`), la peinture qui brille sur les aiguilles d'une montre. Il remplace le bleu partout : liens, interrupteurs, bouton plein, cadran, compteur. Le cadran, le grand chiffre de l'onboarding et les pierres du jeton portent un halo de lume ; rien d'autre ne brille.
- Les pastilles deviennent creuses : fond `raised`, glyphe de leur couleur, filet de la même couleur à 35 %. Plus d'aplats vifs dans le noir.
- L'onboarding, le paywall et l'écran d'accès ont un ciel : un dégradé nuit en haut et 70 étoiles fixes, très pâles. Jamais dans les listes.
- Les hiboux ont leur version de nuit (`*-nuit.png`, `store/make/owl/nuit.py`) : même dessin, plumage nuit, ventre gris lune, liseré bleu clair du côté de la lune. L'écran de blocage prend toujours le hibou de nuit.
- Le jeton : studio de nuit (`env-nuit.png`), lumière froide et plus basse, pierres-index et filet-jauge en lume.
- Pourquoi : Tom veut un sombre « qui assombrit et vraiment original » (2026-11-29), et la niche se sert de l'app la nuit. Le lume reste dans le thème montre et ne fatigue pas les yeux.

| Nom | Clair | Sombre | Rôle |
|---|---|---|---|
| `Theme.ground` | fond groupé système | `#05070D` | le fond des listes |
| `Theme.backdrop` | fond système | `#05070D` | le fond de l'onboarding, du paywall, de l'accès |
| `Theme.surface` | cellule système | `#0D1120` | les cellules |
| `Theme.raised` | remplissage système | `#161C2E` | une pastille, un bouton secondaire |
| `Theme.ink` | `label` | `#ECE5D4` | le texte, crème la nuit |
| `Theme.link` | bleu système | `#A6F2C8` | les liens et boutons des listes |
| `Theme.on` | vert système | `#A6F2C8` | les interrupteurs |
| `Theme.accent` | `#1F3A8A` | `#A6F2C8` | l'action, le cadran, le bouton plein |
| `Theme.onAccent` | `#FFFFFF` | `#04140C` | le texte posé sur l'accent |
| `Theme.blocked` | `#B3261E` | `#FF7B70` | seulement « Bloqué » |
| `Theme.pending` | `#8A5300` | `#F5B451` | seulement un changement en attente |
| `Theme.pendingGround` | `#FFF4DE` | `#221808` | le fond de la bannière en attente |
| `Theme.field` | `#F0F1F4` | `#141A2A` | le fond d'un champ |
| `Theme.accentGround` | `#EEF2FC` | `#0C2119` | le fond d'un choix sélectionné (onboarding) |
| `Theme.hairline` | `#E4E6EB` | `#1E2436` | les filets et contours de choix |
| nuit | `#05070D` | `#05070D` | l'écran de blocage, toujours sombre, bouton lume |
| `Theme.paper` | `#F7EBDB` | `#161C2E` | derrière le hibou des Réglages |

- Pourquoi le bleu et plus l'orange : l'orange sur blanc ne passe pas le contraste (4,5:1) et se lisait comme une alerte. L'ambre reste, mais seulement pour « en attente ».
- Un état ne tient jamais à la couleur seule : « Bloqué » a un cadenas et son texte.

## Typography
- Titres de l'onboarding et des écrans d'accès : serif système (New York), `Theme.title`. Le serif fait le « classique ». Les titres de navigation restent en SF Pro, comme iOS.
- Dans les listes, rien de sur mesure : titres de section, lignes, valeurs, champs et boutons sont ceux d'iOS, en SF Pro. Les durées ont des chiffres de largeur fixe. Pourquoi : Tom veut les composants natifs de l'iPhone au maximum (2026-11-23).
- L'onboarding et le paywall gardent le serif pour leurs titres et leurs durées (`Theme.heading`, `Theme.value`).
- Dynamic Type partout. Une taille fixe passe par `@ScaledMetric`.

## Layout
- Toutes les listes (accueil, limite, sites, Réglages) copient les Réglages d'iOS 26 : `List` en `.insetGrouped` sur le fond système, barre de navigation Liquid Glass d'origine, bleu système pour les liens, interrupteurs verts, une pastille d'icône de 30 pt (`Tile`, `TileLabel`) aux couleurs système au début de chaque ligne. Un sous-écran (Sites bloqués, Réglages) ouvre sur une carte d'en-tête alignée à gauche (`HeaderCard`) : grande icône, titre en grand gras, une ligne grise. Pas de titre dans la barre, comme Apple.
- Les icônes des pastilles sont des Central Icons (round, filled, radius 2, stroke 2), choisies dans `Glyph` (`Theme.swift`). Pourquoi : Tom veut les vrais Réglages de l'iPhone, composants natifs au maximum (2026-11-23).
- Les pastilles : bleu pour une limite et pour ajouter (cadenas rouge système quand elle bloque), indigo pour les sites, gris pour les Réglages et le verrou, orange pour les rappels, violet pour les statistiques, sarcelle pour « Ton avis », brun pour la parenthèse (le laiton de sa lunette), grise quand il n'en reste plus.
- L'accueil : les limites, la ligne « Parenthèse », les sites, puis une ligne « Réglages » qui ouvre leur écran.
- Un écran = un titre et, seulement si c'est indispensable, une ligne courte. Pas d'eyebrow, pas de pied de section qui explique.
- Un seul bouton plein par écran. Sur l'accueil il est fixe en bas.
- Cibles de 44 pt au moins.

## Elevation & Depth
Aucune ombre, aucune bordure. Deux surfaces teintées : la bannière « Assouplissement en attente » et la pastille du hibou dans les Réglages. Seule exception : le jeton de la parenthèse, qui porte une ombre de contact.

## Shapes
Rayon 14 pt, continu, pour le bouton plein, le champ et la bannière. Le cadran est un anneau avec un tiers rempli.

## Components
- `Dial` (`Theme.swift`) : la marque dans l'app. Elle sert à l'accueil. L'icône la reprend sur la montre du hibou.
- `primaryButton()` (`Theme.swift`) : le bouton plein, en verre Liquid Glass teinté de l'accent sur iOS 26 (`.glassProminent`), `PrimaryButtonStyle` avant.
- `GroupRow` (`MainView.swift`) : le nom, une ligne d'état (« Bloqué jusqu'à 04:00 », « Ouvert jusqu'à 12:47 » en gris pendant une parenthèse, « Modification dans 24 h » ou le nombre d'éléments), la durée à droite.
- La parenthèse (`PassToken.swift`, `PassSheet.swift`) : 5 min sur une limite bloquée, puis elle se referme seule. Pourquoi : Tom veut que celui qui paye ne se sente pas totalement bloqué (2026-11-25). Elle arrive au calendrier, pas au mérite : ce n'est ni une récompense ni un achat.
  - L'accueil : une ligne native « Parenthèse », pastille brune au glyphe « ( ) », valeur « 1 sur 2 », « Ouvert jusqu'à 12:47 » ou « Retour le 9 déc. » (pastille grise). Aucun jeton dans la liste. La ligne disparaît quand les blocages sont suspendus.
  - Le jeton (`PassToken`) : le seul objet dessiné sur mesure hors onboarding. Recto : une face d'acier bleui guilloché (`#1F3A8A`, profond, pas cobalt) sous un verre, une lunette en laiton satiné, au centre deux arcs « ( ) ». Verso : un cadran de chronographe de 5 min, 60 traits de laiton dont 5 grands index, sans chiffres, et une aiguille en laiton poli (lame effilée, contrepoids, canon central) avec son ombre. Aucun texte gravé. Une lumière rasante fait accrocher le guillochage. Le stock se lit sur la lunette : deux points-index, allumés selon ce qu'il reste. Identique en clair et en sombre, seule l'ombre change. 168 pt au choix, 208 pt ensuite.
  - Ses états : au repos, les arcs sont fermés. Pendant le sas, ils s'écartent et un filet crème se remplit en 30 s. Ouvert, le jeton montre le verso : l'aiguille part de midi et fait un tour en 5 min, sens horaire, calculée depuis l'heure de fin (juste après un passage en arrière-plan). Le filet s'éteint derrière elle. À la fin, l'aiguille revient à midi et le jeton se referme. Vide, le même jeton est en gris. L'heure et la date sont dans le titre, jamais dans le jeton.
  - La feuille (`PassSheet`) : un seul titre par état, aucun sur-titre, aucune légende, aucun pied de section. Au choix : « Ouvrir une parenthèse », rien dessous, les limites bloquées aujourd'hui par leur seul nom (une seule : déjà choisie), « Me prévenir » (1 min avant, À la fin, Jamais), le bouton plein « Ouvrir 5 min ». Le sas : le nombre de secondes seul, en grand, qui défile (« 18 »), « Annuler ». Un échec d'ouverture remplace le titre : « Pas ouvert. Réessaie. ». Ouvert : « Ouvert jusqu'à 12:47 », « OK ». Vide : « Prochaine le 9 déc. », sans bouton. Un refus devient le titre, sans ligne ni bouton : « Pas entre 22 h et 6 h. », « Déjà utilisée aujourd'hui. », « Rien n'est bloqué. », « Remets l'heure automatique. ».
  - Le mouvement : à l'ouverture, le jeton se retourne et se pose sur le verso ; l'aiguille part avec un petit rebond, comme un chrono qu'on lance, puis avance en continu. Avec Réduire les animations : pas de retournement, l'aiguille est posée au bon angle et avance d'un pas par seconde, sans rebond. VoiceOver lit « reste 3 min 20 s ».
  - Haptique : `.selection` à l'ouverture de la feuille, au choix de la limite et du rappel, impact moyen sur « Ouvrir 5 min », impact léger à 20 s et à 10 s, `.success` à l'ouverture, `.selection` sur « Annuler », `.error` si l'ouverture échoue. Jamais un coup par seconde : ce serait une machine à sous.
  - Refusé : la pièce d'or, la tranche cannelée, un jeton dans la liste, des confettis, un son, le gyroscope.
- `delayedAlert` (`MainView.swift`) : l'explication du délai de 24 h au moment où il s'applique. L'onboarding le dit aussi une fois, avant le choix du temps et du verrou, parce que c'est là qu'il change la décision.
- L'écran de blocage (`ShieldConfigurationExtension.swift`) : fond nuit, le hibou de nuit au cadenas (copié dans l'extension), le nom de l'app, « À demain. », un bouton lume « Fermer ». Ses coins sont dessinés par iOS : on ne les règle pas.
- Le rappel avant la fin : une notification à la moitié du temps (limite de 20 min et plus) et quand il reste 5 min (10 min et plus), une fois par jour chacune. Titre : le nom de la limite. Rien d'autre ne s'affiche : pas de compteur, pas de notification quand rien ne se passe. iOS déclenche les paliers lui-même, l'app ne tourne pas en fond. Deux réglages : « Me prévenir à la moitié » (oui par défaut) et « Me prévenir avant la fin » (Jamais, 5, 10, 15 ou 30 min, 5 par défaut). Les rappels sont « urgents » (Time Sensitive) : ils passent les modes Concentration. L'onboarding les demande sur un écran à lui, après le temps par jour : « Je te préviens avant la fin. », « Me prévenir » ou « Plus tard ». Si les notifications sont refusées, une ligne « Autoriser les notifications » ouvre les Réglages. Elle porte l'icône du hibou.
- Le paywall (`PaywallView.swift`) : après l'onboarding, sans croix. Le hibou de garde, le titre « Tes limites tiennent, pour de bon. », la frise de l'essai (Aujourd'hui, Jour 5, Jour 7) seulement sur l'annuel, deux offres (« 1 an » présélectionné avec la pastille « 7 jours offerts », « À vie »), le bouton plein, le prix facturé dessous, puis « Restaurer · J'ai un code · Conditions · Confidentialité ». Le prix facturé est toujours le plus visible (règle Apple 3.1.2). Haptique : impact léger au choix d'une offre, moyen sur le bouton, `.success` quand l'achat est confirmé. La frise se replie en 0,45 s quand on choisit « À vie ».
- L'onboarding (`OnboardingFlow.swift`) : un seul écran dont le contenu se remplace par un fondu flou, le bouton plein fixe en bas, une barre de progression fine. Le aha vient en deux écrans. D'abord le temps passé sur le téléphone par jour (4 choix), puis ce que ça fait en jours par an, un grand chiffre qui monte avec une vibration. Ensuite la maquette de l'écran de blocage, non interactive : « Quand ton temps est fini, l'app se ferme. » Pourquoi : chercher un bouton « Ignorer » ne parlait qu'à ceux qui ont déjà utilisé les limites d'Apple (Tom, 2026-11-21). Puis une question par écran : ce qui prend le plus de temps (un seul choix, une seule limite), Temps d'écran (une roue et « iOS ouvre sa fenêtre… » tant que la fenêtre d'Apple n'est pas là), les apps (une grande carte « Choisir les apps », puis leurs icônes et leurs noms, « Modifier »), le temps par jour, ou le site, puis les rappels et le verrou. Le début de journée vaut 04:00 et se règle sur l'accueil. La première installation s'applique tout de suite (rien n'existait à assouplir).
- Les Réglages (`SettingsView.swift`) : en tête, la carte avec le hibou sur son crème, « Réglages » et « Time Keeper, version … ». Puis trois groupes sans titre : la journée (remise à zéro, verrou), les rappels, puis « Statistiques anonymes » et « Ton avis ». `TileLabel` fait la pastille : 30 pt, rayon 25 %, icône blanche. Le hibou y est permis : ce n'est pas un écran de tous les jours.
- Les réglages finissent par « Statistiques anonymes » (oui par défaut) et « Ton avis », une feuille : le sujet (Un souci, Une idée, Un mot doux, Autre chose), le message, l'e-mail facultatif, « Envoyer ». `.success` à l'envoi, `.error` si ça échoue.
- La parenthèse ouverte vit aussi sur l'écran verrouillé et dans la Dynamic Island (`TimeKeeperWidgets`) : un sablier lume, le nom de la limite, le temps qui reste. Elle part dès que la parenthèse se referme.
- Le widget « Bloquées » : un cadenas et le nombre de limites bloquées aujourd'hui, rien d'autre.
- L'accueil n'a pas de titre : le nom de l'app n'apporte rien sur son propre écran (Tom, 2026-11-21, confirmé le 2026-11-23).

## Motion
Animations système uniquement. Seule exception : le retournement du jeton de la parenthèse.

## Haptics
- Une règle change (enregistrer, ajouter un site, verrou, annuler un assouplissement) : `.success`.
- Stepper du temps, ouverture d'un écran ou du sélecteur, « Autoriser l'accès » : `.selection`.
- La confirmation de suppression s'ouvre : `.warning`.

## Illustrations
Le hibou de l'icône est la seule illustration. Dans l'app, il apparaît dans l'onboarding (bienvenue, rappels, verrou, fin) et sur l'écran de blocage, jamais sur les écrans de tous les jours : ils restent sobres. Les poses détourées sont dans `Assets.xcassets` (`owl-garde`, `owl-patient`, `owl-cadenas`, `owl-lit`) et viennent de `store/make/owl`.
- Pourquoi : l'onboarding doit faire sentir la valeur et donner de la chaleur, l'outil de tous les jours doit rester un cadran (Tom, 2026-11-21).

### L'icône
- Le sujet : un petit hibou rond, le gardien du temps, qui serre une montre à gousset contre lui. Un seul personnage, centré, sur un fond crème uni (`#F7EBDB`).
- Les couleurs : le plumage en `#1F3A8A`, le visage et le ventre crème, la montre et les pattes ocre, les joues roses.
- Le trait : dessin fait main, contour brun épais et un peu irrégulier, aplats au crayon de couleur avec le grain du papier. Pas de pictogramme plat, pas de dégradé, pas de texte, pas de chiffres sur le cadran.
- Le fichier : `ios/TimeKeeper/Assets.xcassets/AppIcon.appiconset/icon-1024.png`, PNG 1024, RGB opaque, sans coins arrondis.
- Pourquoi un personnage : le cadran blanc sur fond bleu se lisait comme un pictogramme froid, et l'app dit non sans jamais punir. Le hibou veille et garde le temps, il ne gronde pas. Il apporte la chaleur que l'interface, sobre, n'a pas.
- Pourquoi le hibou plutôt qu'un réveil ou un téléphone endormi : à 60 px il garde une silhouette nette en deux couleurs (un rond bleu, un cadran doré), le réveil perd son visage et le téléphone endormi devient une tache ocre qui évoque une app de sommeil.
- Vérifier : réduire l'icône à 60 px sur fond clair et sur fond sombre. On doit encore voir les yeux et le cadran.
- La nuit : `icon-dark.png`, le hibou de nuit sur le fond nuit, le cadran en lume. Teintée : `icon-tinted.png`, en gris, le cadran le plus clair. Les deux viennent de `store/make/icon`.

## Do's and Don'ts
- Rien sur l'écran de blocage ne débloque. Rien ne rallonge une limite. Seule exception : la parenthèse.
- L'écran de blocage a un seul bouton : « Fermer ».
- Montre l'état dans la ligne (« Bloqué jusqu'à 04:00 ») au lieu de l'expliquer sous la liste.
- Pas de sablier, pas d'orange en couleur d'action.
- Pas de rouge ailleurs que sur « Bloqué », une erreur de saisie, une suppression et le refus de Temps d'écran dans l'onboarding (sans cet accès, rien ne bloque).

## Vérifier ce fichier
Lancer avec `-demo` (`-onboarding` pour le parcours d'accueil, `-demo -pass`, `-pass-sas`, `-pass-open` et `-pass-vide` pour la parenthèse), en clair puis en sombre, regarder chaque écran en vraie taille, cacher chaque texte avec le doigt. Chercher `Color.orange`, `.red` et `hourglass` dans `ios/` : il ne doit rien rester.

## Les mots
- Coupe 75 % de ce que tu viens d'écrire. L'écran et l'interface parlent d'eux-mêmes : un titre court, et une ligne seulement si sans elle on se trompe. Pas d'explication de ce qu'on voit, pas de réassurance, pas de pied de section. Pourquoi : Tom (2026-11-29), « souvent tu écris bien trop et c'est inutile ».
Relus par deux relecteurs Fable (copy-cutter et story-reviewer, 2026-11-21). Les mêmes mots partout :
- « parenthèse », jamais « jeton », « joker » ni « pause » dans l'app. « Ouvrir », jamais « débloquer ».
- « limite », jamais « règle ». « Changement prévu le … », jamais « assouplissement » ni « effectif ».
- Une date réelle, jamais « dans 24 h » sur un état qui dure : il devient faux une heure après.
- « Remise à zéro à » pour le début de journée. « Verrouiller la suppression d'apps » pour le verrou.
- « 2 apps · 1 site », jamais « éléments ».
- Une erreur dit quoi faire : « Écris-le comme ça : youtube.com ».
- L'app parle français et anglais (`ios/Shared/Localizable.xcstrings`, phrases Siri dans `AppShortcuts.xcstrings`). Le français est la source. En anglais : « Break » pour la parenthèse, « limit », « Reset at », le tutoiement devient un « you » direct, aussi court. Tout nouveau texte arrive avec sa traduction.
