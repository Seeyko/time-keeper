# Time Keeper

App iOS open source (MIT) qui bloque des apps après un temps d'écran quotidien et des sites dans tous les navigateurs, sans aucun moyen de débloquer sur le moment. Payante sur l'App Store (19,99 €/an avec 7 jours offerts, ou 39,99 € à vie), sans compte, sans serveur. FR. Bundle `com.seeyko.timekeeper`. Dépôt `Seeyko/time-keeper`, destiné à être public.

## Le dépôt

| Dossier | Contenu |
|---|---|
| `ios/` | l'app (SwiftUI, Swift 6, XcodeGen : `cd ios && xcodegen generate -q`). Tests dans `ios/TimeKeeperTests`. |
| `ios/Shared` | règles, moteur et stockage App Group, partagés par l'app et l'extension Monitor |
| `ios/TimeKeeperMonitor` | extension DeviceActivityMonitor : bloque au seuil, débloque au début de la journée |
| `ios/TimeKeeperShieldConfig`, `ios/TimeKeeperShieldAction` | l'écran de blocage, un seul bouton « Fermer » |
| `site/` | le site (FR + EN, Smart App Banner), servi par nginx (`site/Dockerfile`) sur le VPS de Tom avec Dokploy, redéployé à chaque fusion sur `main` |
| `DESIGN.md` | le système de design |

## La règle produit
- **Rien sur l'écran de blocage ne débloque, jamais.** Pas de bouton « ignorer », pas de « +15 min », pas de code. Seule exception : la parenthèse (`Pass.swift`), 5 min sur une limite bloquée, depuis l'app, 1 au départ puis 1 tous les 14 jours, 2 en stock au plus, 1 par jour, jamais entre 22 h et 6 h. Aucun réglage n'en donne plus, elle ne s'achète pas.
- Ce qui rend plus strict s'applique tout de suite. Ce qui assouplit (temps plus long, app retirée, limite supprimée, site débloqué, verrou coupé, heure de début de journée changée) s'applique `Policy.loosenDelay` plus tard (24 h). Le test `RulesTests` le prouve pour chaque cas.
- Modifier une limite ne remet pas le compteur à zéro (`includesPastActivity`).
- **Le blocage ne dépend jamais d'un seul signal d'iOS** (`Engine.arm`, `Watch.swift`). Aucune surveillance ne traverse minuit : iOS y rate les seuils. Le début de journée est à minuit par défaut (choix de Tom, 2026-11-29, comme Opal) ; une autre heure reste possible dans les Réglages. La journée va du début de journée à 23 h 59, la nuit (0 h jusqu'au début de journée, horaire répété sans date : Apple déclenche mal les plannings datés) est surveillée à part avec le temps restant (`Night`). Apple limite une app à 20 surveillances : 2 par limite + la parenthèse, donc `Policy.maxGroups` = 9. Peu d'événements par surveillance (iOS en perd quand il y en a trop). Le détail et chaque scénario de contournement sont dans `docs/blocage.md`. Chaque seuil a des seuils de secours, la surveillance est réarmée chaque jour, à minuit, une session ouverte est coupée 1,5 s pour qu'iOS recompte, seulement quand la journée commence après minuit et que la limite peut tomber avant (`breakSession`). Jamais de coupure quand la journée commence à minuit : l'UX ne se dégrade pas pour contourner iOS. Un blocage tient même si l'horloge avance (`ShieldHold`), et l'accès payé ne s'arrête que sur une preuve d'expiration (`AccessDecision`). Les tests `WatchTests` le prouvent.
- **Le paywall** (`PaywallView`, `Store`) : dur, sans croix, après l'onboarding. Sans achat valide, l'app suspend les blocages (`SharedStorage.suspended`) sans effacer les règles, qui reviennent dès l'achat. Un abonnement résilié reste actif jusqu'à la fin de la période payée : jamais de déblocage sur le moment. L'accès offert passe par des codes d'offre Apple, à usage unique, que Tom donne lui-même.

## Les règles
- **Mac de build partagé** : on code à l'aveugle. Un seul build et un seul simulateur à la fois, à la fin, avec `nice`.
- **Aucun secret dans le dépôt, il est public.** `SECRETS.md` dit où vit chaque clé. Jamais de runner auto-hébergé : une PR d'un fork pourrait exécuter du code sur la machine.
- **Déploiement** : chaque fusion sur `main` envoie un build sur TestFlight (`.github/workflows/ios.yml`, environnement `testflight`, actif quand la variable `TESTFLIGHT_ENABLED` vaut `true`).
- **Confidentialité** : le nom des apps, des catégories, des sites et des limites ne quitte jamais l'iPhone. Seule une analytique anonyme part vers PostHog (UE, IP jetée, identifiant aléatoire, interrupteur « Statistiques anonymes ») : écrans de l'onboarding, paywall, achats, messages « Ton avis » (choix de Tom, 2026-11-21), et depuis le 2026-11-29 les limites en chiffres, les blocages, les rappels, les parenthèses et le temps mesuré par paliers. Détail dans `docs/analytique.md`, à garder d'accord avec `PRIVACY.md`.
- **Une PR par étape**, merge quand la CI est verte. Le code d'un build envoyé au store est sur `main`.
- **Présente chaque travail fini** pour un non-technique : un titre humain, une description courte, des captures, puis le lien (skill `present-work` de tom-playbook).
- **Pas de commentaire dans le code, pas de code mort.**
- **Captures** : lancer l'app avec l'argument `-demo` affiche des données d'exemple sans demander Temps d'écran (le simulateur n'a pas de vraies apps à choisir). `-onboarding` rejoue l'onboarding avec les mêmes données fictives. `-demo -settings` ouvre les Réglages, `-demo -sites` les sites bloqués. `-demo -paywall` montre le paywall, avec les prix du fichier `ios/TimeKeeper.storekit` (France). `-demo -pass` ouvre la feuille de la parenthèse, `-demo -pass-sas` le sas figé à 18 s, `-demo -pass-open` l'état ouvert, aiguille figée à 1 min 40 écoulée, `-demo -pass-vide` le stock à zéro, `-demo -pass-film` joue seul le parcours pour la vidéo (feuille, sas de 6 s, retournement, aiguille qui part).
- **Outils** : le CLI `asc` pour App Store Connect.
- **Icônes** : Central Icons (licence de Tom), listées dans `ios/central-icons.txt`, générées par `python3 ios/ci/central-icons.py` dans `Assets.xcassets/Central/`, ignoré par git. Leur licence interdit de les publier : jamais de SVG commité. Sur le Mac, `CENTRAL_ICONS_DIR` pointe vers les paquets `@central-icons-react` déjà installés de RMP. Sans elles, `Glyph` retombe sur les symboles Apple.

## Charte de design
Voir `DESIGN.md`. Un écran = un titre et, seulement si c'est indispensable, une ligne courte. Tutoiement, phrases de 20 mots au plus. Chaque contrôle a son haptique.
