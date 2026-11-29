# Le blocage : comment il tient, et où iOS s'arrête

Audit du 2026-11-29, après la nuit où un testeur a fait 1 h de YouTube au-delà de sa limite de 30 min (début de journée à 4 h, TestFlight).

Sources : documentation Apple (DeviceActivity, ManagedSettings, FamilyControls) et forums développeurs Apple. **Doc** = écrit par Apple. **Forum** = rapporté par des développeurs, sans réponse d'Apple. **Supposé** = notre lecture, à vérifier sur un iPhone.

## Ce qu'Apple documente

- Une surveillance démarrée pendant son intervalle commence tout de suite, sinon à la prochaine heure de début (Doc, `DeviceActivitySchedule`).
- `includesPastActivity` compte l'usage de l'intervalle avant le début de la surveillance (Doc, exemple 13 h → 13 h 30).
- L'usage compté est le temps où l'app est au premier plan (Doc, `DeviceActivityEvent`).
- `intervalDidStart` et `intervalDidEnd` ne sont appelés que quand l'iPhone est utilisé (Doc, `DeviceActivityMonitor`).
- `startMonitoring` remplace la surveillance du même nom, et échoue avec trop de surveillances ou des plannings trop serrés (Doc). La limite est de 20 surveillances par app et extensions (forum 710915, cite la doc).
- Avec l'autorisation `.individual`, la personne peut retirer l'accès dans Réglages avec Face ID ou son code, et supprimer l'app (Doc `AuthorizationCenter`, forum 708000). `denyAppRemoval` « n'est pas garanti » en `.individual` (ingénieur Apple, forum 729717).

## Scénarios

| Scénario | Couvert ? | Comment | Niveau de preuve |
|---|---|---|---|
| Surveillance qui traverse minuit (début de journée à 4 h) | Oui | Journée jusqu'à 23 h 59, nuit séparée de 0 h au début de journée (`Night`) | Forum 749006, cas du testeur |
| Session d'app commencée avant minuit, laissée ouverte | Oui | Début de journée à minuit par défaut : le compteur repart à minuit, rien à couper. Avec un début de journée plus tard, à minuit et seulement si la limite peut tomber dans la nuit, blocage posé 1,5 s puis retiré : la session est coupée (`breakSession`) | Récit du testeur. Effet de la coupure : supposé |
| Planning avec jour et date qui déclenche mal | Oui | La nuit est un horaire répété sans date | Forums 726331, 749006 |
| Seuil raté une fois par iOS | Oui | Seuils de secours à +1, +3, +10, +60 min | Forum 737741 |
| iOS perd des événements quand il y en a trop | Oui | Au plus 14 événements par surveillance (`testFewEventsPerActivity`) | Forum 733402 |
| Plus de 20 surveillances | Oui | 9 limites au plus, 2 surveillances chacune + la parenthèse (`Policy.maxGroups`) | Forum 710915 |
| Seuil plus long que l'intervalle | Oui | Événements trop longs retirés (`LimitGroup.fitting`) | Supposé (prudence) |
| Surveillance perdue ou abîmée | Oui | Réarmée à chaque ouverture, une fois par jour, et par l'extension en fin de journée | Doc (`startMonitoring` remplace) |
| Mise à jour de l'app | Oui | Version de l'empreinte changée : tout est réarmé à la première ouverture ou en fin de journée | Code |
| Redémarrage | Oui | Les réglages et surveillances restent. Le jour est retrouvé par la date | Supposé (comportement observé partout) |
| Avancer l'heure pour sauter au lendemain | En partie | Un blocage déjà posé tient jusqu'à la vraie fin de journée (`ShieldHold`, horloge continue). Un compteur pas encore plein repart à zéro : iOS suit l'heure | Code + tests |
| Changer de fuseau | En partie | Même mécanisme. Le jour suit le fuseau du téléphone | Code |
| Abonnement TestFlight arrêté au bout d'une semaine | Oui | Un accès obtenu dans TestFlight ne s'arrête plus | Doc App Store Connect |
| StoreKit qui répond vide un instant | Oui | L'accès ne s'arrête que sur une preuve d'expiration ou de remboursement (`AccessDecision`) | Code + tests |
| Extension tuée pendant la coupure de 1,5 s | Oui | Le blocage resterait posé (sûr). L'app le retire à l'ouverture si la limite n'est pas atteinte | Code |
| Seuils fantômes d'iOS 26 (bloque trop tôt) | Non corrigé | Ça bloque trop tôt, ça ne laisse jamais passer | Forums 809410, 808470, 840907 |
| Notif de mi-parcours absente la nuit | Non | Le mode Sommeil peut la taire. Ce n'est pas le blocage | Supposé |
| Parenthèse qui ne se referme pas | Oui | 4 déclencheurs : seuil de 5 min, alerte de fin, fin d'intervalle, toute autre alerte. Jamais la nuit | Code |
| Assouplir pour contourner | Oui | Tout ce qui assouplit attend 24 h | `RulesTests` |
| Retirer l'accès Temps d'écran dans Réglages | **Non, limite d'iOS** | iOS lève tout, sans prévenir l'app (forum 820796). L'app le voit à la prochaine ouverture | Doc + forums |
| Supprimer et réinstaller Time Keeper | **En partie** | Le verrou (`denyAppRemoval`) l'empêche en général, sans garantie en `.individual` | Forum 729717 |
| Couper Temps d'écran | **Non, limite d'iOS** | Tout s'arrête | Doc |
| Site d'une app limitée ouvert dans un autre navigateur | **Non** | iOS ne compte le temps d'un site que dans Safari. L'app le dit | Mémoire projet, PR #34 |
| Vidéo en image dans l'image après le blocage | Inconnu | À tester sur iPhone | Supposé |

## À vérifier sur un vrai iPhone

1. Limite de 5 min, début de journée réglé à 4 h : YouTube lancé à 23 h 55 et laissé tourner après minuit. Il doit bloquer peu après minuit + le temps restant.
2. Même chose en ouvrant YouTube à 0 h 30 seulement.
3. Avancer l'heure de 6 h une fois bloqué : le blocage doit tenir.
