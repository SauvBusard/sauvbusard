# Application web de bureau : produit et écrans

Mise à jour du 2026-12-23 : plus aucune position n'est floutée (accès sécurisé par la carte d'adhérent LPO). Les mentions résiduelles de mailles floutées dans les maquettes sont historiques ; la source de vérité est `docs/architecture.md` §5.

Contrat de la tâche T39. Le site `web/` (Svelte 5, Vite, TypeScript) devient **l'application de bureau complète** de SauvBusard. L'app Flutter reste Android et iOS (Linux desktop pour la QA) ; elle est aussi publiée sur le web à `https://app-bird.bb-bbb.com` (origine propre, distincte du site), uniquement pour les téléphones Android trop anciens pour le store (usage terrain hors ligne), pas comme produit de bureau. Système de design, budgets et dépendances : `docs/design/web.md`. Contrat technique : `docs/architecture.md` §8.5 et §16, `docs/api/openapi.yaml`. Scénarios : `docs/qa/parcours.md` P16, P17, P32, P34, P35 à P47.

## 1. Pour qui, pour quoi

| Public | Situation | Ce que le bureau doit faire mieux que le téléphone |
|---|---|---|
| Bénévole de terrain, de retour chez lui | clavier, souris, grand écran, carnet papier à côté | relire la saison sur une carte et un tableau en même temps, corriger en série, saisir d'après ses notes, importer ses photos de l'appareil photo, retrouver une marque alaire |
| Coordinateur de secteur | bilan de fin de saison, contacts agriculteurs, export bordereau | fiche de nid complète sur une page (chronologie, poussins, protection), tri et filtres denses sur tous les nids du secteur, transitions en lot, export exact audité |
| Administrateur | une session par jour pour la modération | file des comptes et des signalements au clavier, actions en lot, état du serveur, stockage, corbeille, journaux |
| Membre validé, chercheur de l'association | compte actif | analyser les données (positions exactes, membres vérifiés) : tableau de bord croisé, phénologie, succès de reproduction avec intervalles de confiance, SQL, téléchargements ; sans compte, rien n'est montré des données (décision du propriétaire du 2026-12-22) |

Principes de produit :
1. **Le bureau est un poste de travail, pas un écran de téléphone agrandi** : plusieurs informations visibles à la fois (carte + tableau + fiche), densité réglable, aucune navigation plein écran pour consulter un élément.
2. **Tout état d'écran est dans l'URL** : un lien collé dans un message rouvre exactement la même vue (filtres, tri, colonnes, sélection, emprise de carte, onglet).
3. **Le clavier suffit** pour tout parcours ; la souris accélère (glisser, sélectionner, redimensionner).
4. **Rien n'est perdu** : toute suppression est annulable (corbeille de 90 jours du contrat) et toute modification en ligne a son « Annuler ».
5. **La protection passe avant tout** : la validation des comptes (carte d'adhérent LPO), le journal des téléchargements et la confidentialité des contacts agriculteurs sont appliqués par le serveur ; le client ne montre que ce qu'il reçoit et n'exporte jamais un contact agriculteur.

## 2. Structure du produit

### 2.1 Zones

```
Sans compte                                 Espace de travail (compte actif)               Administration (admin, session 2FA)
/            accueil                         /carte        carte et données                 /admin                 accueil
/analyse/*   analyse (compte actif)          /observations tableau + carte                  /admin/validations     comptes à valider
/sql         atelier SQL (compte actif)      /observations/:id         fiche                /admin/utilisateurs    comptes, fiche
/donnees     téléchargements (compte actif)  /observations/nouvelle    saisie               /admin/inactifs        comptes morts
/regles      règles de la communauté         /observations/serie       saisie en série      /admin/signalements    modération
/confidentialite, /a-propos                  /nids         tableau + carte                  /admin/secteurs        secteurs, coordinateurs
/connexion, /inscription,                    /nids/:id     fiche de nid                     /admin/stockage        stockage
/mot-de-passe-oublie                         /nids/nouveau                                  /admin/etat            état du serveur
                                             /medias       photothèque                      /admin/corbeille       corbeille de tous
                                             /utilisateurs/:id  profil public               /admin/journal         journaux
                                             /corbeille    ma corbeille
                                             /compte/*     mon compte
```

- L'**analyse** (`/analyse/*`), l'**atelier SQL** et les **téléchargements** sont réservés aux comptes actifs (décision du propriétaire du 2026-12-22, `docs/analytics.md` §0) : ils lisent le snapshot dans DuckDB-WASM avec le jeton d'accès de la session (`Authorization: Bearer`), identique pour tous les rôles ; un visiteur ou un compte en attente est envoyé vers la connexion ou l'écran d'attente. Un utilisateur connecté les retrouve dans sa barre latérale ; un coordinateur peut en plus charger dans l'atelier SQL un fichier qu'il a exporté (bordereau exact de son secteur), qui reste dans la mémoire de l'onglet (§7.10).
- L'**espace de travail** lit et écrit l'API en direct (données vivantes, droits appliqués par le serveur).
- L'**administration** est une section de l'espace de travail, chargée à la demande (morceau JS séparé jamais téléchargé par un non-admin), réservée au rôle `admin` en session 2FA.
- Compte `pending`, en délai de suppression, ou dont la politique ou les règles sont à accepter : seuls l'écran bloquant correspondant, `/compte/*` autorisés par le contrat et les pages publiques sont accessibles (§5.4).

### 2.2 Modèle de navigation : barre latérale persistante + barre supérieure + panneau contextuel

Choix : **barre latérale gauche persistante** (232 px, repliable en rail d'icônes de 56 px), **barre supérieure** de 48 px (fil d'Ariane, recherche globale, compte), **panneau de détail à droite** (redimensionnable, 400 à 640 px) qui s'ouvre sur la vue courante au lieu de changer de page.

Pourquoi :
- Douze destinations réparties en trois groupes (Terrain, Analyse, Administration) : une barre supérieure ne les tient pas sans menus déroulants, qui cachent la structure. Une barre latérale montre toute l'application d'un coup d'œil et accueille les compteurs (comptes en attente, signalements ouverts, corbeille).
- La carte a besoin de largeur : le rail de 56 px libère 176 px quand on travaille sur la carte ; l'état replié est mémorisé.
- Le panneau contextuel garde le contexte (filtres, défilement du tableau, emprise de la carte) pendant qu'on consulte ou corrige une fiche, ce qu'une navigation plein écran (modèle téléphone) détruit.
- La page d'accueil publique `/` est la seule sans barre latérale (vitrine plein largeur) ; toutes les autres pages, publiques comprises, partagent la même coquille, ce qui évite deux sites différents.

Groupes de la barre latérale (dans cet ordre) : **Terrain** (Carte, Observations, Nids, Photothèque), **Analyse** (Tableau de bord, Phénologie, Reproduction, Effort, Comparaison, Marques, Atelier SQL, Données), **Administration** (admins seulement : Accueil, Validations `N`, Signalements `N`, Utilisateurs, Inactifs, Secteurs, Stockage, État, Corbeille, Journal), puis en pied : Corbeille (la mienne), Aide et raccourcis, thème. Un visiteur voit seulement Règles, À propos et « Se connecter ».

### 2.3 Fil d'Ariane et titres

Le fil d'Ariane remplace le bouton retour du téléphone : `Terrain › Nids › 26CP54528A › Visite du 12/06/2026`. Chaque segment est un lien qui conserve les filtres de la liste d'origine (l'URL de la liste est gardée dans `history.state.from`). Le titre du document suit le même ordre inversé (`26CP54528A · Nids · SauvBusard`).

### 2.4 Recherche globale et palette de commandes

`Ctrl+K` (`⌘K` sur macOS) ou clic sur le champ de la barre supérieure ouvre la palette (W20) :
- **Aller à** : toutes les destinations accessibles au rôle.
- **Actions** du contexte : Nouvelle observation, Nouveau nid, Importer des photos, Exporter la vue en CSV, Copier le lien de la vue, Basculer le thème, Afficher les raccourcis.
- **Résultats** (dès 2 caractères, anti-rebond 200 ms) : `GET /search` (marque alaire, bague, code national, code local, lieu-dit, pseudonyme, secteur, préfixe d'identifiant de 8 caractères). Le serveur n'interroge les champs localisants (code national, code local, lieu-dit, commune) que sur les nids dont l'appelant a l'accès exact ; il ne révèle donc rien qu'une fiche n'aurait pas montré.
- **Vues enregistrées** et **Récents** (10 derniers éléments ouverts, stockage local `sb.u.recent`, effacé à la déconnexion).
- Navigation `↑ ↓`, `Entrée` ouvre, `Ctrl+Entrée` ouvre dans le panneau sans quitter la vue, `Échap` ferme. Recherche floue écrite à la main (sous-chaîne + initiales), pas de dépendance.

### 2.5 Raccourcis clavier

Affichés par `?` (dialogue « Raccourcis ») et dans les infobulles. Les raccourcis à une touche ne sont actifs que si le focus n'est pas dans un champ de saisie, et se désactivent dans Compte > Préférences (WCAG 2.1.4).

| Raccourci | Effet | Où |
|---|---|---|
| `Ctrl+K` / `⌘K` | palette de commandes | partout |
| `?` | aide des raccourcis | partout |
| `g` puis `c` / `o` / `n` / `m` / `a` / `s` / `d` | aller à Carte / Observations / Nids / Photothèque / Analyse / SQL / Données | partout |
| `g` puis `v` / `r` (admin) | Validations / Signalements | partout |
| `/` | focus sur le filtre texte de la vue | listes, carte |
| `[` | replier ou déplier la barre latérale | partout |
| `j` / `k` ou `↓` / `↑` | ligne suivante / précédente | tableaux |
| `Entrée` | ouvrir la ligne dans le panneau | tableaux |
| `Maj+Entrée` | ouvrir la fiche pleine page | tableaux |
| `x` ou `Espace` | cocher la ligne | tableaux |
| `Maj+clic`, `Maj+↓` | étendre la sélection | tableaux |
| `Ctrl+A` | tout sélectionner (lignes filtrées) | tableaux |
| `Échap` | fermer panneau / dialogue / vider la sélection (dans cet ordre) | partout |
| `,` / `.` | élément précédent / suivant dans le panneau | panneau |
| `e` | modifier | panneau, fiche |
| `Suppr` | mettre à la corbeille (confirmation) | panneau, sélection |
| `Ctrl+Z` | annuler la dernière modification ou suppression | espace de travail |
| `n` | nouvelle observation (Observations, Carte) ou nouveau nid (Nids) | listes |
| `f` | cadrer la carte sur la sélection (ou sur les résultats) | carte |
| `m` / `t` | carte seule / tableau seul (retour à la vue partagée au second appui) | carte, listes |
| `Ctrl+Entrée` | enregistrer le formulaire / exécuter la requête SQL | formulaires, SQL |
| `Ctrl+Maj+Entrée` | enregistrer et nouvelle / exécuter la sélection SQL | formulaires, SQL |
| `←` / `→`, `Espace`, `f`, `Échap` | média précédent / suivant, lecture vidéo, plein écran, fermer | visionneuse |
| `a` / `r` / `j` / `k` | valider / refuser / suivant / précédent | admin Validations |
| `d` / `t` / `s` | sans suite / corbeille / suspendre (puis confirmation) | admin Signalements |

### 2.6 Schéma d'URL

Règles :
- Chemins en français, paramètres courts en français ; valeurs = codes du contrat (`pygargus`, `protected`).
- Les valeurs par défaut sont omises : l'URL canonique est la plus courte. Ordre des paramètres fixe (tri alphabétique) pour que deux URL de la même vue soient égales (comparaison des vues enregistrées).
- Listes séparées par des virgules ; dates `YYYY-MM-DD` ; emprise `lon,lat,zoom` à 4 décimales et zoom à 1 décimale.
- Changement discret (filtre, tri, colonnes, onglet, ouverture d'une fiche) : `history.pushState`, coalescé sur 600 ms pour que « Précédent » annule un geste et non une frappe. Changement continu (déplacement de carte, glisser du séparateur, défilement) : `history.replaceState`.
- Paramètre inconnu ou invalide : ignoré, retiré de l'URL, aucune erreur.
- Longueur maximale visée : 2 000 caractères ; au-delà (sélection de plus de 50 éléments), la sélection n'est pas mise dans l'URL et un bandeau le dit.

| Paramètre | Valeurs | Vues |
|---|---|---|
| `esp` | codes d'espèces | carte, listes, photothèque, analyse |
| `du`, `au` | dates | carte, observations, photothèque |
| `annee` | saison | nids, analyse |
| `statut` | codes de statut de nid | nids, carte |
| `indice` | `3` = indice ≥ 3 ; `0` = hors reproduction seulement | observations, carte |
| `dep`, `reg`, `secteur` | code département, code région, id de secteur | toutes |
| `culture`, `protection`, `accord` | codes | nids |
| `marque` | marque alaire ou bague | observations, nids |
| `auteur`, `mes` | id d'utilisateur, `1` = mes données | listes, photothèque |
| `medias` | `1` = avec photo ou vidéo | observations |
| `q` | texte libre (filtre de la vue) | listes, admin |
| `tri` | colonne, `-` pour décroissant (`-date`) | tableaux |
| `cols` | colonnes visibles, dans l'ordre | tableaux |
| `sel` | ids sélectionnés (préfixe `o:` observation, `n:` nid) | carte, listes |
| `fiche` | id ouvert dans le panneau | carte, listes, photothèque |
| `vue` | `lon,lat,zoom` | carte, listes |
| `fond` | `plan` (défaut), `ortho` | carte |
| `couches` | parmi `obs`, `nids`, `secteurs`, `mailles`, `densite` | carte |
| `partage` | rapport carte/tableau 0,2 à 0,8 ; `carte`, `tableau` | carte, listes |
| `onglet` | onglet d'une fiche (`chronologie`, `poussins`, `medias`, `protection`, `historique`) | fiches |
| `media` | id du média ouvert dans la visionneuse | fiches, photothèque |
| `x` | dimension filtrée par un clic sur un graphe (`semaine:20-26`, `culture:BLE`) | analyse |
| `comparer` | `1` = superposer les années | analyse |
| `#q=` | requête SQL encodée (base64url, contrat existant) | SQL |

Exemples :
- `/nids?annee=2026&secteur=…&statut=marked,protected&tri=-maj&fiche=…&onglet=poussins`
- `/carte?couches=obs,nids,secteurs&esp=pygargus&du=2026-05-01&au=2026-05-31&vue=5.8900,48.6800,11.5&sel=o:…,o:…`
- `/analyse/reproduction?annee=2026&dep=54&x=culture:BLE`

## 3. Coquille et comportement par largeur

| Largeur | Barre latérale | Carte + tableau | Panneau de détail | Remarque |
|---|---|---|---|---|
| ≥ 1440 px (cible) | dépliée 232 px | côte à côte, séparateur glissable | colonne à droite, 480 px par défaut | trois zones visibles |
| 1280 à 1439 | dépliée | côte à côte | colonne de 420 px | |
| 1024 à 1279 | rail 56 px (dépliable en surimpression) | empilés : bascule « Carte | Tableau | Les deux (haut/bas) » | tiroir en surimpression au-dessus du tableau, 400 px | toutes les fonctions restent |
| 768 à 1023 (tablette) | rail | une seule zone à la fois | plein écran avec « Fermer » | utilisable, non optimisé |
| < 768 (téléphone) | menu « ☰ » | repli minimal (§3.1) | pleine page | les apps natives servent le terrain |

### 3.1 Repli téléphone

Un bandeau permanent : « Pour le terrain, utilisez l'application mobile » avec les liens des stores. Restent pleinement utilisables en une colonne : connexion (2FA comprise), pages publiques (accueil, règles, confidentialité, à propos, tuiles de l'analyse), et, parce que le bandeau d'administration de l'app mobile y mène, **l'accueil admin, la file des validations et la file des signalements** (décisions comprises). Toute autre page affiche « Écran trop étroit : cette vue est faite pour un ordinateur » avec « Continuer quand même » (rendu bureau, défilement horizontal).

## 4. Données vivantes, fraîcheur, mode hors ligne

### 4.1 En ligne seulement

Décision : **l'application de bureau fonctionne en ligne seulement**. Pas de service worker, pas d'outbox, pas de base locale. La saisie de terrain hors réseau reste le rôle des apps mobiles. Raisons : un poste de bureau est connecté ; une outbox dans le navigateur doublerait le moteur de synchro, ses conflits et ses tests ; un service worker compliquerait la CSP, les mises à jour et l'invalidation du cache des données sensibles.

Réseau coupé : bandeau « Hors ligne : les modifications sont désactivées » ; les données déjà affichées restent consultables ; boutons d'écriture désactivés ; une écriture en cours qui échoue est annulée côté interface avec un message (rien n'est mis en file). Retour du réseau : rechargement des requêtes visibles.

### 4.2 Cache et fraîcheur

- Petit cache de requêtes écrit dans le dépôt (`web/src/lib/data/`, pas de dépendance) : clé = route + paramètres canoniques ; donnée fraîche 30 s ; au-delà, affichée puis revalidée en arrière-plan (stale-while-revalidate) ; revalidation au retour sur l'onglet (`visibilitychange`) et après toute écriture touchant la même collection. **Jamais d'interrogation périodique** (cohérent avec la règle du projet).
- Les compteurs de la barre latérale (validations, signalements, corbeille) viennent de `GET /me` (`pending_approvals`, `open_reports`), relu au chargement, au retour sur l'onglet et après une décision.
- Date des données affichée partout où elle compte : « Données du 21/12/2026 » (snapshot, analyse), « Mis à jour il y a 2 min » (listes, au survol : heure exacte).
- Le cache est en mémoire de l'onglet seulement ; il est vidé à la déconnexion et au changement de compte.

### 4.3 Mises à jour optimistes et annulation

| Action | Optimiste | En cas d'échec | Annuler |
|---|---|---|---|
| Modification en ligne d'une cellule | oui, cellule marquée « en cours » | valeur restaurée, cellule en erreur avec le message du serveur | `Ctrl+Z` ou « Annuler » du toast (10 s) : opération inverse avec `if_match` sur la nouvelle version |
| Suppression (une ou en lot) | oui, lignes retirées | lignes restaurées, toast d'erreur par élément | « Annuler » : `restore` en lot |
| Transition de statut de nid | non (le serveur calcule l'historique) | message `invalid_transition` | transition inverse si le graphe le permet, sinon par un coordinateur |
| Vote, recommandation, masquage | oui | état restauré | second clic |
| Décision d'administration | non (confirmation, puis attente) | message | selon l'action (réactiver, restaurer) |

Concurrence : chaque écriture envoie la version lue (`If-Match` ou `if_match` de `/batch`, égale à `updated_at`). Si un téléphone a modifié l'élément entre-temps, le serveur répond `412 stale` avec la version courante ; l'interface affiche un dialogue de fusion simple : « Cette fiche a été modifiée sur un autre appareil à 10:12 par obs_alice », tableau champ par champ (ma valeur, valeur actuelle), « Garder la mienne » (réécrit avec la nouvelle version) ou « Prendre l'actuelle ». Jamais d'écrasement silencieux (contrairement à la synchro mobile en dernière écriture gagnante, voulue hors ligne).

## 5. Session dans le navigateur

Contrat exact : `docs/architecture.md` §8.5. Résumé des décisions :

### 5.1 Un seul modèle pour tous

Tout utilisateur du site se connecte avec `session: "web"` : jeton d'accès (15 min) **en mémoire de l'onglet seulement**, jeton de rafraîchissement dans le cookie `sb_refresh` (`HttpOnly; Secure; SameSite=Strict; Path=/api/v1/auth`). Rien dans `localStorage` ni `sessionStorage` qui permette d'agir au nom de l'utilisateur. L'ancienne app Flutter web de bureau et son jeton en `localStorage` disparaissent ; la version `app-bird.bb-bbb.com` pour vieux téléphones est la même app que sur mobile, sur une origine séparée de celle du site, et n'est pas concernée par cette règle de bureau.

### 5.2 Durées

| Paramètre | Valeur | Pourquoi |
|---|---|---|
| Durée absolue (`WEB_SESSION_TTL_H`) | 24 h pour tous les rôles, sans coupure d'inactivité | décision du propriétaire du 2026-12-21 ; un poste partagé d'association ne reste pas ouvert indéfiniment |
| Jeton d'accès | 15 min (`ACCESS_TOKEN_TTL_S`) | inchangé |
| « Rester connecté » | case à la connexion (`remember: true`) : 30 jours glissants (`WEB_SESSION_REMEMBER_DAYS`) | décision du propriétaire du 2026-12-21 ; les actions d'administration exigent toujours une session 2FA |

### 5.3 Plusieurs onglets

- Le rafraîchissement fait tourner le cookie : deux onglets qui rafraîchissent en même temps présenteraient un jeton déjà révoqué et le serveur révoquerait toute la famille (vol présumé). Les rafraîchissements sont donc **sérialisés entre onglets par l'API Web Locks** (`navigator.locks.request('sb-refresh', …)`) : l'onglet qui obtient le verrou rafraîchit ; les autres attendent puis rafraîchissent avec le nouveau cookie.
- Rafraîchissement proactif à 80 % de `expires_in`, et réactif une seule fois sur `401 token_expired` avant de rejouer la requête.
- Déconnexion, changement de compte, révocation : diffusés par `BroadcastChannel('sb-session')` ; tous les onglets vident leur mémoire et affichent la connexion.

### 5.4 Double authentification et états du compte

- Connexion en deux temps (mot de passe, puis code TOTP ou code de secours) pour tout compte qui a activé la 2FA ; un admin sans 2FA peut l'activer depuis `/compte/securite` (QR code dessiné localement) ; l'activation marque la session courante `mfa` (contrat). La section Administration montre, sans session `mfa`, un écran « Double authentification requise » avec le lien d'activation ou de reconnexion.
- 2FA facultative pour les autres rôles, recommandée aux coordinateurs par un bandeau discret dans Compte.
- `consent_required`, `terms_required` : écran bloquant (accepter ou se déconnecter). `pending` : écran d'attente (pas de saisie, contrairement au téléphone qui garde une outbox) avec profil, sécurité, export, suppression. `deletion_due_at` : écran « Suppression prévue le … » (annuler ou effacer immédiatement). `rejected`, `suspended` : message de refus à la connexion.

### 5.5 Sans compte

Accueil (sans chiffres ni carte), règles, confidentialité, à propos, inscription, connexion, récupération. Analyse, atelier SQL, téléchargements et dictionnaire exigent un compte actif (décision du propriétaire du 2026-12-22). L'inscription est possible sur le web (codes de secours affichés une fois, puis écran d'attente).

### 5.6 CSRF et XSS

Inchangé et étendu à tous : seules `/auth/refresh` et `/auth/logout` lisent le cookie, avec `X-Requested-With: sauvbusard` et une `Origin` de `CORS_ORIGINS` ; toutes les autres routes exigent le jeton `Bearer`. Aucune donnée de l'API rendue en HTML brut (`{@html}` interdit sur une donnée serveur, règle vérifiée par un test qui cherche `{@html` dans `web/src`). CSP du conteneur web : `docs/architecture.md` §8.5.

## 6. Parité avec l'app mobile

| Fonction de l'app | Web | Forme sur le bureau, ou raison |
|---|---|---|
| Inscription, codes de secours, consentement, règles | disponible | mêmes écrans, mise en page large |
| Connexion, 2FA, code de secours, mot de passe oublié | disponible | |
| Écran d'attente de validation | adapté | sans saisie locale (pas d'outbox sur le web) |
| Suppression programmée, effacement immédiat | disponible | Compte > Mes données |
| Saisie d'observation, position GPS | adapté | position par clic sur la carte, saisie ou collage de coordonnées (décimal, DMS, « 48.68, 5.89 »), ou reprise d'une observation existante ; « Ma position » du navigateur sert seulement à centrer la carte ; date et heure obligatoires, sans défaut « maintenant » trompeur (défaut : aujourd'hui, heure vide à remplir) |
| Ajuster le point sur la carte | disponible | marqueur déplaçable, coordonnées éditables |
| Valeurs par défaut, derniers choix | adapté | mémorisés dans le navigateur (`sb.u.last_choices`) |
| Indication de sensibilité | disponible | |
| Photo appareil photo | non | pas de caméra au bureau : import de fichiers |
| Photo galerie, retouche (rotation, recadrage, luminosité) | adapté | glisser-déposer de fichiers JPEG, PNG, WebP (HEIC si le navigateur le décode), éditeur au clavier et à la souris, encodage jpegli WebAssembly |
| Alerte de flou | adapté | même règle (variance du laplacien sur 512 px) dans le worker d'encodage |
| Vidéo caméra | non | pas de caméra au bureau |
| Vidéo galerie, découpe 30 s | adapté | import de fichier, découpe à la souris, transcodage WebCodecs (Mediabunny) ; sinon « Ajout de vidéo disponible dans l'app mobile ou sur un navigateur récent » |
| Hors ligne, outbox, badge de synchro, conflits LWW | non | en ligne seulement (§4.1) ; conflits gérés par `If-Match` (§4.3) |
| Mes saisies | adapté | filtre `mes=1` de Observations et Nids |
| Détail, modification, suppression, annulation | adapté | panneau, modification en ligne, suppression en lot, « Annuler » |
| Votes, éligibilité | disponible | panneau d'observation |
| Doublons possibles | disponible | panneau d'observation, lien vers les doublons sur la carte |
| Carte : couches, légende, filtres, fonds, secteurs, mailles | adapté | carte + tableau synchronisés, densité, sélection multiple |
| Ma position | adapté | centrer seulement (géolocalisation du navigateur, permission demandée au clic) |
| Rejoindre (distance, cap, navigation externe) | adapté | « Itinéraire » ouvre openstreetmap.org/directions dans un nouvel onglet, « Copier les coordonnées » (3 formats), « Envoyer au téléphone » : QR code `geo:lat,lon` à scanner ; mêmes conditions que l'app (accès exact ou observation non sensible) |
| Cache hors ligne de la carte et des stats | non | en ligne seulement |
| Fiche de nid, transitions, action conseillée, visites, poussins, âge, avertissements, historique | adapté | fiche pleine page avec chronologie, tableau des poussins, transitions en lot pour les coordinateurs |
| Contact agriculteur | disponible | mêmes droits ; jamais dans un export CSV du tableau |
| Profil public, réputation, recommandation | disponible | |
| Signaler, masquer, Mes signalements, Utilisateurs masqués | disponible | menus « … » du panneau, de la visionneuse et du profil ; Compte > Signalements, Compte > Utilisateurs masqués |
| Statistiques (tuiles, six graphes), export PNG et CSV | adapté | Analyse, plus riche (croisement, comparaison, intervalles), sur le snapshot ouvert |
| Thème clair, sombre | disponible | plus « Système » |
| Mode plein soleil | non | fonction de terrain |
| Taille de texte | adapté | zoom du navigateur pris en charge jusqu'à 200 % ; densité des tableaux réglable |
| Export RGPD, suppression du compte | disponible | Compte > Mes données |
| Sécurité (2FA, codes, journal) | disponible | Compte > Sécurité |
| Corbeille | disponible | `/corbeille`, restauration et purge en lot |
| Journal d'accès (admin) | adapté | Administration > Journal |
| Bandeaux admin (comptes en attente, signalements) | adapté | compteurs de la barre latérale |
| Tableau de bord d'administration | disponible | uniquement sur le web |
| À propos, contact publié, logo partenaire | disponible | `/a-propos` |
| Saisie en série (tableur) | web seulement | §7.5 |
| Atelier SQL, téléchargements, dictionnaire | web seulement | |
| Vues enregistrées, liens partageables | web seulement | |

## 7. Écrans

Maquettes ASCII à 1440 px de large (1 caractère ≈ 12 px). `▣` case cochée, `□` non cochée, `▾` menu, `⋯` menu d'actions, `◂ ▸` navigation, `║` séparateur glissable. Libellés exacts en français dans l'interface ; les `data-testid` sont ceux de `docs/qa/parcours.md`.

### 7.1 W1 Coquille

```
┌──────────────────────┬──────────────────────────────────────────────────────────────────────────────────────────────┐
│ ◉ SauvBusard      [«]│ Terrain › Nids › 26CP54528A                 [ Rechercher ou commande…  Ctrl K ]  ◐  obs_chloe ▾│
├──────────────────────┼──────────────────────────────────────────────────────────────────────────────────────────────┤
│ TERRAIN              │                                                                                              │
│  ◎ Carte             │                                                                                              │
│  ● Observations      │                                  zone de contenu                                             │
│  ◆ Nids              │                                                                                              │
│  ▦ Photothèque       │                                                                                              │
│ ANALYSE              │                                                                                              │
│  ▤ Tableau de bord   │                                                                                              │
│  ∿ Phénologie        │                                                                                              │
│  ✓ Reproduction      │                                                                                              │
│  ⌁ Effort            │                                                                                              │
│  ⇄ Comparaison       │                                                                                              │
│  ⌗ Marques           │                                                                                              │
│  ⌨ Atelier SQL       │                                                                                              │
│  ⇩ Données           │                                                                                              │
│ ADMINISTRATION       │                                                                                              │
│  ⌂ Accueil           │                                                                                              │
│  ☑ Validations    3  │                                                                                              │
│  ⚑ Signalements   5  │                                                                                              │
│  … (6 autres)        │                                                                                              │
│──────────────────────│                                                                                              │
│  ⌫ Ma corbeille   2  │                                                                                              │
│  ? Raccourcis        │                                                                                              │
└──────────────────────┴──────────────────────────────────────────────────────────────────────────────────────────────┘
```
- Compteurs en pastille or (`--accent`) avec texte encre ; plus de 99 : « 99+ ». L'élément actif a une barre verte de 3 px à gauche et un fond `--surface-selected`.
- Menu du compte : profil, sécurité, préférences (thème, densité, raccourcis à une touche), aide, se déconnecter.
- Lien d'évitement « Aller au contenu » en premier élément focalisable.
- 1024 px : rail de 56 px, libellés en infobulle, groupes séparés par un filet.

### 7.2 W2 Accueil public `/`

```
┌────────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ ◉ SauvBusard            Règles   À propos                                                       [Se connecter]   │
├────────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│                                                                                                                    │
│  Protéger les nids de busards                                ┌───────────────────────────────────────────────────┐ │
│  dans les cultures                                           │                                                   │ │
│                                                              │   carte des nids de la saison,                  │ │
│  Bénévoles et coordinateurs de LPO Meurthe-et-Moselle,       │   choroplèthe par département (snapshot)          │ │
│  Meuse, Vosges suivent les busards et protègent leurs nids   │                                                   │ │
│  avant la moisson.                                           └───────────────────────────────────────────────────┘ │
│                                                                                                                    │
│  [ Explorer les données ]  [ Ouvrir l'espace de travail ]    Saison 2026 · données du 21/12/2026                   │
│                                                                                                                    │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐                                                   │
│  │ 412         │ │ 63          │ │ 41          │ │ 118         │   Application mobile : Android · iOS              │
│  │ observations│ │ nids suivis │ │ nids réussis│ │ jeunes envol│   (liens stores, Obtainium, SideStore)            │
│  └─────────────┘ └─────────────┘ └─────────────┘ └─────────────┘                                                   │
│────────────────────────────────────────────────────────────────────────────────────────────────────────────────────│
│ Données réservées aux membres · code MIT · [logo partenaire]  Responsable : <DATA_CONTROLLER> · Contact : <SUPPORT_CONTACT> │
└────────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```
- Décision du propriétaire du 2026-12-22 : sans compte, ni chiffres ni carte (le snapshot exige un compte actif) ; la maquette ci-dessus garde leur place pour un compte connecté. Responsable et contact depuis `/legal.json` (relais de `GET /reference`), jamais en dur.
- Un utilisateur connecté qui ouvre `/` est redirigé vers sa dernière vue de l'espace de travail (par défaut `/carte`).
- 1024 px : la carte passe sous le texte.

### 7.3 W3 Espace carte `/carte`, `/observations`, `/nids`

Le même composant sert les trois routes : `/carte` affiche les deux couches et un tableau à onglets (Observations | Nids), `/observations` et `/nids` fixent l'entité et ouvrent le tableau à 60 %.

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Terrain › Nids                                                       [ Rechercher…  Ctrl K ]   ◐  obs_chloe ▾ │
│      ├───────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│  ◎   │ Saison [2026▾] Espèce [Cendré ×][+] Statut [Jalonné ×][Protégé ×][+] Secteur [Nord▾] [Filtre texte /    ] ⋯ │
│  ●   │ 63 nids · 2 sélectionnés  [Transition ▾] [Exporter CSV] [Corbeille]          Vue : [Nids à protéger ▾] [☆]   │
│  ◆   ├───────────────────────────────────────────╥───────────────────────────────────────────┬───────────────────────┤
│  ▦   │                                           ║ □ Code ▲     Esp. Statut     Culture  MAJ │ 26CP54528A  ⋯   ✕     │
│      │      carte MapLibre                       ║ ▣ 26CP54528A BC   ● Protégé  BLE   12/06 │ Busard cendré · NID   │
│  ▤   │   ◆ nids (couleur = statut)               ║ ▣ 26CP54528B BC   ● Jalonné  ORH   11/06 │ ● Protégé             │
│  ∿   │   ● observations (couleur = espèce)       ║ □ 26CC55012A BSM  ○ Localisé COL   10/06 │ Contrôler réguliè-    │
│  ✓   │   ▨ nids de la saison                     ║ □ —          BC   ◌ Supposé  —     09/06 │ rement                │
│  ⌁   │   ┄ secteurs                              ║ □ 26CP88160A BC   ✓ Envol    BLE   08/06 │ [Jeunes à l'envol]    │
│  ⇄   │                                           ║   … 58 autres (défilement virtuel)       │ [Protégé en échec]    │
│  ⌗   │  [+][−] [⌖ Ma position] [▢ Cadrer f]      ║                                           │───────────────────────│
│  ⌨   │  Fond [Plan|Ortho]  Couches ▾  Légende ▾  ║                                           │ Lieu-dit Le Grand Ch. │
│  ⇩   │  © OpenFreeMap © OSM © IGN       1 km ├─┤ ║ Colonnes ▾  Densité ▾       63 lignes     │ Contact agriculteur … │
│      │                                           ║                                           │ [Ouvrir la fiche ⇧⏎]  │
└──────┴───────────────────────────────────────────╨───────────────────────────────────────────┴───────────────────────┘
```

Comportement :
- **Séparateur** carte/tableau glissable (souris, ou `←/→` quand il a le focus, pas de 5 %), double-clic = 50/50 ; `m` et `t` agrandissent une zone. Valeur dans `partage`.
- **Synchronisation** : survol d'une ligne = halo du point sur la carte ; survol d'un point = ligne surlignée et amenée dans la zone visible si elle est hors écran (sans voler le focus) ; clic sur un point = sélection de la ligne et ouverture du panneau ; `Ctrl+clic` = ajout à la sélection ; rectangle de sélection sur la carte avec `Maj+glisser`. « Filtrer à l'emprise » (case dans le menu Couches) restreint le tableau à ce que montre la carte.
- **Sélection multiple** : seulement par les cases à cocher (ouvrir une ligne ou un point ne la coche pas : la ligne ouverte est « active », sans armer la barre d'actions), `Maj+clic` pour une plage ; la barre d'actions apparaît au-dessus du tableau avec les seules actions permises sur **toute** la sélection (sinon grisées avec la raison en infobulle : « 2 éléments ne vous appartiennent pas »). Actions : Exporter CSV (toujours), Mettre à la corbeille (auteur, admin ; coordinateur pour les nids de son secteur), Transition (nids, si une transition commune est permise), Modifier un champ (§7.4), Restaurer (corbeille).
- **Carte** : points WebGL (couche `circle`), regroupement sous le zoom 9 au-delà de 2 000 points, nids en carré arrondi, observations en disque, contour blanc 1,5 px (encre sur l'orthophoto) ; sélection : anneau or de 3 px  ; couche densité (MapLibre `heatmap`) au choix ; secteurs en contour pointillé avec nom. Popup uniquement au survol clavier ou souris ; aucune fiche dans une popup (le panneau s'en charge).
- **Panneau** : W5. Fermer par `✕` ou `Échap` ; `,` et `.` passent à l'élément précédent et suivant **dans l'ordre du tableau**.
- **Vide** : « Aucun nid ne correspond aux filtres » + « Effacer les filtres ». **Chargement** : squelettes de lignes, carte grisée. **Erreur** : bandeau avec « Réessayer ».
- **1024 px** : rail ; carte et tableau empilés avec une bascule à trois positions (`partage=carte|tableau|0.5`) ; panneau en tiroir au-dessus du tableau.

### 7.4 W4 Tableau dense (composant commun)

```
┌──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ □  Date ▼         Espèce        Sexe      Indice  Marque  Effectif  Dép.  Auteur      Score  Médias  ⋯          │
├──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ □  14/06 09:32    ● B. cendré   Mâle      5 ▨     R12     3         54    obs_alice   0,62   ▦ 2 ▶ 1             │
│ □  14/06 08:10    ● B. St-Martin Femelle  2       —       1         54    obs_bruno   0,00   —                   │
│ ▣  13/06 18:45    ● B. cendré   Couple    6 ▨     —       2         55    Utilisateur masqué  —                  │
│ □  13/06 17:02  ┌──────────────────┐      1       —       1         88    obs_alice   0,41   ▦ 1                 │
│                 │ Espèce           │                                                                             │
│                 │ ● Busard cendré  │  ← édition en ligne : liste filtrable au clavier, Entrée valide, Échap      │
│                 │ ● B. Saint-Martin│    annule, Tab passe à la cellule suivante                                  │
│                 └──────────────────┘                                                                             │
└──────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
 Colonnes ▾ : ▣ Date ▣ Espèce ▣ Sexe ▣ Indice □ Comportement (libellé) ▣ Marque □ Bague ▣ Effectif □ Mélanique
              ▣ Dép. □ Secteur ▣ Auteur ▣ Score □ Votes □ Précision ▣ Médias □ Notes □ Créée □ Modifiée  [Réinitialiser]
```
- **Rendu** : en-tête collant, première colonne (case) collante, lignes de hauteur fixe selon la densité (28, 32 ou 40 px), défilement virtuel au-delà de 200 lignes (fenêtre visible + 10 lignes de marge, au plus ~80 lignes dans le DOM). Nombres alignés à droite en chiffres tabulaires ; dates courtes dans la saison courante, complètes sinon ; texte tronqué avec infobulle.
- **Tri** : clic sur l'en-tête (croissant, décroissant, aucun) ; `Maj+clic` ajoute un tri secondaire ; état dans `tri`.
- **Filtres** : barre de filtres au-dessus (puces supprimables, « + » ajoute un filtre parmi les colonnes) ; filtre texte rapide `/` sur les colonnes texte visibles.
- **Colonnes** : menu « Colonnes » (cases, glisser pour réordonner, `Réinitialiser`) ; largeur redimensionnable en glissant le bord d'en-tête, double-clic = ajustement au contenu ; état dans `cols` (largeurs dans la vue enregistrée seulement).
- **Vues enregistrées** : menu « Vue » (vues personnelles `GET /me/views`, vues par défaut fournies : « Mes données », « Nids à protéger », « Envols de la saison », « Observations avec marque ») ; « ☆ Enregistrer la vue… » (nom, épingler dans la barre latérale) ; une vue = l'URL canonique des filtres, tri, colonnes et partage.
- **Exports** : « Exporter CSV » (lignes filtrées ou sélection ; colonnes visibles précédées de `id` ; en-tête en libellés français ; valeurs telles qu'affichées, dates `YYYY-MM-DD`, nombres sans séparateur de milliers ; UTF-8, `,`, RFC 4180 ; nom `sauvbusard-nids-2026-12-21.csv`) ; jamais de colonne `farmer_contact` ni de média, même pour un coordinateur. « Exporter PNG » sur la carte.
- **Édition en ligne** (si l'utilisateur peut modifier la ligne) : double-clic, `Entrée` ou `F2` sur une cellule modifiable ; validation au fil de la saisie avec les mêmes règles que le formulaire (bornes, longueurs) ; enregistrement à la sortie de la cellule via `POST /batch` (`update`, `if_match`) ; « Annuler » dans le toast et `Ctrl+Z`. Cellules non modifiables : curseur normal, aucune affordance.
- **Modifier un champ en lot** : sélection > « Modifier un champ » > choix du champ (liste fermée : espèce, sexe, indice, culture, méthode de protection, accord agriculteur…) > valeur > aperçu « 12 observations passeront de … à … » > appliquer (`/batch`, résultats par ligne, échecs listés).
- **Modes de données** : si le total filtré (renvoyé par `include_total`) est ≤ 20 000, toutes les lignes sont chargées en vue résumée (pages de 5 000) puis triées et filtrées dans le navigateur (instantané) ; au-delà, tri et filtres côté serveur (`sort`, curseur) avec chargement au défilement.
- **Accessibilité** : `role="grid"`, `aria-rowcount` = total, `aria-rowindex` sur les lignes rendues, navigation par cellule aux flèches, annonce du tri (`aria-sort`).

### 7.5 W5 Panneau de détail d'observation

```
┌──────────────────────────────────────────────┐
│ ● Busard cendré · Mâle · ×3            ⋯  ✕ │
│ 14/06/2026 09:32 · obs_alice (or · 78)       │
│ ✓ exacte ±8 m                              │
├──────────────────────────────────────────────┤
│ [Détails] [Médias 3] [Votes] [Historique]    │
│                                              │
│ Comportement   5 – Passage de proie          │
│ Marquage       Lu · R12 · FRP-0001           │
│ Mélanique      oui                           │
│ Notes          Chasse au-dessus du colza     │
│ Département    54 · Secteur Nord             │
│ Doublons ?     1 observation proche  ▸       │
│ ┌──────┐┌──────┐┌──────┐                     │
│ │ ▦    ││ ▦    ││ ▶0:12│  (vignettes)         │
│ └──────┘└──────┘└──────┘                     │
│ Fiable ▲ 4   Douteuse ▼ 1   Score 0,62       │
├──────────────────────────────────────────────┤
│ [Modifier e] [Itinéraire] [Copier coord.] [⋯]│
└──────────────────────────────────────────────┘
```
- `⋯` : Signaler, Masquer cet utilisateur (sauf soi), Copier le lien, Envoyer au téléphone (QR), Mettre à la corbeille.
- « Itinéraire » et « Copier les coordonnées » seulement si accès exact ou observation non sensible (même règle que « Rejoindre »).
- Auteur masqué : « Utilisateur masqué », ni notes ni médias ; en cours d'examen : badge « En cours d'examen » pour l'auteur et les admins.
- « Modifier » remplace le contenu du panneau par le formulaire W7 en version panneau.

### 7.6 W6 Fiche de nid `/nids/:id`

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Terrain › Nids › 26CP54528A                                                     [Rechercher…]  ◐ coord_chloe ▾ │
│      ├───────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│      │ ◆ 26CP54528A  Busard cendré · NID · Naissance · local A-01          ● Protégé       [Modifier] [Transition ▾] ⋯│
│      │ Le Grand Champ (54528) · Secteur Nord · ✓ exacte · auteur obs_alice  Action conseillée : Contrôler régulièrement│
│      ├──────────────────────────────────────────────────────┬──────────────────────────────────────────────────────┤
│      │ [Chronologie] [Poussins 3] [Protection] [Médias 4] [Fiche complète] [Historique]                            │
│      │                                                      │  ┌─────────────── mini-carte ──────────────────────┐ │
│      │  Mai        Juin                    Juillet          │  │   ◆ position exacte, secteur, observations      │ │
│      │  ─┬────────┬──┬───┬──────┬──────┬────┬──────────    │  │   liées (indice ≥ 3) à 1 km                     │ │
│      │   │couple  │nid│pose│ponte │visite│envol│moisson     │  └──────────────────────────────────────────────────┘ │
│      │   │localisé│loc│encl│est.  │12/06 │est. │12/07 (av.) │  Accord agriculteur : Oui · contacté le 02/06       │
│      │                                                      │  Contact (privé) : Agriculteur Fictif 00 00 00 00 00│
│      │  Visites                                [+ Visite]   │  Drone : oui, 2 survols                             │
│      │  Date       Œufs  Poussins  Notes            Auteur  │  Ponte : 4 œufs (OBS) · non éclos 0                 │
│      │  12/06 10:00   4      0     RAS              alice   │  Jeunes : max 3 · envol 3 (2 avant, 1 après moisson)│
│      │  20/06 09:15   1      3     3 poussins ~8 j  chloe   │  ⚠ 12 œufs : valeur inhabituelle                    │
│      │                                                      │                                                      │
│      │  Poussins                               [+ Poussin]  │                                                      │
│      │  Bague     Sexe       Poids  Aile  Baguage Âge  Né le│                                                      │
│      │  FRP-0100  Femelle pr. 250 g  98   15/06   14 j 01/06│                                                      │
└──────┴──────────────────────────────────────────────────────┴──────────────────────────────────────────────────────┘
```
- **Chronologie** : frise horizontale des dates de la fiche (couple localisé, nid localisé, première visite, pose et dépose de protection, ponte estimée, visites, envol, moisson avec précision, transitions de statut) ; survol = détail ; clic sur une visite = ligne éditée.
- **Visites et poussins** : tableaux W4 éditables en ligne ; ajout par ligne vide en bas (`Entrée` crée, `Tab` passe au champ suivant) ; âge et date de naissance recalculés à la saisie de l'aile pliée (table CEBC de `GET /reference`) avant l'enregistrement, valeur serveur affichée ensuite.
- **Transition ▾** : seulement les statuts permis par le graphe et le rôle ; note obligatoire pour les échecs (cause écrite dans `failure_cause`, contrat existant).
- **Fiche complète** : formulaire de tous les champs du bordereau en sections repliables (Localisation, Dates, Ponte, Jeunes, Protection, Adultes, Accord, Remarques) ; avertissements non bloquants en ligne.
- **Export** : « Bordereau exact (CSV) » pour le coordinateur du secteur et l'admin (`/exports/nests.csv?exact=true&…`, audité).
- Autre lecteur : tous les champs visibles sauf le contact agriculteur ; pas d'actions d'édition hors droits.
- 1024 px : la colonne de droite passe sous la chronologie.

### 7.7 W7 Saisie d'observation `/observations/nouvelle` (et panneau de modification)

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Terrain › Observations › Nouvelle observation                                                                 │
│      ├────────────────────────────────────────────────────┬──────────────────────────────────────────────────────────┤
│      │ Position *  [48.68000, 5.89000        ] [Coller] ▨  │                                                          │
│      │             Cliquez sur la carte ou saisissez        │         carte : clic = place le point,                   │
│      │ Date *      [14/06/2026]  Heure * [09:32]            │         marqueur déplaçable,                             │
│      │ Espèce *    [Busard cendré          ▾]  (c, s, r…)   │         observations du même jour à 2 km                 │
│      │ Sexe/âge *  (Mâle)(Femelle)(Couple)(Imm.)(Type f.)(?)│         en gris (repérer un doublon)                     │
│      │ Comportement * [5 – Passage de proie   ▾]            │                                                          │
│      │   ▨ Observation sensible : à manipuler avec soin     │                                                          │
│      │     autres                                           │                                                          │
│      │ Marquage *  (Non)(Non lu)(Lu)(Non défini)            │                                                          │
│      │   Marque alaire [R12]  Bague [FRP-0001]              │                                                          │
│      │ Mélanique □   Effectif [ 3 ] ±                       │                                                          │
│      │ Notes       [Chasse au-dessus du colza          ]    │                                                          │
│      │ Médias      ┌────────────────────────────────────┐   │                                                          │
│      │             │ Déposez photos (6) et vidéo (1)    │   │                                                          │
│      │             │ ou [Choisir des fichiers]          │   │                                                          │
│      │             └────────────────────────────────────┘   │                                                          │
│      │ [Enregistrer  Ctrl+⏎] [Enregistrer et nouvelle  Ctrl+⇧+⏎]  [Annuler]                                         │
└──────┴────────────────────────────────────────────────────┴──────────────────────────────────────────────────────────┘
```
- Ordre de tabulation = ordre visuel ; choix courts en boutons radio groupés (flèches pour changer) ; listes longues en combobox filtrables (lettres initiales).
- Coordonnées : décimal (`48.68, 5.89`), avec hémisphère (`48.68N 5.89E`), DMS (`48°40'48"N 5°53'24"E`) ; arrondi à 5 décimales ; hors France : avertissement non bloquant.
- Validation : mêmes messages que l'app (P21) ; erreurs résumées en haut avec liens vers les champs (`aria-describedby`).
- « Enregistrer et nouvelle » garde date, position approchée et espèce, vide le reste, focus sur Espèce.
- Brouillon gardé en mémoire de l'onglet ; quitter avec des changements demande confirmation.
- Création : `POST /observations` (id UUIDv7 client), puis médias (§7.9). La fiche de nid suit le même modèle (`/nids/nouveau`).

### 7.8 W8 Saisie en série `/observations/serie`

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Terrain › Observations › Saisie en série                     [Coller depuis un tableur] [Modèle CSV] [Aide]    │
│      ├───────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│      │  #  Date        Heure  Lat        Lon       Espèce        Sexe     Indice Marquage Marque Effectif Notes   État│
│      │  1  14/06/2026  09:32  48.68000   5.89000   B. cendré     Mâle     5      Lu       R12    3        …       ✓   │
│      │  2  14/06/2026  10:05  48.69120   5.90310   B. St-Martin  Femelle  2      Non déf.        1                ✓   │
│      │  3  14/06/2026         48.7       5.9       ?? « BSM »    Femelle  2                       1                ✕ 2 │
│      │  4  ─ nouvelle ligne ─                                                                                        │
│      │                                                                                                               │
│      │  3 lignes · 2 valides · 1 en erreur : Heure obligatoire ; Espèce « BSM » : choisir parmi la liste ([BSM→cyaneus])│
│      │  [Placer sur la carte ▸]                                       [Annuler]  [Enregistrer 2 observations valides]│
└──────┴───────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```
- Grille au clavier (flèches, `Tab`, `Entrée`), copier-coller de plages depuis un tableur (TSV) ; en-têtes reconnus (libellés français, codes du contrat, abréviations de carte BC, BSM, BDR…) avec un dialogue d'association des colonnes si besoin.
- Validation par cellule avec les règles du contrat ; correction en lot d'une valeur inconnue (« BSM » → Saint-Martin pour toutes les lignes).
- « Placer sur la carte » : les lignes sans coordonnées se placent par clic successif.
- Au plus 200 lignes par envoi, `POST /batch` (`create`), résultat par ligne ; les lignes créées disparaissent de la grille, les refusées restent avec le message.

### 7.9 W9 Médias : import, visionneuse, photothèque

Import (dans un formulaire, un panneau ou la fiche de nid) :
```
┌──────────────────────────────── Ajouter des médias ─────────────────────────────────┐
│  ┌────────────┐ ┌────────────┐ ┌────────────┐ ┌──────────────────────────────────┐  │
│  │  ▦ img     │ │  ▦ img     │ │  ◔ 64 %    │ │ ▶ clip.mov  0:45                  │  │
│  │ 312 Kio ✓  │ │ ⚠ floue ?  │ │ encodage   │ │ ├────[■■■■■■ 30 s ■■■■■]──────┤   │  │
│  │ [Retoucher]│ │ [Retoucher]│ │            │ │ début 0:10   [Transcoder]         │  │
│  └────────────┘ └────────────┘ └────────────┘ └──────────────────────────────────┘  │
│  Évitez de photographier ou filmer des personnes ou des plaques ; le son n'est pas  │
│  conservé.                                         2/6 photos · 1/1 vidéo           │
│                                                         [Annuler]  [Ajouter 3]      │
└─────────────────────────────────────────────────────────────────────────────────────┘
```
- Glisser-déposer sur la zone ou sur toute la fiche ; sélection de fichiers ; collage d'une image (`Ctrl+V`).
- Photo : décodage `createImageBitmap(file, {imageOrientation: 'from-image'})` (orientation appliquée aux pixels), réduction côté long 2048 px dans un `OffscreenCanvas` d'un worker, retouche optionnelle (rotation 90°, recadrage à la souris avec poignées et aux flèches, luminosité), encodage **jpegli WebAssembly** qualité 85 progressif, vignette 400 px qualité 80 ; repli `OffscreenCanvas.convertToBlob('image/jpeg', 0.85)` seulement si le module ne se charge pas (« Compression réduite sur ce navigateur ») ; contrôle local des limites de `media_limits` avant envoi. HEIC non décodable par le navigateur : « Format HEIC non pris en charge par ce navigateur : exportez la photo en JPEG ».
- Vidéo : Mediabunny + WebCodecs (H.264 `avc1.640028`, 1080p au plus, 30 i/s au plus, 3 Mbit/s, sans son, image clé toutes les 2 s), fenêtre de 30 s choisie à la souris sur une frise, affiche à `min(1 s, durée/2)` ; refus local avec le message du code du contrat ; navigateur sans prise en charge : message et lien vers l'app mobile.
- Envoi : photos `POST /photos` ; vidéos `POST /videos` puis `PUT /videos/{id}/content` par morceaux de 1 Mio avec reprise sur `upload_offset_mismatch` ; une barre de progression par fichier ; quitter la page pendant un envoi demande confirmation (`beforeunload`). Un envoi interrompu par la fermeture de l'onglet n'est pas repris (purge serveur après `MEDIA_UPLOAD_TTL_H`).

Visionneuse (W9b) : fond sombre, image ajustée, bandeau (espèce, date, auteur, « 2/5 »), `←/→` pour naviguer dans la série du parent ou du filtre de la photothèque, `Espace` lecture/pause vidéo (`<video>` sur l'URL signée `content_url`, relue par `GET /videos/{id}` si expirée), `f` plein écran, `+/−` zoom avec glisser, `Échap` ferme et rend le focus à la vignette d'origine ; menu `⋯` : Signaler, Masquer l'auteur, Télécharger (auteur et admin), Mettre à la corbeille (auteur, admin). Média dans l'URL (`media=`).

Photothèque `/medias` (W9c) : grille de vignettes (affiche pour les vidéos, durée en surimpression) groupée par jour, filtres (espèce, période, mes médias, type, secteur), `GET /media`, chargement au défilement ; sélection multiple et corbeille en lot pour ses propres médias. Les vignettes sont chargées par `fetch` avec le jeton puis affichées par URL `blob:` (les routes de photos exigent le jeton ; 6 requêtes simultanées au plus, URL `blob:` révoquées hors écran).

### 7.10 W11 Analyse `/analyse` (tableau de bord croisé)

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Analyse › Tableau de bord                                     Données du 21/12/2026 · membres [Lien] [Vue ▾] │
│      ├───────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│      │ Saison [2026▾] Espèces [toutes▾] Région [Grand Est▾] Dép. [54 ×] Secteur [▾]  Filtres croisés : [sem. 20-26 ×]│
│      ├──────────┬──────────┬──────────┬──────────┬──────────┬──────────┬─────────────────────────────────────────────┤
│      │ Couples  │ Nids loc.│ Interv.  │ Succès   │ Échecs   │ Taux     │ Jeunes à l'envol 118 (dont protection 96)   │
│      │ 63 ▲12 % │ 51       │ 44       │ 41       │ 10       │ 80 %     │ vs moy. 2023-2025 : ▲ 9 %                   │
│      │          │          │          │          │          │ [71–89]  │                                             │
│      ├──────────┴──────────┴──────────┴──────────┴──────────┴──────────┼─────────────────────────────────────────────┤
│      │ Phénologie hebdomadaire                    [Graphe|Tableau] ⇩  │ Carte  [Mailles|Départements|Secteurs] ⇩    │
│      │  ▁▂▃▅▇█▇▅▃▂▁ observations                                      │   choroplèthe : nids réussis / suivis,      │
│      │      ▂▅▇▅▂   pontes estimées                                   │   légende séquentielle verte,               │
│      │          ▃▇▃ envols   ┃moissons┃                               │   clic = filtre département                 │
│      │  [=====brosse sem. 20-26=====]                                 │                                             │
│      ├────────────────────────────────────────────────────────────────┼─────────────────────────────────────────────┤
│      │ Succès par culture (IC 95 % Wilson)        [Graphe|Tableau] ⇩  │ Méthodes de protection vs aucune (même      │
│      │ BLE ├──●──┤ 0,82 (n=22)                                        │ culture)                       [Graphe|T] ⇩ │
│      │ ORH  ├───●───┤ 0,71 (n=14)                                     │ CAG ├─●─┤  NON ├────●────┤                  │
│      │ COL    ├─────●─────┤ 0,60 (n=5)                                │ …                                           │
└──────┴────────────────────────────────────────────────────────────────┴─────────────────────────────────────────────┘
```
Pages de l'analyse (toutes sur le snapshot, toutes avec les mêmes filtres globaux dans l'URL) :

| Route | Contenu |
|---|---|
| `/analyse` | tuiles du bilan « Mission rapaces » (définitions `StatsSpeciesRow`) avec écart à la moyenne des 3 saisons précédentes ; phénologie ; carte ; succès par culture ; protection |
| `/analyse/phenologie` | courbes hebdomadaires (observations, observations de reproduction indice ≥ 2, pontes, envols, moissons) ; superposition de plusieurs saisons (`comparer=1`) ; fenêtre de risque moisson (distribution de `harvest_on − fledging_on` par culture, part des nids dont la moisson précède l'envol) |
| `/analyse/reproduction` | succès par culture, par méthode de protection, par secteur et par département, avec intervalle de Wilson ; productivité (jeunes par nid suivi et par nid réussi, IC) ; causes de pertes rapportées au maximum de poussins ; déplacements de nid contre succès ; usage du drone |
| `/analyse/effort` | jours-observateur par mois et par année ; observations par jour-observateur (indice corrigé de l'effort) par département avec IC de Poisson ; tendance de l'indice d'abondance corrigé par espèce |
| `/analyse/comparaison` | saison N contre moyenne N-1..N-3 par département et secteur : nids, succès, productivité, jeunes, effort ; tableau des écarts |
| `/analyse/marques` | historique d'une marque alaire ou bague (observations et adultes nicheurs), départements, fidélité au site ; sex-ratio des poussins bagués ; part des mélaniques |
| `/analyse/qualite` | distribution des scores, part avec photo, part d'espèce indéterminée |

Règles de l'analyse :
- **Filtrage croisé** : un clic sur une barre, une brosse sur la phénologie ou un clic sur un département ajoute un filtre (`x=`) appliqué à tous les autres graphes ; chaque graphe ignore son propre filtre (il montre le contexte complet et la part sélectionnée en surbrillance) ; puces des filtres croisés supprimables ; requêtes DuckDB recalculées avec anti-rebond de 150 ms.
- **Intervalles** : taux (succès, part) : Wilson 95 % ; moyennes (jeunes par nid) : intervalle de Student si n ≥ 5 ; taux par jour-observateur : Poisson approché de Byar ; en dessous de n = 5 : valeur affichée en gris, « n trop faible », pas d'intervalle. Les écarts interannuels sont présentés comme des indications (« intervalles disjoints »), pas comme des tests.
- **Graphe ou tableau** : chaque graphe a la bascule « Graphe | Tableau » (le tableau est l'alternative textuelle accessible et l'export CSV) ; titre, unité, n et date des données dans le graphe et dans le PNG exporté.
- **Exports** : chaque graphe en PNG (titre et filtres incrustés) et en CSV ; la carte en PNG ; l'ensemble de la page en lien.
- **Cartes** : mailles du snapshot (positions exactes agrégées par maille), choroplèthes par département (`departements.geojson`) et par secteur (`sectors.geojson`) ; une zone à moins de 3 nids est hachurée « effectif faible » pour ne pas sur-interpréter et ne pas désigner un nid isolé.
- **Fichier local (coordinateur)** : dans l'atelier SQL seulement, « Charger un fichier CSV » (le bordereau exact exporté, par exemple) crée une table en mémoire de l'onglet ; le fichier n'est ni envoyé ni gardé ; bandeau « Données privées chargées dans cet onglet : ne partagez pas de capture ».

### 7.11 W13 Atelier SQL `/sql`

```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Analyse › Atelier SQL                                    Données du 21/12/2026   [Exemples ▾] [Mes requêtes ▾] │
│      ├───────────────────┬───────────────────────────────────────────────────────────────────────────────────────────┤
│      │ Schéma        [⌕] │ 1  SELECT habitat, count(*) AS nids,                                                      │
│      │ ▾ nests     (63)  │ 2         count(*) FILTER (status IN ('fledged','fledged_cleared')) AS succes             │
│      │   nest_id VARCHAR │ 3  FROM nests WHERE season_year = 2026                                                    │
│      │   season_year INT │ 4  GROUP BY ALL ORDER BY nids DESC;█                                                      │
│      │   habitat VARCHAR │                                 ┌────────────────────┐                                    │
│      │   …               │                                 │ habitat   nests    │ ← complétion : tables, colonnes,   │
│      │ ▸ observations    │                                 │ harvest_on nests   │   mots-clés, codes de listes       │
│      │ ▸ nest_visits     │                                 └────────────────────┘                                    │
│      │ ▸ chicks          │ [▶ Exécuter Ctrl+⏎] [Annuler] [Enregistrer…] [Partager] [Mise en forme]   12 ms · 14 lignes│
│      │ ▸ codes, species, ├───────────────────────────────────────────────────────────────────────────────────────────┤
│      │   departements    │ [Résultat] [Graphe] [Historique]                                     ⇩ CSV  ⇩ Parquet     │
│      │ ▸ fichiers locaux │ habitat  nids  succes                                                                     │
│      │                   │ BLE        22      18                                                                     │
│      │ Dictionnaire ↗    │ ORH        14      10                                                                     │
└──────┴───────────────────┴───────────────────────────────────────────────────────────────────────────────────────────┘
```
- Éditeur CodeMirror 6 (`@codemirror/lang-sql`, dialecte PostgreSQL proche de DuckDB) : coloration, complétion (tables et colonnes du snapshot, avec type et description du dictionnaire ; codes de liste après `=`), indentation, recherche, `Ctrl+⏎` exécute tout, `Ctrl+⇧+⏎` la sélection, `Ctrl+/` commente.
- Schéma : arbre des tables avec nombre de lignes, colonnes, types ; clic insère le nom ; survol = description du dictionnaire (`docs/analytics.md`).
- Résultats : tableau W4 virtualisé (100 000 lignes affichées au plus, contrat), tri local ; onglet « Graphe » (barres, lignes, points, aires, histogramme ; x, y, couleur) ; exports CSV, Parquet (`COPY … TO` dans DuckDB), PNG du graphe.
- Historique : 50 dernières requêtes dans le navigateur (`sb.sql.history`), avec durée et nombre de lignes. Requêtes enregistrées : `/me/views` (`kind = sql`) si connecté, sinon dans le navigateur. Partage : `#q=` (contrat) ; un lien ne transporte jamais un fichier local.
- Exécution dans le worker DuckDB, « Annuler » pendant l'exécution, erreur lisible avec position soulignée dans l'éditeur.

### 7.12 W14 à W17 Administration

Accueil `/admin` :
```
┌──────┬───────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│ rail │ Administration                                                                     session 2FA ✓  admin_dan ▾ │
│      ├────────────────────┬────────────────────┬────────────────────┬────────────────────┬──────────────────────────┤
│      │ Comptes à valider  │ Signalements       │ Suppressions       │ Comptes inactifs   │ Corbeille                │
│      │ 3  (plus ancien 2 j)│ 5  ⚠ 1 > 24 h      │ 1 en cours         │ 4                  │ 27 éléments · 312 Mio    │
│      │ [Traiter a]        │ [Traiter]          │                    │ [Voir]             │ [Voir]                   │
│      ├────────────────────┴────────────────────┴────────┬───────────┴────────────────────┴──────────────────────────┤
│      │ Stockage   ███████████░░░░░░░░░ 6,2 / 20 Gio      │ État   Base ✓  Stockage objet ✓  Sauvegarde il y a 3 min ✓│
│      │ photos 1,4 · vidéos 4,6 · affiches 0,2 · corb. 0,3│ Version 1.4.0 (a1b2c3d) · démarré il y a 6 j              │
│      │ Base 84 Mio · WAL 2 Mio                          │ Dernière purge 03:00 · dernier snapshot 03:05             │
│      ├──────────────────────────────────────────────────┴───────────────────────────────────────────────────────────┤
│      │ Dernières actions : 10:42 admin_dan a validé obs_attente2 · 10:40 a refusé obs_attente (Doublon) · …  [Journal]│
└──────┴──────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

Validations `/admin/validations` (file au clavier) :
```
│ Comptes à valider (3)                         [Tout sélectionner] [Valider la sélection] [Refuser la sélection…] │
│ □ Pseudonyme       Inscrit le    Attente  Note de présentation                                                  │
│ ▣ obs_attente2     19/12 14:02   2 j      Bénévole fictif du groupe local, présenté par …          [Valider a] [Refuser r] │
│ □ obs_attente      18/12 09:10   3 j      Bénévole fictif du groupe local                                       │
│ □ obs_attente_vieux 01/12 08:00  20 j ⚠   —                                                                     │
```
- Ligne active surlignée ; `a` valide, `r` ouvre le refus (motif facultatif, 280 caractères) ; la ligne disparaît et le focus passe à la suivante ; lot par `POST /admin/users/bulk`.
- Carte d'adhérent LPO : colonne « Carte », filtres, « Voir la carte » (`c`), visionneuse avec zoom et rotation, « Demander une nouvelle carte » : `docs/design/web.md` §14.

Utilisateurs `/admin/utilisateurs` : tableau W4 (pseudonyme, nom affiché, rôle, état, secteurs, créé, vu, synchro, observations, nids, stockage, 2FA) avec filtres (état, rôle, texte) et tri serveur (`sort` existant) ; clic = panneau fiche utilisateur : état et motif, rôle et secteurs (modifiables), activité, volumes, 2FA ; actions : Suspendre, Réactiver, Changer le rôle, Code de réinitialisation (affiché une seule fois dans un dialogue avec l'heure d'expiration et « Copier » ; jamais remis dans l'URL, l'historique ou un journal), Réinitialiser la 2FA, Effacer (mode anonymiser/supprimer, confirmation en tapant le pseudonyme). Aucune action sur soi (boutons absents).

Comptes inactifs `/admin/inactifs` : onglets « Inactifs 365 j », « En attente > 14 j », « Jamais synchronisés » avec compteurs ; sélection, « Effacer » en lot avec le mode.

Secteurs `/admin/secteurs` : carte des polygones + liste (nom, coordinateurs, nids de la saison) ; « Importer un GeoJSON » (glisser un fichier, aperçu sur la carte, nom par propriété choisie), renommer, supprimer (confirmation), affecter des coordinateurs (sélecteur multiple d'utilisateurs actifs ; écrit `PUT /admin/users/{id}/role` pour chacun) ; le dessin de polygone à la main est hors périmètre v1 (import seulement).

Stockage `/admin/stockage` : barre empilée par type rapportée au plafond, totaux, base et WAL, quota vidéo par utilisateur, tableau des utilisateurs par volume (lien vers la fiche).

État `/admin/etat` : cartes en lecture seule (version, démarrage, base, stockage objet avec sonde, dernière purge, dernier snapshot, dernière réplication Litestream ou « inconnue ») ; aucune commande.

Corbeille `/admin/corbeille` : tableau de tous les éléments (type, libellé, auteur, supprimé le, purge le, taille, vignette), filtres type et auteur, restauration et purge unitaires ou en lot (`/batch` `restore`, `purge`), confirmation pour la purge.

Journal `/admin/journal` : onglets « Actions d'administration » (`GET /admin/events`) et « Accès exacts » (`GET /admin/audit`) ; filtres acteur, cible, période ; export CSV ; détail JSON lisible au survol (jamais de secret, contrat).

### 7.13 W17 Signalements `/admin/signalements`

```
┌──────┬────────────────────────────────────────────┬──────────────────────────────────────────────────────────────────┐
│ rail │ Signalements  [Ouverts ▾]          5 cibles │ Photo de obs_bruno sur « Busard cendré, 14/06/2026 »    ⚠ 26 h  │
│      ├────────────────────────────────────────────┤ ┌──────────────────────────────────┐  En cours d'examen         │
│      │ ▶ ⚠ 26 h  Photo · obs_bruno   3 · inappr.  │ │                                  │  3 signalements ouverts    │
│      │   20 h    Vidéo · obs_bruno   1 · données p│ │      aperçu de la cible          │  obs_temoin1 · Contenu     │
│      │   18 h    Observation · obs_bruno 1 · autre│ │      (photo grande, ou fiche,    │    choquant · 19/12 08:00  │
│      │   6 h     Nid · obs_bruno     1 · fausse d.│ │       ou profil)                 │  obs_temoin2 · Contenu     │
│      │   1 h     Profil · obs_bruno  1 · harcèl.  │ │                                  │    choquant · 19/12 09:30  │
│      │                                            │ └──────────────────────────────────┘  obs_alice · Contenu       │
│      │                                            │ Auteur : obs_bruno (actif, 0 mesure)    choquant · « Texte… »  │
│      │                                            │ Motif de la décision [Contenu choquant ▾]  Note interne [    ] │
│      │                                            │ [Sans suite d] [Corbeille t] [Suspendre s] [Corbeille + suspendre]│
└──────┴────────────────────────────────────────────┴──────────────────────────────────────────────────────────────────┘
```
- Liste triée par plus ancien signalement ouvert, âge en rouge au-delà de 24 h ; `j/k` changent de groupe ; décisions au clavier puis dialogue de confirmation récapitulant l'effet (« La photo passera en corbeille, restaurable par un admin seulement ; obs_bruno recevra le motif dans son journal de sécurité »).
- Filtres Ouverts / Sans suite / Mesure prise ; après décision, le groupe suivant s'ouvre.
- Identité des auteurs de signalements visible ici seulement (contrat).

### 7.14 W18 Compte `/compte/*`

| Route | Contenu |
|---|---|
| `/compte` | pseudonyme (change aussi l'identifiant), nom affiché, rôle et secteurs (lecture), membre depuis, lien vers mon profil public |
| `/compte/securite` | mot de passe ; 2FA (activer : mot de passe, QR code dessiné localement par `uqr` + clé, premier code, codes de secours affichés une fois avec « Copier » et « Télécharger .txt » ; désactiver) ; régénérer les codes de secours ; journal de sécurité (12 mois) avec mise en évidence des événements nouveaux |
| `/compte/preferences` | thème (système, clair, sombre), densité des tableaux, raccourcis à une touche, mouvement réduit (suivre le système ou forcer) |
| `/compte/vues` | vues enregistrées : renommer, épingler, supprimer |
| `/compte/signalements` | mes signalements et leur état |
| `/compte/masques` | utilisateurs masqués, « Ne plus masquer » |
| `/compte/donnees` | export RGPD (`GET /me/export`, fichier JSON), suppression du compte (mode, effacement immédiat, mot de passe et code 2FA) |
| `/corbeille` | ma corbeille : tableau W4 (type, libellé, supprimé le, jours restants), restaurer, supprimer définitivement, vider ; lot |

### 7.15 W19 Connexion `/connexion`

Carte centrée de 400 px sur fond papier : logo, « Pseudonyme », « Mot de passe », « Se connecter », liens « Mot de passe oublié », « Créer un compte » ; seconde étape « Code de l'application d'authentification » (6 chiffres, champ `autocomplete="one-time-code"`, « Utiliser un code de secours »). Messages d'erreur du contrat (`invalid_credentials`, `account_rejected` avec motif, `account_suspended`, `mfa_invalid`, `mfa_locked`, `recovery_locked`). Après connexion : retour à l'URL demandée (`?suite=`, chemin interne seulement).

### 7.16 W20 Palette de commandes

```
          ┌──────────────────────────────────────────────────────────────┐
          │ ⌕ r12                                                        │
          ├──────────────────────────────────────────────────────────────┤
          │ RÉSULTATS                                                    │
          │ ● Observation · Busard cendré · R12 · 14/06/2026 · 54   ⏎    │
          │ ◆ Nid 26CP54528A · femelle R12                          ⏎    │
          │ ALLER À                                                      │
          │   Marques › rechercher « r12 »                               │
          │ ACTIONS                                                      │
          │   Nouvelle observation                                  n    │
          └──────────────────────────────────────────────────────────────┘
```

### 7.17 W21 et W22 Largeurs réduites

À 1024 px (W21) l'espace carte devient :
```
┌────┬──────────────────────────────────────────────────────────────────────────────┐
│rail│ Terrain › Nids                                     [⌕ Ctrl K]  ◐  coord_chloe │
│    │ Saison [2026▾] Statut [2 ▾] Secteur [Nord▾] [/ filtre]  [Carte|Tableau|Les deux]│
│    ├──────────────────────────────────────────────────────────────────────────────┤
│    │                   carte (hauteur 45 %)                                       │
│    ├──────────────────────────────────────────────────────────────────────────────┤
│    │ tableau (55 %)                                   ┌────────── tiroir 400 px ──┐│
│    │                                                  │ fiche en surimpression    ││
└────┴──────────────────────────────────────────────────┴───────────────────────────┘
```
Au téléphone (W22) : en-tête avec ☰, bandeau « Pour le terrain, utilisez l'application mobile », contenu en une colonne (§3.1).

## 8. États communs

| État | Rendu | Texte type |
|---|---|---|
| Chargement court (< 300 ms) | rien | — |
| Chargement | squelettes à la forme du contenu ; « Chargement… » annoncé une fois (`aria-live=polite`) | |
| Vide (filtres) | illustration au trait, action | « Aucun résultat pour ces filtres. » [Effacer les filtres] |
| Vide (premier usage) | explication + action principale | « Vous n'avez pas encore d'observation. » [Nouvelle observation] |
| Erreur réseau | bandeau dans la zone, données précédentes conservées | « Connexion impossible au serveur. » [Réessayer] |
| Erreur 403 | page « Accès refusé » avec la raison du code (`account_pending`, `mfa_enrolment_required`…) | |
| 404 | « Cet élément n'existe pas ou a été supprimé. » [Retour à la liste] | |
| Hors ligne | bandeau global, écritures désactivées | « Hors ligne : les modifications sont désactivées. » |
| Données anciennes | badge de date | « Données du 21/12/2026 » |
