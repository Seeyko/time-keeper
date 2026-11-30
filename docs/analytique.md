# Analytique (PostHog)

Organisation PostHog « Time Keeper », projet « Time Keeper iOS » (id 362254), hébergé en UE : https://eu.posthog.com/project/362254

Code : `ios/Shared/Telemetry.swift` (file d'attente, envoi), `ios/TimeKeeper/Analytics.swift` (app), `ios/TimeKeeper/Crashes.swift` (plantages et gels). La clé `phc_…` est publique par nature. L'app envoie elle-même chaque événement d'usage. Le SDK PostHog (`posthog-ios`, version fixée dans `ios/project.yml`) ne sert qu'aux plantages : tout le reste (écrans, cycle de vie, feature flags, enquêtes, replay, push, clics) y est coupé.

## Plantages et gels (depuis le 30 novembre 2026)
- **Plantages de l'app** : le SDK PostHog (PLCrashReporter) les garde sur le disque et les envoie au lancement suivant, en `$exception` de niveau `fatal`. Rien n'est capturé quand le débogueur Xcode est branché.
- **Gels** (l'app ne répond plus) : MetricKit les livre au plus une fois par jour. `Crashes.swift` les envoie en `$exception` de type `AppHang`, niveau `warning`, avec `hang_seconds` et la pile du fil bloqué (`binaire + décalage`).
- **Extensions** (Monitor, écran de blocage) : pas de SDK, Apple leur laisse trop peu de mémoire. Leurs plantages restent dans App Store Connect (Xcode, Organizer, Crashes).
- **Interrupteur** : « Statistiques anonymes » coupé, le SDK est mis en opt-out et son identifiant effacé. `-demo`, `-onboarding` et `-paywall` ne démarrent pas le SDK.
- **Réglage PostHog** : « Exception autocapture » doit être actif dans les réglages du projet (Error tracking), sinon le SDK ne s'arme pas.
- **Symboles** : le job TestFlight envoie les dSYM de l'archive avec `posthog-cli` quand le secret `POSTHOG_CLI_API_KEY` existe (clé personnelle, droits « error tracking write » et « organization read »). Sans lui, les piles restent en adresses. Les gels MetricKit ne sont pas symbolisés : `atos -o TimeKeeper.app.dSYM/Contents/Resources/DWARF/TimeKeeper -l 0x100000000 <0x100000000 + décalage>` les lit.
- À vérifier sur un vrai iPhone : forcer un plantage sans débogueur, relancer, l'erreur arrive dans Error tracking.

L'app et l'extension Monitor écrivent dans une file commune de l'App Group (300 événements au plus). L'extension tente l'envoi tout de suite (5 s au plus, après le blocage), l'app renvoie ce qui reste à chaque ouverture. Chaque événement a un `uuid`, PostHog écarte les doublons.

## Ce qui part depuis le 29 novembre 2026
Choix de Tom : les durées des limites, le nombre d'apps, de catégories et de sites, le type de limite, l'heure de début de journée, le verrou, les rappels, les parenthèses, et le temps mesuré sur les apps limitées.

## Ce qui ne part jamais
Le nom des apps, des catégories et des sites, et le nom donné à une limite. iOS ne montre à l'app que des jetons illisibles. Le type de limite vaut `social`, `video` ou `games` quand le nom est celui proposé par l'onboarding, `perso` sinon. Les sites bloqués partent en nombre, jamais en nom.

## Le temps mesuré : ce qu'iOS permet
iOS ne donne jamais à l'app le temps d'écran réel. Seule l'extension de rapport le voit, et Apple lui coupe le réseau et le stockage partagé. On le déduit donc des seuils que l'extension Monitor reçoit :
- avant la limite, des points de passage tous les ~5 % de la limite (5 min au moins), seulement si la journée ne commence pas à minuit (`fine_measure`) ;
- les rappels (moitié, avant la fin) ;
- la limite, puis les seuils de secours à +1, +3, +10, +30, +60 et +120 min.

`used_minutes_min` est donc un minimum : 90 veut dire « au moins 90 min ». Un seuil de secours à +10 min ou plus veut dire que l'app est restée utilisable après le blocage : c'est un bug (`limit_overrun`, `suspect`). Au-delà de +120 min, on ne voit plus rien.

## Les règles
- IP jetée (« Discard client IP data »), pas d'enregistrement de session.
- L'identifiant est un UUID tiré au hasard. Couper « Statistiques anonymes » arrête tout envoi et efface l'identifiant.
- `-demo`, `-onboarding` et `-paywall` n'envoient rien.
- Propriété `canal` sur chaque événement : `debug`, `testflight` ou `app_store`.

## Événements

| Événement | Quand | Propriétés |
|---|---|---|
| `app_opened` | l'app passe au premier plan | |
| `onboarding_step_viewed` | chaque écran de l'onboarding | `step` (jamais la réponse) |
| `onboarding_completed` | fin de l'onboarding | personne : `onboarding_termine` |
| `paywall_viewed` | le paywall s'affiche | `trial_eligible` |
| `paywall_plan_selected` | une offre est touchée | `product_id` |
| `offer_code_opened` | « J'ai un code » | |
| `purchase_started` | le bouton du paywall | `product_id` |
| `trial_started` / `purchase_completed` | achat confirmé | `product_id`, `revenue`, `currency` ; personne : `plan` |
| `purchase_cancelled` / `purchase_pending` / `purchase_failed` / `purchase_unverified` | retour de StoreKit | `product_id`, `error` |
| `purchase_restored` | « Restaurer » | `found` |
| `access_changed` | droit gagné ou perdu (achat, code, expiration) | `access` ; personne : `acces` |
| `$set` | l'autorisation des notifications change | personne : `notifications` |
| `limit_created` / `limit_edited` / `limit_deleted` | une limite est enregistrée | `limit_minutes`, `limit_type`, `apps`, `categories`, `sites_in_limit`, `delayed`, `source` (`app` ou `onboarding`) ; `limit_edited` : `previous_minutes`, `previous_apps`, `previous_categories`, `looser` ; personne : `nb_limites`, `limites_minutes`, `limites_types`, `minutes_limites_total`, `nb_apps_limitees`, `nb_categories_limitees`, `nb_sites_bloques`, `verrou`, `debut_journee` |
| `site_blocked` / `site_unblocked` | sites bloqués ajoutés ou retirés | `added` ou `removed`, `sites_total`, `delayed`, `source` |
| `lock_changed` | verrou | `on`, `delayed`, `source` |
| `day_start_changed` | début de journée | `day_start`, `previous`, `delayed`, `source` |
| `change_cancelled` | « Annuler » sur un assouplissement en attente | |
| `reminder_settings_changed` | réglages des rappels | `at_half`, `minutes_before` ; personne : `rappel_moitie`, `rappel_avant_min` |
| `limit_reminder_sent` | un rappel part (extension) | `kind` (`half`, `before`), `minutes_left`, `limit_minutes`, `limit_type`, `apps`, `categories`, `sites_in_limit`, `night`, `hour` |
| `limit_reached` | première fois du jour qu'une limite bloque (extension) | mêmes propriétés, `used_before` (minutes mesurées avant), `pass_open` ; personne : `deja_bloque` |
| `limit_overrun` | un seuil de secours à +10 min ou plus (extension) : le blocage n'a pas tenu | `overrun_minutes`, `pass_open`, `passes_today`, `shielded`, `night`, `hour` |
| `day_summary` | au début de journée, pour la veille, une fois par limite (extension, ou l'app si l'extension a raté le moment) | `day`, `limit_minutes`, `used_minutes_min`, `reached`, `reached_hour`, `reminders_sent`, `overrun_minutes`, `passes_opened`, `suspect`, `fine_measure`, `suspended`, `limit_type`, `apps`, `categories`, `sites_in_limit` |
| `pass_sheet_viewed` | la feuille de la parenthèse s'ouvre | `availability`, `blocked_limits`, `stock` |
| `pass_airlock_started` / `pass_airlock_cancelled` | le sas de 30 s démarre ou est annulé | `stock` ; `seconds_left` |
| `pass_opened` | une parenthèse s'ouvre | `stock_after`, `hour`, `used_minutes_min`, propriétés de la limite ; personne : `parentheses_stock` |
| `pass_earned` | une parenthèse est gagnée (tous les 14 jours) | `stock` ; personne : `parentheses_stock` |
| `$exception` | plantage (SDK, au lancement suivant) ou gel (MetricKit) | `$exception_list`, `$exception_level` (`fatal` ou `warning`), `hang_seconds` pour un gel, `canal`, `version_app` |
| `survey sent` | « Ton avis » envoyé, même statistiques coupées (identifiant neuf alors) | enquête « Ton avis » |
