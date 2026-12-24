/* Keywords, Refresh and the search tools in Settings, on real data. Only when the real server is there: opened as a plain file,
   the sample screen in mockup.js stays. Rankings come from /api/rankings, which holds every rule about what may be compared. This
   file only shows them, so a tool switch can't turn into a move here. All HTML goes through setHTML, and all values through esc. */
(() => {
  "use strict";
  const fr = {
    "Semscraper stops at page 3.": "Semscraper s'arrête à la page 3.",
    "Scraped results": "Résultats scrapés", "tool changed": "outil changé", "depth changed": "profondeur changée", "location changed": "lieu changé",
    "Different tools: can't compare.": "Outils différents : comparaison impossible.",
    "Different depth: can't compare.": "Profondeur différente : comparaison impossible.",
    "Different place: can't compare.": "Lieu différent : comparaison impossible.",
    "Not checked": "Pas encore contrôlé", "Unverified": "Non vérifié", "First check with this tool, and no engine data to compare.": "Premier contrôle avec cet outil, et aucune donnée du moteur pour comparer.", "Another location": "Autre lieu", "No free checks left.": "Plus de contrôles gratuits.", "Nothing changed": "Rien n'a changé",
    "No free tools left for Google.": "Plus d'outil gratuit pour Google.","No free tools left for Bing.": "Plus d'outil gratuit pour Bing.", "No free tools left for Yandex.": "Plus d'outil gratuit pour Yandex.",
    "Bright Data has no free checks left.": "Bright Data n'a plus de contrôles gratuits.", "SerpApi has no free checks left.": "SerpApi n'a plus de contrôles gratuits.", "HasData has no free checks left.": "HasData n'a plus de contrôles gratuits.", "Searlo has no free checks left.": "Searlo n'a plus de contrôles gratuits.",
    "A captcha didn't clear, so the browser backup stopped.": "Un captcha n'a pas disparu : la sauvegarde par navigateur s'est arrêtée.", "The app won't bypass captchas.": "L'application ne contourne pas les captchas.",
"The app won't bypass it.": "L'application ne cherche pas à la contourner.", "Not in top": "Hors du top", "just now": "à l'instant", "today": "aujourd'hui", "Search Console impressions, last 28 days. Exact volume isn't available for free.": "Impressions Search Console, 28 derniers jours. Le volume exact n'est pas disponible gratuitement.", "No search volume yet, so impressions show here. Add a file or get Bing's in Volumes.": "Pas encore de volume de recherche : les impressions s'affichent ici. Ajoutez un fichier ou récupérez celui de Bing dans Volumes.",
    "Not connected for this site, or no data for this keyword.": "Non connecté pour ce site, ou pas de donnée pour ce mot-clé.",
    "Needs 2 checks, same tool": "Il faut 2 contrôles avec le même outil", "Tools disagree": "Les outils ne sont pas d'accord", "{tool} sides with the one shown.": "{tool} va dans le sens de celui affiché.", "No third tool to settle it: both answers shown.": "Aucun troisième outil pour trancher : les deux réponses sont affichées.", "Suspect result": "Résultat suspect",
    "Other tools saw other sites: fewer than {n} of its top 10 in common with {tool} ({day}).": "Les autres outils ont vu d'autres sites : moins de {n} de son top 10 en commun avec {tool} ({day}).",
    "Its page showed results for \u201c{query}\u201d, not for this keyword.": "Sa page montrait les résultats pour « {query} », pas pour ce mot-clé.", "Can't verify yet": "Vérification impossible pour l'instant",
    "No Refresh yet": "Aucune actualisation", "Add keywords": "Ajouter des mots-clés", "No keywords yet": "Pas encore de mots-clés", "Add the keywords to follow.": "Ajoutez les mots-clés à suivre.",
    "Add a site first": "Ajoutez d'abord un site", "Keywords belong to a site.": "Les mots-clés appartiennent à un site.", "Open Settings": "Ouvrir les réglages",
    "Keywords, one per line": "Mots-clés, un par ligne", "Or upload a file": "Ou importez un fichier", "Country": "Pays", "Language": "Langue", "Any country": "Tous les pays", "Optional, such as fr": "Facultatif, par exemple fr", "Most used by this site's keywords.": "Les plus utilisés par les mots-clés de ce site.",
    "This check couldn't read every result, so it can't say whether you're there": "Ce contrôle n'a pas pu lire tous les résultats : il ne peut pas dire si vous y êtes", "Hidden by Google": "Masqué par Google",
    "Google showed Bright Data a captcha, so this search failed.": "Google a montré un captcha à Bright Data : cette recherche a échoué.", "Nothing from that answer was saved.": "Rien de cette réponse n'a été enregistré.",
    "Each new keyword gets one check with a free tool, to see who really ranks. After that, keywords are checked when you press Refresh, or Daily or Weekly if you set that.": "Chaque nouveau mot-clé reçoit un contrôle avec un outil gratuit, pour voir qui se classe vraiment. Ensuite, les mots-clés sont vérifiés quand vous appuyez sur Actualiser, ou chaque jour ou chaque semaine si vous le choisissez.",
    "Add a keyword or choose a file.": "Ajoutez un mot-clé ou choisissez un fichier.", "Keywords added": "Mots-clés ajoutés",
    "Couldn't load the keywords.": "Impossible de charger les mots-clés.", "Try again": "Réessayer", "Loading…": "Chargement…",
    "Refresh keywords": "Actualiser les mots-clés", "keyword": "mot-clé", "keywords": "mots-clés", "Engines": "Moteurs", "Depth": "Profondeur", "Top": "Top", "Tools": "Outils", "Automatic: free first": "Automatique : gratuits d'abord", "Choose tools": "Choisir les outils",
    "Connect": "Connecter", "No credits needed": "Aucun crédit nécessaire", "left": "restants", "of": "sur", "monthly": "chaque mois", "one-time": "une seule fois", "no credits": "sans crédits", "Refills monthly": "Se recharge chaque mois", "Never refills": "Ne se recharge jamais",
    "Not for these engines": "Pas pour ces moteurs", "Only if picked": "Seulement si choisi", "check": "contrôle", "checks": "contrôles", "credit": "crédit", "credits": "crédits", "paid": "payants", "Will use": "Utilisera", "over": "pour",
    "Runs out after": "S'arrête après", "Nothing to check.": "Rien à contrôler.", "Pick an engine.": "Choisissez un moteur.", "Pick a tool.": "Choisissez un outil.", "Confirm": "Confirmer", "Cancel": "Annuler", "Close": "Fermer",
    "Already refreshing:": "Déjà en cours :", "by": "par", "Checked within": "Contrôlés depuis moins de", "h, left out:": "h, écartés :", "Check them again": "Les contrôler quand même", "Retry": "Actualiser",
    "No tool can search": "Aucun outil ne peut chercher sur", "Connect one in Settings.": "Connectez-en un dans les réglages.", "Paid use is off.": "L'usage payant est désactivé.", "Use paid credits after free ones": "Utiliser des crédits payants si les gratuits sont épuisés", "Limit to": "Limiter cette actualisation à", "Estimated cost": "Coût estimé",
    "Free tools only": "Outils gratuits uniquement", "Uses a real browser on this Mac; stops at the first captcha.": "Utilise un vrai navigateur sur ce Mac ; s'arrête au premier captcha.",
    "Set this Mac's country in Settings first.": "Indiquez d'abord le pays de ce Mac dans les réglages.",
    "Refreshing": "Actualisation", "Stop": "Arrêter", "Stopping…": "Arrêt…", "continuing with": "on continue avec", "ran out of free checks": "n'a plus de contrôles gratuits", "was blocked by a bot check": "a été bloqué par une vérification anti-robot", "was asked to slow down": "a dû ralentir", "refused the key": "a refusé la clé", "kept failing": "a échoué plusieurs fois de suite", "answered in a way the app can't read": "a répondu d'une façon que l'application ne sait pas lire", "stopped working": "a cessé de fonctionner",
    "Skipped: bot check": "Écarté : vérification anti-robot", "Automatic runs try it again in": "Les actualisations automatiques le réessaient dans", "hit a bot check": "a rencontré une vérification anti-robot", "so it will probably stop at once.": "il s'arrêtera donc sans doute tout de suite.", "Pick one of these instead:": "Choisissez plutôt :",
"Finished": "Terminé", "Stopped": "Arrêté", "saved": "enregistrés", "failed": "échoués", "not run": "non lancés", "Stopped: no free tools left": "Arrêté : plus d'outil gratuit",
    "started by": "lancée par", "Refresh started": "Actualisation lancée", "This Refresh is already running.": "Cette actualisation est déjà en cours.",
    "Results": "Résultats", "Tool": "Outil", "Position": "Position", "Checked": "Vérifié", "Status": "Statut", "Action": "Action", "Recheck": "Recontrôler", "Check": "Contrôler", "never": "jamais", "OK": "OK", "Use": "Utiliser", "Rechecking": "Nouveau contrôle",
    "Other locations": "Autres lieux", "Not compared with": "Non comparé avec", "None yet": "Aucun pour l'instant", "Position history": "Historique des positions", "1 = top. One dot per check.": "1 en haut ; chaque point est un vrai contrôle", "Hollow dots: suspect, left out of Change.": "Points vides : suspects, exclus de l'évolution.",
    "Chart": "Graphique", "Table": "Tableau", "Date": "Date", "All results": "Tous les résultats", "Competitors on this page": "Concurrents sur cette page", "Website": "Site web", "Change": "Évolution", "AI Overview": "Aperçu IA", "Page": "Page", "average": "moyenne",
    "Cited": "Cité", "Not cited": "Pas cité", "No overview": "Pas d'aperçu", "Not captured": "Non capturé", "Failed": "Échec", "Not connected": "Non connecté", "Check deeper": "Chercher plus loin", "Stop following": "Ne plus suivre", "Stopped following": "Suivi arrêté", "Follow": "Suivre", "Stop tracking": "Ne plus suivre", "Stopped tracking": "Suivi arrêté", "Track": "Suivre", "Refresh": "Actualiser",
    "Stop tracking this keyword here? Past checks stay.": "Ne plus suivre ce mot-clé ici ? Les anciens contrôles restent.", "Site": "Site",
    "Stop following this keyword on this site? Its past checks stay.": "Ne plus suivre ce mot-clé sur ce site ? Ses anciens contrôles restent.",
    "No Search Console data yet": "Pas encore de données Search Console", "Connect it in Settings; queries appear within 3 days.": "Connectez-la dans les réglages : les requêtes apparaissent sous 3 jours.",
    "No Bing Webmaster data yet": "Pas encore de données Bing Webmaster", "No Yandex Webmaster data yet": "Pas encore de données Yandex Webmaster", "Connect it in Settings; queries appear here.": "Connectez-le dans les réglages : les requêtes apparaissent ici.",

"automatic check": "contrôle automatique",
    "Clicks": "Clics", "Click rate": "Taux de clic", "selected": "sélectionnés", "Clear selection": "Effacer la sélection", "{n} selected on this page": "{n} sélectionnés sur cette page", "Select all {n} keywords": "Sélectionner les {n} mots-clés", "All {n} keywords selected": "Les {n} mots-clés sont sélectionnés", "Create task": "Créer une tâche", "Export CSV": "Exporter en CSV", "Export ready": "Export prêt",
    "Up": "En hausse", "Down": "En baisse", "Top 3": "Top 3", "Top 10": "Top 10", "All": "Tous", "Not ranked": "Non classés", "Cited by AI": "Cités par l'IA", "Two pages compete": "Deux pages en concurrence", "Also ranks": "Classées aussi", "Also": "Aussi", "impr.": "impr.", "Main tool": "Outil principal", "Automatic check": "Vérification automatique", "Off": "Désactivée", "Daily": "Chaque jour", "Weekly": "Chaque semaine", "Auto off": "Auto désactivée", "Choose a main tool first: automatic checks use it.": "Choisissez d'abord un outil principal : les vérifications automatiques l'utilisent.", "with {tool}": "avec {tool}", "1 keyword has its own choice": "1 mot-clé a son propre réglage", "{n} keywords have their own choice": "{n} mots-clés ont leur propre réglage", "{spent} of {limit} spent this month": "{spent} sur {limit} dépensés ce mois-ci", "free searches only": "recherches gratuites seulement", "last run {when}": "dernière le {when}", "Daily or Weekly: the main tool checks this site's keywords again by itself, once a day at most. A keyword can have its own choice: select it, then Automatic check. Free searches go first; paid ones only within the monthly limit set beside Main tool.": "Chaque jour ou chaque semaine : l'outil principal revérifie seul les mots-clés de ce site, une fois par jour au plus. Un mot-clé peut avoir son propre réglage : sélectionnez-le, puis Vérification automatique. Les recherches gratuites passent d'abord ; les payantes seulement dans la limite mensuelle réglée à côté d'Outil principal.", "Its own automatic check, over the site's": "Son propre réglage automatique, prioritaire sur celui du site", "Automatic check…": "Vérification automatique…", "Follow the site": "Suivre le site", "Automatic checks: monthly limit": "Vérifications automatiques : limite mensuelle", "What the automatic Daily and Weekly checks may spend in paid searches each month, for all sites together. Free searches always go first. 0: free searches only.": "Ce que les vérifications automatiques peuvent dépenser en recherches payantes chaque mois, pour tous les sites ensemble. Les recherches gratuites passent toujours d'abord. 0 : recherches gratuites seulement.", "Automatic checks may spend up to ${n} a month": "Les vérifications automatiques peuvent dépenser jusqu'à {n} $ par mois", "Automatic checks: free searches only": "Vérifications automatiques : recherches gratuites seulement", "{n} keywords follow the site again": "{n} mots-clés suivent à nouveau le site", "{n} keywords: {every}": "{n} mots-clés : {every}", "1 keyword: {every}": "1 mot-clé : {every}", "1 keyword follows the site again": "1 mot-clé suit à nouveau le site", "Automatic check off": "Vérification automatique désactivée", "Automatic check: {every}": "Vérification automatique : {every}", "None: the order below": "Aucun : l'ordre ci-dessous", "{tool} is the main tool": "{tool} est l'outil principal", "No main tool": "Pas d'outil principal", "Every ranking in the app comes from this tool. If it hasn't checked a keyword yet, the next tool in the order is shown, with its name. The other tools' results are in each keyword's details.": "Toutes les positions de l'app viennent de cet outil. S'il n'a pas encore vérifié un mot-clé, l'outil suivant de l'ordre est affiché, avec son nom. Les résultats des autres outils sont dans le détail de chaque mot-clé.", "+{n} more": "+{n} de plus", "Show fewer": "Afficher moins", "Two of your pages rank for it.": "Deux de vos pages se classent dessus.", "{n} more of your pages rank for it.": "{n} autres de vos pages se classent dessus.",
    "Tracked": "Suivis", "Ranked": "Classés", "compared": "comparés", "Positions": "Positions", "By bucket": "Par tranche", "Queries": "Requêtes", "All engines": "Tous les moteurs", "Volume": "Volume", "Trend": "Tendance", "AI": "IA", "avg position": "position moy.",
    "No keyword matches": "Aucun mot-clé ne correspond", "Try another filter.": "Essayez un autre filtre.", "Show all": "Tout afficher", "Data through": "Données jusqu'au", "Refreshed": "Actualisé le", "Rankings from engines' own tools and scraped results": "Positions venant de l'outil de chaque moteur et de résultats scrapés",
    "in its country": "dans son pays", "No Search Console data in the keyword's country.": "Pas de données Search Console dans le pays du mot-clé.", "Search Console's average position in the keyword's own country.": "Position moyenne Search Console dans le pays du mot-clé.", "Search Console's average position across every country.": "Position moyenne Search Console dans tous les pays.", "Order for": "Ordre pour", "This tool doesn't search this engine.": "Cet outil ne couvre pas ce moteur.", "Order saved": "Ordre enregistré",
    "Allow paid use": "Autoriser l'usage payant", "Refresh still uses free credits first; each run asks its own limit.": "Actualiser utilise d'abord les crédits gratuits ; chaque actualisation demande sa limite.",
    "No pay-as-you-go price: paid use unavailable.": "Pas de prix à l'usage : usage payant indisponible.", "Connection saved": "Connexion enregistrée", "Disconnected": "Déconnecté", "Paste the key first.": "Collez d'abord la clé.", "Works.": "Fonctionne.",
    "Save the key first.": "Enregistrez d'abord la clé.", "Not checked, to save a credit. Save it; the first search shows if it works.": "Non vérifiée, pour économiser un crédit. Enregistrez-la : la première recherche montrera si elle fonctionne.",
    "The browser backup needs Playwright. Install it: .venv/bin/pip install playwright": "La sauvegarde par navigateur a besoin de Playwright. Installez-le : .venv/bin/pip install playwright",
    "Add the zone name too.": "Ajoutez aussi le nom de la zone.", "Paste the whole address, starting with https://.": "Collez l'adresse entière, en commençant par https://.", "Paste the address first.": "Collez d'abord l'adresse.",
    "Already refreshing.": "Actualisation déjà en cours.", "All checked just now. Tick Check them again to go ahead.": "Tous viennent d'être contrôlés. Cochez Les contrôler quand même pour continuer.",
    "No search tool can run these engines. Connect one in Settings.": "Aucun outil de recherche ne couvre ces moteurs. Connectez-en un dans les réglages.",
    "This run lost its background job. Everything checked so far is saved.": "Cette actualisation a perdu sa tâche de fond. Tout ce qui a été contrôlé est enregistré.",
    "Search queries": "Chercher une requête", "No query matches.": "Aucune requête ne correspond.", "queries": "requêtes", "query": "requête", "keyword": "mot-clé", "keywords": "mots-clés",
    // the Refresh tray's failed searches, said once per tool (finishTray), and the panel's Other locations heading
    "Dropped after {n} in a row": "Écarté après {n} échecs de suite", "dropped after {n} in a row": "écarté après {n} échecs de suite", "dropped": "écarté",
    "It failed {n} searches in a row, so this Refresh stopped using it.": "{n} recherches de suite ont échoué : cette actualisation a cessé de l'utiliser.",
    "No free checks left": "Plus de contrôles gratuits", "no free checks left": "plus de contrôles gratuits", "Blocked by a bot check": "Bloqué par une vérification anti-robot", "blocked by a bot check": "bloqué par une vérification anti-robot",
    "asked to slow down": "demande de ralentir", "Key refused": "Clé refusée", "key refused": "clé refusée", "Unreadable answer": "Réponse illisible", "unreadable answer": "réponse illisible",
    "The search failed.": "La recherche a échoué.", "The app stopped during this search.": "L'application s'est arrêtée pendant cette recherche.",
    "It wasn't tried again, because it may already have been charged.": "Elle n'a pas été relancée : elle a peut-être déjà été facturée.", "It isn't tried again, because it may already have been charged.": "Elle n'est pas relancée : elle a peut-être déjà été facturée.",
    "not compared with": "non comparés avec",
    // the simpler screens (?simple=1): the head's line, the ⋯ beside the chips, the line under the table, ideas in Add keywords
    "with {tool}": "avec {tool}", "More table options": "Plus d'options du tableau", "In the list": "Dans la liste", "Search Console": "Search Console",
    // UI critique fixes (2026-11-12): plain words, the cost of a check, what a Refresh moved, the first check of a new keyword
    "Our check": "Notre contrôle", "our checks": "nos contrôles", "Checked by": "Contrôlé par", "Rankings from engines' own tools and our own checks": "Positions venant de l'outil de chaque moteur et de nos propres contrôles",
    "Not confirmed yet": "Pas encore confirmé", "First check with this tool, and nothing to compare it with yet.": "Premier contrôle avec cet outil, et rien encore pour le comparer.",
    "A competitor is cited instead": "Un concurrent est cité à la place", "No AI Overview on this search": "Pas d'aperçu IA sur cette recherche", "The check couldn't read the AI Overview": "Le contrôle n'a pas pu lire l'aperçu IA",
    "vs last check": "vs dernier contrôle", "No Change column yet.": "Pas encore de colonne Variation.", "No change": "Pas de changement", "First check": "Premier contrôle", "Only one check so far: nothing to compare yet.": "Un seul contrôle pour l'instant : rien à comparer.",
    "Checking with {tool}…": "Contrôle avec {tool}…", "Checking…": "Contrôle en cours…", "Waiting for its first check": "En attente de son premier contrôle",
    "{n} up": "{n} en hausse", "{n} down": "{n} en baisse", "{n} new in top 10": "{n} nouveaux dans le top 10", "Nothing moved": "Rien n'a bougé", "Show them": "Les afficher", "This Refresh": "Cette actualisation",
    "Uses {n} of your {left} free {tool} searches": "Utilise {n} de vos {left} recherches {tool} gratuites", "Uses {n} of your {left} free {tool} search": "Utilise {n} de vos {left} recherches {tool} gratuites",
    "{n} {tool} searches, no credits needed": "{n} recherches {tool}, sans crédits", "{n} {tool} search, no credits needed": "{n} recherche {tool}, sans crédits",
    "{n} paid {tool} searches": "{n} recherches {tool} payantes", "{n} paid {tool} search": "{n} recherche {tool} payante", "No charge.": "Aucun frais.", "Up to {money}.": "Jusqu'à {money}.",
    "Check with {tool} · {n} searches": "Contrôler avec {tool} · {n} recherches", "Check with {tool} · {n} search": "Contrôler avec {tool} · {n} recherche",
    "Refresh · {n} searches": "Actualiser · {n} recherches", "Refresh · {n} search": "Actualiser · {n} recherche", "Check · {n} searches": "Contrôler · {n} recherches", "Check · {n} search": "Contrôler · {n} recherche", "{label} · up to {money}": "{label} · jusqu'à {money}",
    "Refresh them too": "Les actualiser aussi", "All checked just now. Tick Refresh them too to go ahead.": "Tous viennent d'être contrôlés. Cochez Les actualiser aussi pour continuer.", "Refresh anyway? 1 credit": "Actualiser quand même ? 1 crédit",
    "Any language": "Toutes les langues", "Choose a file": "Choisir un fichier", "No file chosen": "Aucun fichier choisi", "Filter": "Filtrer", "Show": "Afficher", "View": "Vue", "Rows": "Lignes", "Columns": "Colonnes", "Compact rows": "Lignes compactes",
    "By column": "Par colonne", "Close filters": "Fermer les filtres", "Impressions (28 days)": "Impressions (28 jours)", "Trend": "Tendance", "Page": "Page", "AI": "IA",
    "Search Console average position": "Position moyenne Search Console", "Why two numbers: our check is one search, from one country and one device, on one day. Search Console averages every search that showed you, over all countries, devices and pages, across several days.": "Pourquoi deux nombres : notre contrôle est une seule recherche, d'un pays et d'un appareil, un jour donné. Search Console fait la moyenne de toutes les recherches où vous êtes apparu, tous pays, appareils et pages confondus, sur plusieurs jours.", "Phone actions": "Actions",
    "4 to 10": "4 à 10", "11 to 20": "11 à 20", "21 to 50": "21 à 50", "Outside top 50": "Hors top 50", "entered": "entrée", "lost": "perdu",
    "With AI Overview": "Avec aperçu IA", "No check before the period": "Aucun contrôle avant la période", "No comparison chosen: changes are hidden.": "Aucune comparaison choisie : les évolutions sont masquées.",
    "Not in the first {n} results": "Absent des {n} premiers résultats", "Cited in Google's AI Overview": "Cité dans l'aperçu IA de Google", "No keyword here": "Aucun mot-clé ici",
    "Show all {n}": "Tout afficher ({n})", "Show fewer": "Afficher moins",
    "since {day}": "depuis le {day}", "from {band}": "venait de {band}", "moved up": "en hausse", "moved down": "en baisse",
    "Position over time": "Position dans le temps", "What we did": "Ce qu'on a fait", "Bought link": "Lien acheté", "Page edit": "Modif. de page", "Task done": "Tâche finie", "Google update": "Mise à jour Google",
    "3 months": "3 mois", "6 months": "6 mois", "12 months": "12 mois", "still rolling out": "encore en cours", "Dotted: days with no Search Console impressions.": "Pointillés : jours sans impression dans Search Console.", "until": "jusqu'au", "Changed": "Modifié", "No date": "Sans date", "all countries": "tous pays", "weekly averages": "moyennes par semaine",
    "{a} ({d1}) → {b} ({d2})": "{a} ({d1}) → {b} ({d2})", "No Search Console impressions for this keyword in this period.": "Aucune impression Search Console pour ce mot-clé sur la période.",
    "Our checks started on 11 Nov 2026: too few to draw yet.": "Nos contrôles ont commencé le 11 nov. 2026 : trop peu pour tracer une courbe.",
    "Nothing logged for this keyword in this period: bought links, page edits, finished tasks, boosts.": "Rien de noté pour ce mot-clé sur la période : liens achetés, modifications de page, tâches finies, boosts.",
    "Positions from": "Positions venant de", "Our checks": "Nos contrôles", "Loading Search Console…": "Chargement de Search Console…", "Couldn't load Search Console positions.": "Impossible de charger les positions Search Console.",
    "7-day averages: {then} vs {now}": "Moyennes sur 7 jours : {then} vs {now}", "7-day average: {now}": "Moyenne sur 7 jours : {now}",
    "Search Console average: {n}": "Moyenne Search Console : {n}", "No Search Console impressions in these 7 days": "Aucune impression Search Console sur ces 7 jours",
    "Search Console: Google's own average position for real searches, over 7 days, in the keyword's country when Google has it. Our checks: one reading from one place, only since 11 Nov 2026.": "Search Console : la position moyenne de Google sur les vraies recherches, sur 7 jours, dans le pays du mot-clé quand Google l'a. Nos contrôles : une lecture, d'un seul endroit, seulement depuis le 11 nov. 2026.",
    "Our checks: one reading from one place and one tool. They started on 11 Nov 2026, so a longer period has no \"before\" yet.": "Nos contrôles : une lecture, d'un seul endroit et d'un seul outil. Ils ont commencé le 11 nov. 2026 : une période plus longue n'a pas encore d'« avant ».",
    // Track C (2026-11-20): chips always on show, the row's trend, Volume with its source, one line per page, Check AI Overviews
    "Two pages": "Deux pages", "Volume": "Volume", "a month": "par mois", "File": "Fichier", "From file: {name}": "Depuis le fichier : {name}",
    "Searches a month, with where the number comes from: Bing (Bing's own searches) or a file you added. Never Search Console's impressions, and never Google's volume unless the file is.": "Recherches par mois, avec leur source : Bing (les recherches sur Bing) ou un fichier que vous avez ajouté. Jamais les impressions Search Console, et jamais le volume Google sauf si le fichier l'est.",
    "No search volume yet. Add a file or get Bing's in Volumes.": "Pas encore de volume de recherche. Ajoutez un fichier ou récupérez celui de Bing dans Volumes.",
    "Bing searches": "Recherches Bing", "Volumes": "Volumes", "Search volume": "Volume de recherche",
    "Search Console's impressions stay in their own column: they are your own impressions, not how often people search.": "Les impressions Search Console restent dans leur colonne : ce sont vos propres impressions, pas le nombre de recherches.",
    "From Bing": "Depuis Bing", "Bing's own searches, read with the key in Settings. Free.": "Les recherches sur Bing, lues avec la clé des réglages. Gratuit.",
    "Get Bing volumes": "Récupérer les volumes Bing", "Add the Bing Webmaster key in Settings first.": "Ajoutez d'abord la clé Bing Webmaster dans les réglages.",
    "{n} keywords have a Bing volume.": "{n} mots-clés ont un volume Bing.", "{n} keyword has a Bing volume.": "{n} mot-clé a un volume Bing.", "Reading Bing…": "Lecture de Bing…",
    "Bing is being read in the background. Volumes appear as each keyword comes back.": "Bing est lu en arrière-plan. Les volumes apparaissent au fur et à mesure.",
    "Bing refused the key:": "Bing a refusé la clé :", "From a file": "Depuis un fichier",
    "A CSV with a Keyword column and a Volume column. Country and Month are optional. Keyword Planner's export works as it is.": "Un CSV avec une colonne Mot-clé et une colonne Volume. Pays et Mois sont facultatifs. L'export du Planificateur de mots-clés fonctionne tel quel.",
    "Add a file": "Ajouter un fichier", "Files added": "Fichiers ajoutés", "No file yet.": "Aucun fichier pour l'instant.", "Remove": "Retirer",
    "{n} keywords": "{n} mots-clés", "{n} keyword": "{n} mot-clé", "{n} rows skipped: no number in the volume column.": "{n} lignes ignorées : pas de nombre dans la colonne volume.",
    "{n} row skipped: no number in the volume column.": "{n} ligne ignorée : pas de nombre dans la colonne volume.",
    "Volumes added from {name}": "Volumes ajoutés depuis {name}", "Volumes from {name} removed": "Volumes de {name} retirés", "Remove the volumes from {name}?": "Retirer les volumes de {name} ?",
    "Google's own volume needs a Google Ads account: parked for now.": "Le volume de Google demande un compte Google Ads : en attente pour l'instant.",
    "Couldn't load the volume sources.": "Impossible de charger les sources de volume.", "Bing started": "Bing lancé",
    "Higher on the line is better.": "Plus la ligne est haute, mieux c'est.", "Lost|move": "Perdu", "New|move": "Nouveau",
    "Search Console: up 1 place or more, last 7 days against the first 7 of 28, or newly shown.": "Search Console : +1 place ou plus, 7 derniers jours par rapport aux 7 premiers des 28, ou nouvellement affiché.",
    "Our checks: up 1 place or more since the check before, or newly found.": "Nos vérifications : +1 place ou plus depuis la vérification précédente, ou nouvellement trouvé.",
    "Search Console: down 1 place or more, last 7 days against the first 7 of 28, or lost (not shown now).": "Search Console : −1 place ou plus, 7 derniers jours par rapport aux 7 premiers des 28, ou perdu (plus affiché).",
    "Our checks: down 1 place or more since the check before, or lost (not found now).": "Nos vérifications : −1 place ou plus depuis la vérification précédente, ou perdu (introuvable maintenant).",
    "shown in the first 7 days, not at all in the last 7.": "affiché les 7 premiers jours, plus du tout les 7 derniers.",
    "not shown in the first 7 days, shown in the last 7.": "pas affiché les 7 premiers jours, affiché les 7 derniers.",
    "found on the check before, not in the top {n} now.": "trouvé à la vérification précédente, hors du top {n} maintenant.",
    "not in the top {n} on the check before, found now.": "hors du top {n} à la vérification précédente, trouvé maintenant.", "Search Console, {n} days": "Search Console, {n} jours",
    "{a} → {b}": "{a} → {b}", "No Search Console position in the last 28 days.": "Aucune position Search Console sur les 28 derniers jours.",
    "AIO": "AIO", "cited": "cité", "AI Overview shown; you're cited.": "Aperçu IA affiché ; vous êtes cité.", "AI Overview shown; other sites are cited, not you.": "Aperçu IA affiché ; d'autres sites sont cités, pas vous.",
    "No AI Overview on this search.": "Pas d'aperçu IA sur cette recherche.", "AI Overview not checked yet.": "Aperçu IA pas encore vérifié.", "No AIO": "Pas d'AIO",
    "Check AI Overviews": "Relever les aperçus IA", "Check AI Overviews for all keywords": "Vérifier les aperçus IA de tous les mots-clés",
    "{n} not checked": "{n} non vérifiés", "{n} keywords have no AI Overview check yet.": "{n} mots-clés n'ont pas encore de vérification d'aperçu IA.", "{n} keyword has no AI Overview check yet.": "{n} mot-clé n'a pas encore de vérification d'aperçu IA.",
    "SerpApi reads Google's AI Overviews: one search per keyword.": "SerpApi lit les aperçus IA de Google : une recherche par mot-clé.",
    "Connect a tool that reads AI Overviews in Settings first.": "Connectez d'abord dans les réglages un outil qui lit les aperçus IA.",
    "Every keyword already has an AI Overview check.": "Chaque mot-clé a déjà une vérification d'aperçu IA.",
    "Other pages ranking": "Autres pages classées", "{n} more pages in this period": "{n} autres pages sur la période", "Show all {n}": "Tout afficher ({n})", "Main page": "Page principale", "Other pages": "Autres pages", "{n} more pages, in the list below": "{n} autres pages, dans la liste ci-dessous",
    "Backlink found": "Backlink trouvé", "Bought links and other backlinks to this page are the dashed lines.": "Les liens achetés et les autres backlinks vers cette page sont les lignes pointillées.",
    "Position by page": "Position par page", "Your page": "Votre page", "Months": "Mois",
    // Semscraper, the main tool for Google and its AI Overviews (2026-11-23)
    "Paid on every search": "Payant à chaque recherche",
    "paid use off": "usage payant désactivé",
    "paid": "payant",
    "Euro prices count at $1.20 per €1 toward this limit.": "Les prix en euros comptent 1,20 $ pour 1 € dans cette limite.",
    "less than {money}": "moins de {money}",
    "about {money}": "environ {money}",
    "{tool} checks {n} keyword: {money}.": "{tool} vérifie {n} mot-clé : {money}.",
    "{tool} checks {n} keywords: {money}.": "{tool} vérifie {n} mots-clés : {money}.",
    "{tool} checks {n} keyword, free: uses {c} of your {left} free searches.": "{tool} vérifie {n} mot-clé, gratuitement : utilise {c} de vos {left} recherches gratuites.",
    "{tool} checks {n} keywords, free: uses {c} of your {left} free searches.": "{tool} vérifie {n} mots-clés, gratuitement : utilise {c} de vos {left} recherches gratuites.",
    "About {n} of the first {of} free Semscraper searches left, by the app's count. Free ones cost nothing.": "Il reste environ {n} des {of} premières recherches Semscraper gratuites, selon le compte de l'application. Les gratuites ne coûtent rien.",
    "{tool} checks the last {n}.": "{tool} vérifie les {n} derniers.",
    "Semscraper reads AI Overviews for €0.30 per 1,000. Paste its key in Settings to use it first.": "Semscraper lit les aperçus IA pour 0,30 € les 1 000. Collez sa clé dans les réglages pour l'utiliser en premier.",
    "Semscraper's paid use is off, so SerpApi checks them for free.": "L'usage payant de Semscraper est désactivé : SerpApi les vérifie gratuitement.",
    "Use Semscraper (€0.30 per 1,000)": "Utiliser Semscraper (0,30 € les 1 000)",
    "Semscraper is resting after a block, so SerpApi checks them.": "Semscraper est en pause après un blocage : SerpApi les vérifie.",
    "If Semscraper fails, SerpApi takes over, on its free searches.": "Si Semscraper échoue, SerpApi prend le relais, sur ses recherches gratuites.",
    "{tool} costs money on every search: switch on its paid use in Settings, then allow paid use for this Refresh.": "{tool} est payant à chaque recherche : activez son usage payant dans les réglages, puis autorisez l'usage payant pour cette actualisation.",
    "Semscraper costs money on every search: switch on its paid use in Settings, then allow paid use for this Refresh.": "Semscraper est payant à chaque recherche : activez son usage payant dans les réglages, puis autorisez l'usage payant pour cette actualisation.",
    "Semscraper stopped: this Refresh reached its spending limit.": "Semscraper s'est arrêté : cette actualisation a atteint sa limite de dépense.",
    "Semscraper has no credit left.": "Semscraper n'a plus de crédit.",
    "Semscraper's key is saved once, under Settings → Semscraper.": "La clé Semscraper s'enregistre une seule fois, dans Réglages → Semscraper.",
    "Semscraper is only used for Google.": "Semscraper ne sert que pour Google.",
    "Semscraper didn't take the search.": "Semscraper n'a pas pris la recherche.",
    "Semscraper didn't say what credit is left.": "Semscraper n'a pas indiqué le crédit restant.",
    "Semscraper didn't finish the search within 120 seconds.": "Semscraper n'a pas terminé la recherche en 120 secondes.",
    "has its paid use off": "a son usage payant désactivé",
    "reached this Refresh's limit": "a atteint la limite de cette actualisation",
    "has no credit left": "n'a plus de crédit",
    "Also check rankings and AI Overviews with it": "S'en servir aussi pour les positions et les aperçus IA",
    "Paid on every search: €0.30 per 1,000. Used only while this is on, and each Refresh shows its price in euros first.": "Payant à chaque recherche : 0,30 € les 1 000. Utilisé seulement si c'est activé, et chaque actualisation affiche d'abord son prix en euros.",
    "Semscraper and SerpApi read AI Overviews, so they go first for Google: Semscraper when its paid use is on, SerpApi while it has free searches.": "Semscraper et SerpApi lisent les aperçus IA, ils passent donc en premier pour Google : Semscraper quand son usage payant est activé, SerpApi tant qu'il a des recherches gratuites.",
    "{tool}'s paid use is off, so the next tool in the order checks instead.": "L'usage payant de {tool} est désactivé : l'outil suivant de l'ordre vérifie à sa place.",
    "Switch it on": "L'activer",
    "{tool}'s paid use is off, so your keywords aren't checked.": "L'usage payant de {tool} est désactivé : vos mots-clés ne sont pas vérifiés.",
    "Use only this tool": "Utiliser seulement cet outil",
    "New keywords and automatic refreshes use the main tool and nothing else. If it stops, they wait. You can still pick another tool with Choose tools in Refresh.": "Les nouveaux mots-clés et les actualisations automatiques utilisent l'outil principal et rien d'autre. S'il s'arrête, ils attendent. Vous pouvez toujours prendre un autre outil avec Choisir les outils dans Actualiser.",
    "Only {tool} checks your keywords": "Seul {tool} vérifie vos mots-clés",
    "Other tools can take over again": "Les autres outils peuvent reprendre le relais",
    "Only {tool}": "Seulement {tool}",
    "One check each with {tool}, then on Refresh.": "Un contrôle chacun avec {tool}, puis avec Actualiser.",
    "Only {tool} is used, as set in Settings. To use another tool, press Refresh and pick it under Choose tools.": "Seul {tool} est utilisé, comme choisi dans les Réglages. Pour un autre outil, appuyez sur Actualiser et prenez-le sous Choisir les outils.",
    "{tool}: paid use on": "{tool} : usage payant activé",
    "Balance": "Solde",
    "Uses the key saved under Extras → Semscraper. What AI says uses it too.": "Utilise la clé enregistrée dans Extras → Semscraper. Ce que dit l'IA l'utilise aussi.",
    "Paste the Semscraper key": "Coller la clé Semscraper",
    "Open the Semscraper key": "Ouvrir la clé Semscraper",
    "Pay as you go": "Paiement à l'usage",
    "Paid": "Payant",
    "€0.30 per 1,000; the first 1,000 free": "0,30 € les 1 000 ; les 1 000 premières gratuites",
    "€0.30 per 1,000": "0,30 € les 1 000",
    "Save its key once": "Enregistrer sa clé une fois",
    "Paste the key under Extras → Semscraper. What AI says uses the same key.": "Collez la clé dans Extras → Semscraper. Ce que dit l'IA utilise la même clé.",
    "Paste the key above and Save. What AI says uses the same key.": "Collez la clé ci-dessus et enregistrez. Ce que dit l'IA utilise la même clé.",
    "Semscraper key": "Clé Semscraper", "One key for the whole app: What AI says uses it too.": "Une seule clé pour toute l'application : Ce que dit l'IA l'utilise aussi.",
    "Switch on paid use": "Activer l'usage payant",
    "Tick Allow paid use above. Every Refresh shows its price in euros before anything is spent.": "Cochez Autoriser l'usage payant ci-dessus. Chaque actualisation affiche son prix en euros avant toute dépense.",
    "Tools that read AI Overviews go first: Semscraper when its paid use is on, SerpApi while it has free searches. Then the order below.": "Les outils qui lisent les aperçus IA passent en premier : Semscraper quand son usage payant est activé, SerpApi tant qu'il a des recherches gratuites. Puis l'ordre ci-dessous.",
    "Semscraper refused the key.": "Semscraper a refusé la clé.",
    "Semscraper asked us to slow down, so this tool stopped.": "Semscraper a demandé de ralentir : cet outil s'est arrêté.",
    // Expert review fixes (2026-11-17): drops out of the depth are moves, the page that ranked, each engine's own numbers, old checks
    "Dropped out": "Sorti", "Was #{was}, now not in the top {n}.": "Était #{was}, maintenant hors du top {n}.", "New": "Nouveau", "Wasn't in the top {n} last check.": "N'était pas dans le top {n} au dernier contrôle.",
    "Still out": "Toujours hors", "Not in the top {n} on the last two checks.": "Hors du top {n} aux deux derniers contrôles.",
    "{n} dropped out of top 10": "{n} sortis du top 10", "Ranking now": "Classée maintenant", "Most shown in Search Console": "La plus affichée dans Search Console",
    "The page our check found. Search Console's most-shown page over 28 days is another one.": "La page trouvée par notre contrôle. La page la plus affichée par Search Console sur 28 jours en est une autre.",
    "The ranking page changed since the last check.": "La page classée a changé depuis le dernier contrôle.", "URL changed": "URL changée", "URL": "URL",
    "Checked {age} ago.": "Contrôlé il y a {age}.", "{tool}'s check is {age} old, so this newer one is shown.": "Le contrôle de {tool} date de {age} : ce contrôle plus récent est affiché.",
    "Google only": "Google uniquement", "Bing Webmaster": "Bing Webmaster", "Yandex Webmaster": "Yandex Webmaster",
    "{engine} isn't checked: no tool can search it.": "{engine} n'est pas contrôlé : aucun outil ne peut y chercher.", "Connect one in Settings, then press Refresh.": "Connectez-en un dans les réglages, puis appuyez sur Actualiser.",
    "It will be skipped.": "Il sera ignoré.", "Includes other spellings of it, such as without accents.": "Inclut d'autres orthographes, par exemple sans accents.",
    "You already track “{kw}”.": "Vous suivez déjà « {kw} ».", "Track this spelling too": "Suivre aussi cette orthographe",
    "No tool can search Yandex, so it was skipped.": "Aucun outil ne peut chercher sur Yandex : il a été ignoré.", "No tool can search Bing, so it was skipped.": "Aucun outil ne peut chercher sur Bing : il a été ignoré.",

    // Fix-all 2026-12-05 (SEO-expert test): sure positions only in Top 3 / Top 10, check age on the cards, Tools disagree in the cell.
    "Newest check just now": "Dernier contrôle à l'instant", "Newest check {age} ago": "Dernier contrôle il y a {age}", "only when sure": "seulement si sûr",
    "Counted only when sure: the main tool's check is under 14 days old, two tools agree, or Search Console's average is within 5 places.": "Compté seulement si sûr : le contrôle de l'outil principal a moins de 14 jours, deux outils sont d'accord, ou la moyenne Search Console est à 5 places près.",
    "Tools disagree: {a} · {b}. Nothing settles it yet, so it isn't counted in Top 3 or Top 10.": "Les outils ne sont pas d'accord : {a} · {b}. Rien ne tranche encore, donc il n'est pas compté dans le Top 3 ni le Top 10.",
    "Same search as {list}: only accents or capitals differ.": "Même recherche que {list} : seuls les accents ou les majuscules changent.",
    "Change is empty on {n} of {m} keywords: no earlier check by the same tool to compare with. It fills in from the next check with {tool}, the main tool.": "La variation est vide pour {n} mots-clés sur {m} : aucun contrôle précédent avec le même outil pour comparer. Elle se remplit dès le prochain contrôle avec {tool}, l'outil principal.",
    "Change is empty on {n} of {m} keywords: no earlier check by the same tool to compare with. Pick a main tool in Settings so every check compares with the last one.": "La variation est vide pour {n} mots-clés sur {m} : aucun contrôle précédent avec le même outil pour comparer. Choisissez un outil principal dans les réglages pour que chaque contrôle se compare au précédent.",
    "Nothing to compare": "Rien à comparer", "Searching inside {chip}": "Recherche dans {chip}", "Search all keywords": "Chercher dans tous les mots-clés", "No tool can search Google, so it was skipped.": "Aucun outil ne peut chercher sur Google : il a été ignoré.",
  };
  Object.keys(fr).forEach((word) => { if (window.FR[word] === undefined) window.FR[word] = fr[word]; });

  if (!window.BOOT?.served) return; // a plain file: the sample stays, and nothing below runs

  window.KEYWORDS = []; // a sample row must never show or count on a real server
  const sampleConnections = window.CONNECTIONS;
  window.TOOLS = [];
  sampleConnections.forEach((c) => { if (c.group === "serp") { c.status = c.auth === "none" || c.auth === "browser" ? "nokey" : "off"; c.last4 = ""; c.sites = "all"; c.note = ""; } });

  const ENGINES = [["google", "Google"], ["bing", "Bing"], ["yandex", "Yandex"]];
  const OWN_TOOL = { google: "Search Console", bing: "Bing Webmaster", yandex: "Yandex Webmaster" };
  /* Why Search Console's average and our check differ (expert test 2026-12-05: 36.7 beside #7 looked like a bug). Said
     wherever the two sit side by side: the Positions table's two headings and the keyword panel. */
  const TWO_SOURCES = "Why two numbers: our check is one search, from one country and one device, on one day. Search Console averages every search that showed you, over all countries, devices and pages, across several days.";
  const CONN_ID = { "Bright Data": "brightdata", SerpApi: "serpapi", HasData: "hasdata", Searlo: "searlo", Semscraper: "semscraper-serp", SearXNG: "searxng", "Browser on this Mac": "browser" };
  let UI, t, esc, icon, num, dec, status, logo, $, $$, state;
  const K = {
    data: null, error: "", loading: false, stale: true, tools: null, order: {}, settings: {}, selected: new Set(), queries: {},
    runs: new Map(), orderEngine: "google", panel: null, refresh: null, browserMissing: false,
    wantOpen: null, qsort: null, // a keyword named in the address; the Queries table's sorted heading
    allPages: false, shownList: null, // picks kept on every page after "Select all N keywords"; the list the table last drew
  };
  const fill = (words, n) => t(words).replace("{n}", n);
  /* The keyword key, as the server's store.keyword_key: any case, any spacing, any Latin accent. "cafe" is "café". */
  const kwKey = (value) => TP.fold(String(value ?? "").normalize("NFKC")).replace(/œ/g, "oe").replace(/æ/g, "ae").replace(/\s+/g, " ").trim();
  /* How a keyword moved between two like-for-like checks (rankings.movement): up, down, same, lost (fell out of the depth
     checked), new (came into it), out (out both times), or null when there's nothing to compare. */
  const GAINS = ["up", "new"], DROPS = ["down", "lost"];
  // "Lost" / "New" for a keyword's move: their own keys, as the shared French list has "Perdus" / "Nouveaux" for links.
  const moveWord = (kind) => t(kind === "lost" ? "Lost|move" : "New|move").split("|")[0];
  const goesUp = (view) => GAINS.includes(view?.move), goesDown = (view) => DROPS.includes(view?.move);
  // +1 entered the top 10, −1 left it: the server's rankings.top10_step, on the rows this screen shows.
  const top10Step = (view) => {
    if (!view?.move) return 0;
    const now = view.main?.p, was = view.was, inNow = Boolean(now) && now <= 10, inThen = was !== null && was !== undefined && was <= 10;
    return (inNow && !inThen ? 1 : 0) - (inThen && !inNow ? 1 : 0);
  };
  const OLD_DAYS = 14; // store.MAIN_MAX_AGE_DAYS
  /* A position the app is sure of (rankings.trust_of): the main tool's fresh check, two tools agreeing, or Search Console
     roughly agreeing. Only these count in Top 3 and Top 10, chips and cards alike (SEO-expert test C2, 2026-12-05). */
  const sureOf = (e) => (row) => { const v = row.engines?.[e] || {}; return v.main?.status === "ok" && v.trust ? v.main.p : null; };
  const TOP_RULE = "Counted only when sure: the main tool's check is under 14 days old, two tools agree, or Search Console's average is within 5 places.";
  // The newest check's age on this engine, for the cards ("Newest check 23 d ago"): stale numbers say so where they're read.
  const newestAge = (rows, e) => rows.reduce((n, r) => { const a = r.engines?.[e]?.main?.age_days; return a === null || a === undefined ? n : n === null ? a : Math.min(n, a); }, null);
  const checkedAgo = (days) => (days === null ? "" : days * 1440 < 2 ? t("Newest check just now") : t("Newest check {age} ago").replace("{age}", age(days)));
  const cardAge = (rows, e) => { const a = newestAge(rows, e); return { checkedAgo: checkedAgo(a), checkedOld: a !== null && a > OLD_DAYS }; };
  /* The simpler screens (plan-seo-command-center-simplify-screens-like-mickaz.md, section 2, Keywords), only with ?simple=1:
     - the head: "Search Console, through 10 Nov · Last check 29 min with SerpApi", the screen's sentence behind its (i);
     - the engine tabs (page tabs) with Positions · By bucket · Queries at their end, above the four number cards (UI.card),
       because the cards follow the engine;
     - one row: Search keywords, the eight chips, then Filter (data-tt-slot) and a ⋯ that shows Compact rows and Columns;
     - the table: Trend off by default (Columns turns it on; the panel has the history), Scraped results as the badge only
       (the tool, when every row shares it, and the ages are said once under the table), no Check deeper in rows (the panel
       has it), the keyword as text: the whole row opens the panel (a click, Enter on the focused row), ↑ ↓ move while open;
     - Keyword ideas at the top of the Add keywords panel, its Add putting the words in the panel's list;
     - the rows and tools load through SCREEN_DATA (screen-data.js), so the warm-up can fetch them before Keywords opens.
     With the switch off, every line below draws what it drew before. */
  const simple = () => Boolean(UI?.simple?.());
  // The new design (Cobalt, ocean-keywords-pages.js) draws the top of the screen: its number cards, the ladder, the biggest moves.
  const ocean = () => (document.documentElement.dataset.brand === "ocean" && window.OceanKP) || null;
  /* Both tables page and search the way every long table does (table-pages.js): TP keeps the search, the page and the size. */
  const KW_PAGES = "kw", Q_PAGES = "kwq";
  const kwPages = () => TP.state(KW_PAGES);
  const api = (...args) => window.COMP.api(...args);
  const mine = (run) => Boolean(run) && (!run.by || run.by === window.BOOT.user?.name);
  const engineOf = () => (state.engine === "all" ? "google" : state.engine);
  const name = (id) => ENGINES.find(([e]) => e === id)?.[1] || id;
  // A tool or engine by its logo alone where its name would repeat on every row: the name is the tooltip and what a screen reader says.
  const logoMark = (id, label, size = 16) => `<span class="kw-logo" role="img" data-tip="${esc(label)}" aria-label="${esc(label)}">${logo(id, size)}</span>`;
  // The green OK on every normal row is a tick; Suspect result, Unverified and Failed keep their words, so they stand out.
  /* A brand that is the only label of a heading or a card line: its logo and its name, both shown (brand names decision,
     2026-11-12). brand-mention keeps brands.js from folding the name into the logo again. */
  const LOGO_ID = { Google: "google", Bing: "bing", Yandex: "yandex", "Search Console": "searchconsole", "Bing Webmaster": "bing", "Yandex Webmaster": "yandex" };
  const brandLabel = (label) => `<span class="brand-mention kw-brand">${logo(LOGO_ID[label] || label, 14)}<span>${esc(t(label))}</span></span>`;
  /* A page address that breaks only after a slash: the scheme and host stay on one line (a hyphen in a host isn't a place to wrap). */
  const pageAddress = (url) => {
    const m = String(url).match(/^([a-z]+:\/\/[^/]+)(.*)$/i);
    const shown = m ? `<span class="nowrap">${esc(m[1])}</span>${esc(m[2]).replace(/\//g, "/<wbr>")}` : esc(url);
    return PageLink.html(url, { text: "\u0001", title: "" }).replace("\u0001", shown);
  };
  const okMark = () => `<span class="status good kw-ok" role="img" title="${esc(t("OK"))}" aria-label="${esc(t("OK"))}">${icon("check")}</span>`;
  const token = () => (crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random().toString(36).slice(2)}abc`).replace(/-/g, "");

  // "just now" is the first two minutes only; then minutes, hours, days.
  const age = (days) => {
    if (days === null || days === undefined) return t("never");
    const minutes = days * 1440;
    if (minutes < 2) return t("just now");
    if (minutes < 60) return `${Math.round(minutes)} min`;
    if (days < 1) return `${Math.max(1, Math.round(days * 24))} h`;
    return `${Math.round(days)} ${state.lang === "fr" ? "j" : "d"}`;
  };
  // The other pages of mine that show for a keyword (Search Console's, then any our last Google check found): the panel lists
  // them, and the Two pages chip finds the keywords that have them. The row keeps only a small mark (Track C, 2026-11-20).
  const otherPages = (row) => (row.pages || []).filter((p) => !/\?/.test(p.url) && (!row.page || p.url.replace(/\/$/, "") !== row.page.replace(/\/$/, "")));
  const shortPath = (url) => { try { const u = new URL(url); return decodeURI(u.pathname + u.search) || "/"; } catch { return url || ""; } };
  const allRows = () => { const host = UI.siteHostPicked(); return (K.data?.rows || []).filter((row) => !host || row.site === host); };
  /* An engine nothing is known about is never named on the screen (owner, 2026-11-24: Bing and Yandex were two tabs of
     "Not checked" rows). Google always shows; another engine shows once one of these keywords has a check on it or a number
     from its webmaster tool. The Refresh dialog still offers an engine a connected tool can search: that is how it starts. */
  const engineKnown = (e) => allRows().some((row) => { const v = row.engines?.[e]; return Boolean(v && (v.main || v.away?.length || (v.own !== null && v.own !== undefined))); });
  const shownEngines = () => ENGINES.filter(([e]) => e === "google" || engineKnown(e));
  const offeredEngines = () => ENGINES.filter(([e]) => e === "google" || engineKnown(e) || (K.tools || []).some((tool) => tool.connected && (tool.engines || []).includes(e)));
  const engineTabs = () => { const shown = shownEngines(); return shown.length > 1 ? [...shown, ["all", t("All engines")]] : []; };
  // A tab that is no longer there (a saved link to ?engine=yandex, or the last site had Bing and this one hasn't): Google.
  const keepEngineShown = () => { if (!engineTabs().some(([id]) => id === state.engine)) state.engine = "google"; };
  /* What the Keyword ideas card needs from here: the words already tracked, and the country and language used most. */
  const mostUsed = () => {
    const counts = new Map();
    allRows().forEach((r) => { const key = `${r.country || ""}|${r.language || ""}`; counts.set(key, (counts.get(key) || 0) + 1); });
    const [country = "", language = ""] = ([...counts].sort((a, b) => b[1] - a[1])[0]?.[0] || "|").split("|");
    return { country: country.toUpperCase(), language };
  };
  const ideasCard = () => {
    if (!window.LV?.ideasCard) return "";
    // The exact spelling (any case): another spelling of a tracked keyword can still be added, Google ranks them apart.
    return window.LV.ideasCard({ tracked: new Set(allRows().map((r) => r.keyword.toLowerCase())), market: mostUsed() });
  };

  // ---- loading --------------------------------------------------------------------------------
  async function loadTools(given = null) {
    const answer = given || await api("GET", "tools");
    K.tools = answer.tools; K.order = answer.order; K.settings = answer.settings; K.browserMissing = answer.browser_missing;
    K.aiFirst = answer.first_for_ai || {}; K.aiFirstWhy = answer.first_for_ai_why || "";
    syncSettings();
    return answer;
  }

  /* The main tool (owner's ask, 2026-11-13): every ranking in the app is its result; it goes first in each engine's order.
     When it has none for a keyword yet, the next tool's shows, with its name; the others stay in the keyword's details. */
  const mainOnly = () => (K.settings?.main_only === "1" && K.settings.main_tool) || ""; // the one tool allowed (owner, 2026-12-24), or ""
  const mainToolPicker = () => {
    const main = K.settings?.main_tool || "";
    const usable = (K.tools || []).filter((tool) => tool.connected || tool.auth === "none" || tool.auth === "browser" || tool.name === main);
    const opts = [`<option value="">${esc(t("None: the order below"))}</option>`, ...usable.map((tool) => `<option value="${esc(tool.name)}"${tool.name === main ? " selected" : ""}>${esc(tool.name)}</option>`)];
    const tip = UI.tip(t("Every ranking in the app comes from this tool. If it hasn't checked a keyword yet, the next tool in the order is shown, with its name. The other tools' results are in each keyword's details."));
    const chosen = (K.tools || []).find((tool) => tool.name === main);
    const off = chosen?.always_paid && !chosen.paid_on ? `<span class="small sec" id="kwr-main-paid-off">${icon("triangle-alert", "warn")} ${esc(t(mainOnly() ? "{tool}'s paid use is off, so your keywords aren't checked." : "{tool}'s paid use is off, so the next tool in the order checks instead.").replace("{tool}", main))} <button type="button" class="link-btn" id="kwr-main-paid-on" data-tool="${esc(main)}">${t("Switch it on")}</button></span>` : "";
    const only = main ? `<div class="small" style="flex-basis:100%;display:flex;align-items:center;gap:8px;margin:0 0 4px"><label class="opt"><input type="checkbox" class="chk" style="margin:0" id="kwr-main-only"${mainOnly() ? " checked" : ""}>${t("Use only this tool")}</label>${UI.tip(t("New keywords and automatic refreshes use the main tool and nothing else. If it stops, they wait. You can still pick another tool with Choose tools in Refresh."))}</div>` : "";
    const cap = K.settings?.auto_check_limit ?? "0";
    const capTip = UI.tip(t("What the automatic Daily and Weekly checks may spend in paid searches each month, for all sites together. Free searches always go first. 0: free searches only."));
    const capField = `<label class="kwr-auto-cap small" style="flex-basis:100%;display:flex;align-items:center;gap:8px;margin:0 0 4px;flex-wrap:wrap"><b>${t("Automatic checks: monthly limit")}</b><span>$</span><input id="kwr-auto-cap" class="input" type="number" min="0" max="1000" step="0.5" inputmode="decimal" value="${esc(String(Number(cap)))}" style="width:90px">${capTip}</label>`;
    return `<label class="kwr-main-tool small" style="flex-basis:100%;display:flex;align-items:center;gap:8px;margin:8px 0 4px;flex-wrap:wrap"><b>${t("Main tool")}</b><select id="kwr-main-tool" class="select" style="width:auto">${opts.join("")}</select>${tip}</label>${only}${off ? `<p style="flex-basis:100%;margin:0 0 4px">${off}</p>` : ""}${capField}`;
  };

  /* Settings draws the search tools from window.TOOLS and window.CONNECTIONS, so the real numbers go there. */
  function syncSettings() {
    const order = K.order[K.orderEngine] || [];
    const place = (tool) => { const at = order.indexOf(tool.name); return at < 0 ? order.length : at; };
    window.TOOLS = [...K.tools].sort((a, b) => place(a) - place(b)).map((tool) => ({
      name: tool.name, left: tool.left, of: tool.of, refills: tool.refills, engines: tool.engines, connected: tool.connected, paidPer: tool.paid_per, price: tool.price, manualOnly: tool.manual_only, paidOn: tool.paid_on,
    }));
    K.tools.forEach((tool) => {
      const c = sampleConnections.find((x) => x.tool === tool.name);
      if (!c) return;
      const keyless = tool.auth === "none" || tool.auth === "browser";
      c.status = keyless ? "nokey" : !tool.connected ? "off" : tool.last_error ? "failing" : "ok";
      c.since = ""; c.last4 = tool.last4 ? tool.last4.replace("…", "") : ""; c.zone = tool.zone || ""; c.sites = "all"; c.error = tool.last_error || "";
      if (tool.name === "HasData") c.desc = "Checks rankings on Google and Bing";
      if (tool.name === "Searlo") c.desc = "Checks rankings on Google";
      c.note = keyless && tool.auth === "browser" && K.browserMissing ? "The browser backup needs Playwright. Install it: .venv/bin/pip install playwright" : "";
      if (tool.auth === "browser") c.country = K.settings.mac_country || "";
    });
  }

  async function load() {
    if (K.loading) return;
    K.loading = true;
    try {
      // The simpler screens: through SCREEN_DATA, so an answer the warm-up fetched shows at once. Only the first load may use
      // a held answer; every later one follows a change (a Refresh, keywords added, Stop tracking), so it asks again.
      const held = window.SCREEN_DATA?.on?.() ? { fresh: Boolean(K.loadedOnce) } : null;
      const [data] = held
        ? await Promise.all([window.SCREEN_DATA.get("rankings", held), window.SCREEN_DATA.get("tools", held).then((answer) => loadTools(answer))])
        : await Promise.all([api("GET", "rankings"), loadTools()]);
      K.loadedOnce = true;
      K.data = data; K.error = ""; K.stale = false;
      loadAuto();
      // New keywords wait for their first free check: ask again every few seconds until each has a result.
      clearTimeout(K.checkingPoll);
      if (data.rows.some((row) => row.checking)) K.checkingPoll = setTimeout(() => { K.stale = true; if (state.route === "keywords" && !K.loading) load(); }, 4000);
      const live = new Set(data.rows.map((row) => row.id));
      [...K.selected].forEach((id) => { if (!live.has(id)) K.selected.delete(id); });
    } catch (err) { K.error = err.message; K.stale = false; }
    K.loading = false;
    if (state.route === "keywords" || state.route === "settings") UI.render({ keepScroll: true });
    openWanted();
    if ($("#cmdk")?.open) $("#cmd-input")?.dispatchEvent(new Event("input", { bubbles: true })); // ⌘K opened before the keywords came
  }

  /* ---- Automatic checks with the main tool (owner, 2026-12-07) ---------------------------------------------------------
     A site's keywords checked Daily or Weekly by the main tool, a keyword's own choice over its site's, and a monthly dollar
     limit for paid searches (seo/serp/auto_main.py). Only for one site at a time: at All sites the line isn't shown. */
  const AUTO_WORD = { off: "Off", daily: "Daily", weekly: "Weekly" };
  async function loadAuto() {
    const siteId = UI.siteIdPicked?.() || null;
    K.autoAsked = siteId; // asked once per site picked: the line comes back after a site change, and a failure doesn't loop
    if (!siteId || !(await window.COMP?.isServer?.())) { K.auto = null; return; }
    try { K.auto = { siteId, ...(await api("GET", `keywords/auto?site_id=${siteId}`)) }; } catch { K.auto = null; }
    if (state.route === "keywords" && (UI.siteIdPicked?.() || null) === siteId) UI.render({ keepScroll: true });
  }
  const autoFor = (row) => (K.auto && K.auto.siteId === (UI.siteIdPicked?.() || null) ? K.auto.choices?.[String(row.keyword_id)] : undefined);
  function autoLine() {
    const picked = UI.siteIdPicked?.() || null;
    if (picked && K.autoAsked !== picked) queueMicrotask(loadAuto); // another site picked in the menu
    const a = K.auto;
    if (!a || a.siteId !== (UI.siteIdPicked?.() || null)) return "";
    const seg = `<span class="seg kw-auto-seg" role="group" aria-label="${esc(t("Automatic check"))}">${["off", "daily", "weekly"].map((id) => `<button type="button" data-kw-auto="${id}" aria-pressed="${a.site === id}">${t(AUTO_WORD[id])}</button>`).join("")}</span>`;
    const bits = [];
    if (!a.main_tool) bits.push(`<span>${icon("triangle-alert", "warn")} ${esc(t("Choose a main tool first: automatic checks use it."))}</span>`);
    else {
      bits.push(esc(t("with {tool}").replace("{tool}", a.main_tool)));
      if (a.own_choice) bits.push(esc(t(a.own_choice === 1 ? "1 keyword has its own choice" : "{n} keywords have their own choice").replace("{n}", num(a.own_choice))));
      bits.push(a.limit > 0 ? esc(t("{spent} of {limit} spent this month").replace("{spent}", `$${a.spent.toFixed(2)}`).replace("{limit}", `$${a.limit.toFixed(2)}`)) : esc(t("free searches only")));
      if (a.last_run?.at) bits.push(esc(t("last run {when}").replace("{when}", UI.fmtDateOnly(a.last_run.at))));
    }
    const tip = UI.tip(t("Daily or Weekly: the main tool checks this site's keywords again by itself, once a day at most. A keyword can have its own choice: select it, then Automatic check. Free searches go first; paid ones only within the monthly limit set beside Main tool."));
    return `<div class="kw-auto-line small"><b>${t("Automatic check")}</b>${seg}${tip}<span class="sec">${bits.join(" · ")}</span></div>`;
  }
  async function setAuto(body, path = "keywords/auto") {
    const siteId = K.auto?.siteId;
    if (!siteId) return null;
    const answer = await api("PUT", `${path}?site_id=${siteId}`, body);
    const status = answer.status || answer;
    K.auto = { ...K.auto, ...status, siteId, choices: answer.choices || K.auto.choices };
    return answer;
  }

  // ---- table cells ----------------------------------------------------------------------------
  const UNSURE = "This check couldn't read every result, so it can't say whether you're there";
  /* Why a check is suspect (store.suspect_why): another tool's page backed by a third check, or a page about another query.
     Such a check never gives the shown position; it stays in the panel, greyed, with this reason. */
  const whyText = (why) => {
    if (!why) return "";
    if (why.kind === "cross") return t("Other tools saw other sites: fewer than {n} of its top 10 in common with {tool} ({day}).").replace("{n}", why.sites).replace("{tool}", t(why.tool)).replace("{day}", UI.fmtDateOnly(why.day));
    if (why.kind === "query") return t("Its page showed results for \u201c{query}\u201d, not for this keyword.").replace("{query}", why.query);
    return "";
  };
  const suspectMark = (x) => {
    const why = whyText(x.why);
    return `${status("warn", t("Suspect result"))}${why ? `<span class="second kw-why">${esc(why)}</span>` : ""}`;
  };
  /* "Not ranked" is a check that read every result and didn't find you: never a keyword not checked yet, or one whose only check is suspect. */
  const notRanked = (view) => view.main?.status === "ok" && !view.main.p;
  function posBadge(view) {
    // A suspect check's position is greyed: it was found there, but on a page the other tools didn't see.
    if (view.p && view.status === "suspect") return `<span class="pos pos-suspect" role="img" data-tip="${esc(whyText(view.why) || t("Suspect result"))}" aria-label="#${view.p}, ${esc(t("Suspect result"))}">#${view.p}</span>`;
    if (view.p) return `<span class="pos ${view.p <= 3 ? "pos-top3" : view.p <= 10 ? "pos-top10" : ""}">#${view.p}</span>`;
    if (view.status === "suspect") { // it couldn't read every result, so it never says "not in the top 10"
      const unsure = whyText(view.why) || t(UNSURE);
      return `<span class="pos pos-none" role="img" data-tip="${esc(unsure)}" aria-label="${esc(unsure)}">?</span>`;
    }
    const words = `${t("Not in top")} ${view.depth}`;
    return `<span class="pos pos-none" role="img" data-tip="${esc(words)}" aria-label="${esc(words)}">&gt;${view.depth}</span>`;
  }
  const flagged = (view) => (view.status === "suspect" ? `<span class="warn" role="img" data-tip="${t("Suspect result")}" aria-label="${t("Suspect result")}">${icon("shield-question")}</span>` : "");
  /* A ranking's tool logo shows only when it isn't the main tool's (owner, 2026-12-04): the main tool is the default, so
     its logo said nothing; another tool's logo is the one thing worth seeing. Without a main tool, every logo stays. */
  const notMain = (tool) => !K.settings?.main_tool || tool !== K.settings.main_tool;
  const toolMark = (tool) => (notMain(tool) ? logoMark(tool, t(tool)) : "");
  const line = (view, extra = "") => `<span class="res-line">${toolMark(view.tool)}${posBadge(view)}${flagged(view)}${extra}<span class="res-meta">· ${age(view.age_days)}</span></span>`;

  /* "Tools disagree", and what settled it: a third tool siding with the one shown, or nothing (both answers are then shown). */
  function disagreeMark(view) {
    const d = view.disagree;
    if (!d) return "";
    const said = `${t("Tools disagree")}: ${d.tools.map((x) => t(x)).join(" / ")}, ${d.diff}`;
    const why = d.backed_by?.length ? t("{tool} sides with the one shown.").replace("{tool}", d.backed_by.map((x) => t(x)).join(", ")) : d.also ? t("No third tool to settle it: both answers shown.") : "";
    const words = why ? `${said}. ${why}` : said;
    return `<span class="warn" role="img" data-tip="${esc(words)}" aria-label="${esc(words)}">${icon("triangle-alert")}</span>`;
  }

  function scrapedCell(row, e) {
    const view = row.engines[e];
    if (!view.main) {
      // A result from another place: the place only, "Not compared with <country>" in the line's tooltip.
      if (view.away.length) return `<span class="res"><span class="muted small">${t("Not checked")}</span>${view.away.slice(0, 1).map((a) => `<span class="res-line" data-tip="${esc(`${t("Not compared with")} ${UI.countryName(row.country) || row.country}`)}"><span class="sr">${esc(`${t("Not compared with")} ${UI.countryName(row.country) || row.country}`)}</span>${logo(a.tool, 16)}${posBadge(a)}<span class="res-meta">${esc(UI.countryName(a.location) || a.location || "?")}</span></span>`).join("")}</span>`;
      if (row.checking?.engine === e) return checkingCell(row);
      return `<span class="muted small kw-unchecked">${t("Not checked")}</span>`;
    }
    // Tools that disagree with nothing to settle them: the cell says so, never a confident "#1" (SEO-expert test C2,
    // 2026-12-05). Both numbers are in its tooltip, for screen readers too, and in the panel.
    if (view.disagree?.also) {
      const place = (x) => (x.p ? `#${x.p}` : `>${x.depth}`);
      const both = `${t(view.main.tool)} ${place(view.main)} · ${t(view.disagree.also.tool)} ${place(view.disagree.also)}`;
      const badge = `<span class="pos pos-disagree" role="img" tabindex="0" data-tip="${esc(both)}" aria-label="${esc(`${t("Tools disagree")}: ${both}`)}">${icon("triangle-alert")}${t("Tools disagree")}</span>`;
      if (simple()) return `<span class="res"><span class="res-line">${badge}${oldMark(view.main)}</span></span>`;
      const others = [...view.suspects.slice(-1), ...view.others.filter((x) => x.check_id !== view.disagree.also.check_id)].slice(0, 1).map((x) => line(x)).join("");
      return `<span class="res"><span class="res-line">${badge}<span class="res-meta">· ${age(view.main.age_days)}</span>${oldMark(view.main)}</span>${others}</span>`;
    }
    const differs = disagreeMark(view);
    // Tools that disagree with no third tool to settle it (rankings.engine_view, store.settle): both answers, side by side.
    const also = view.disagree?.also ? `<span class="pos-also"><span class="pos-sep" aria-hidden="true">/</span>${K.oneTool ? "" : toolMark(view.disagree.also.tool)}${posBadge({ ...view.disagree.also, status: "ok" })}</span>` : "";
    // The simpler screens: the badge only (and its warnings). The tool's logo stays when the rows don't all share one tool;
    // the age, the other tools and Check deeper are in the panel, and the ages are said once under the table.
    if (simple()) return `<span class="res"><span class="res-line">${K.oneTool && !also ? "" : toolMark(view.main.tool)}${posBadge(view.main)}${flagged(view.main)}${also}${differs}${oldMark(view.main)}</span></span>`;
    const shownAlso = view.disagree?.also?.check_id;
    const rest = [...view.suspects.slice(-1), ...view.others.filter((x) => x.check_id !== shownAlso)].slice(0, 2).map((x) => line(x)).join("");
    const deeper = view.main.p || view.main.status !== "ok" || also ? "" : `<button class="link-btn" data-kwr-deeper="${esc(row.id)}" data-engine-id="${e}">${t("Check deeper")}</button>`;
    return `<span class="res">${line(view.main, also + differs + oldMark(view.main))}${rest}${deeper}</span>`;
  }

  /* A keyword just added, before its first result: which tool is on it, so the row isn't a line of dashes (rankings.py _first_checks). */
  const checkingCell = (row) => `<span class="kw-checking">${icon("refresh-cw", "spin")}<span>${row.checking.tool ? esc(t("Checking with {tool}…").replace("{tool}", t(row.checking.tool))) : t("Checking…")}</span></span>`;
  const CHANGE_WHY = { "tool changed": "Different tools: can't compare.", "depth changed": "Different depth: can't compare.", "location changed": "Different place: can't compare." };
  /* Nothing to compare on most rows (each check by another tool, or the first one): the Change column stays empty and one
     line above the table says why, instead of "— tool changed" on every row (Fable expert test 2026-12-05). */
  const noCompare = (view) => Boolean(view?.main) && (view.change === null || view.change === undefined) && !view.move;
  function changeHint(rows) {
    K.changeQuiet = false; K.changeHidden = false;
    if (state.engine === "all") return "";
    const e = engineOf(), checked = rows.filter((row) => row.engines[e]?.main);
    const none = checked.filter((row) => noCompare(row.engines[e])).length;
    if (!checked.length || none * 2 <= checked.length) return "";
    K.changeQuiet = true;
    K.changeHidden = none === checked.length; // not one row can compare: the column only takes room from the AI column
    const main = K.settings?.main_tool;
    const words = main ? t("Change is empty on {n} of {m} keywords: no earlier check by the same tool to compare with. It fills in from the next check with {tool}, the main tool.").replace("{tool}", t(main))
      : t("Change is empty on {n} of {m} keywords: no earlier check by the same tool to compare with. Pick a main tool in Settings so every check compares with the last one.");
    const lead = K.changeHidden ? `${t("No Change column yet.")} ` : "";
    return `<p class="note kw-change-hint">${icon("info")}<span>${esc(lead + words.replace("{n}", num(none)).replace("{m}", num(checked.length)))}</span></p>`;
  }
  function changeCell(view) {
    const c = view.change;
    if (c === null || c === undefined) {
      if (K.changeQuiet && noCompare(view)) return `<span class="muted" aria-label="${esc(t("Nothing to compare"))}">—</span>`;
      if (view.change_note) return `<span class="cellval"><span class="muted">—</span><span class="second" data-tip="${esc(t(CHANGE_WHY[view.change_note]))}">${esc(t(view.change_note))}<span class="sr">: ${esc(t(CHANGE_WHY[view.change_note]))}</span></span></span>`;
      if (!view.main) return `<span class="muted small kw-unchecked">${t("Not checked")}</span>`;
      const depth = view.main.depth;
      const said = (cls, word, tip, mark = "") => `<span class="${cls}" data-tip="${esc(tip)}" aria-label="${esc(`${word}: ${tip}`)}">${mark}<span class="small">${esc(word)}</span></span>`;
      if (view.move === "lost") return said("chg crit kw-move", moveWord("lost"), t("Was #{was}, now not in the top {n}.").replace("{was}", view.was).replace("{n}", depth), icon("arrow-down"));
      if (view.move === "new") return said("chg good kw-move", moveWord("new"), t("Wasn't in the top {n} last check.").replace("{n}", depth), icon("arrow-up"));
      if (view.move === "out") return said("muted kw-move", t("Still out"), t("Not in the top {n} on the last two checks.").replace("{n}", depth));
      return `<span class="muted small" data-tip="${esc(t("Only one check so far: nothing to compare yet."))}">${t("First check")}</span>`;
    }
    if (c === 0) return `<span class="kw-same" aria-label="${esc(t("No change"))}"><span aria-hidden="true">=</span><span class="small">${t("No change")}</span></span>`;
    return `<span class="chg ${c > 0 ? "good" : "crit"}" aria-label="${t(c > 0 ? "Up" : "Down")} ${Math.abs(c)}">${icon(c > 0 ? "arrow-up" : "arrow-down")}${Math.abs(c)}</span>`;
  }
  /* AI, as Mickaz reads it (owner, 2026-11-20): "AIO" when Google showed an AI Overview, and "cited" beside it when the
     site is one of its sources. A search that showed none is a quiet dash; one never read says Not checked, never "no". */
  const aiTip = (words) => `data-tip="${esc(t(words))}"`;
  const aiCell = (row) => ({
    cited: `<span class="kw-ai" ${aiTip("AI Overview shown; you're cited.")}><span class="kw-aio">${t("AIO")}</span><span class="kw-cited">${icon("check")}${t("cited")}</span><span class="sr">: ${esc(t("AI Overview shown; you're cited."))}</span></span>`,
    overview: `<span class="kw-ai" ${aiTip("AI Overview shown; other sites are cited, not you.")}><span class="kw-aio">${t("AIO")}</span><span class="sr">: ${esc(t("AI Overview shown; other sites are cited, not you."))}</span></span>`,
    none: `<span class="muted dash" role="img" ${aiTip("No AI Overview on this search.")} aria-label="${esc(t("No AI Overview on this search."))}">—</span>`,
    "not-captured": `<span class="muted small" ${aiTip("AI Overview not checked yet.")}>${t("Not checked")}<span class="sr">: ${esc(t("AI Overview not checked yet."))}</span></span>`,
  }[row.ai.state]);
  /* Volume: searches a month, with its source beside it, always. "Bing" is Bing's own searches; "File" is a file someone
     added, named in full in the tooltip and the panel ("From file: tool.csv · Oct 2026"). Never impressions. */
  const monthName = (m) => (m ? UI.fmtDay(`${m}-15`, { month: "short", year: "numeric" }) : "");
  const volSource = (v) => `${v.source === "bing" ? t("Bing searches") : t("From file: {name}").replace("{name}", v.name || "")}${v.month ? ` · ${monthName(v.month)}` : ""}`;
  function volCell(row) {
    const v = row.search_volume;
    if (!v) return `<span class="muted dash" role="img" data-tip="${esc(t("No search volume yet. Add a file or get Bing's in Volumes."))}" aria-label="${esc(t("No search volume yet. Add a file or get Bing's in Volumes."))}">—</span>`;
    const where = volSource(v);
    return `<span class="kw-vol" data-tip="${esc(where)}"><span class="tabular">${num(v.searches)}</span><span class="kw-vsrc${v.source === "bing" ? " kw-vsrc-bing" : ""}" aria-label="${esc(where)}">${v.source === "bing" ? "Bing" : esc(t("File"))}</span></span>`;
  }
  /* The row's trend (Track C): the recent positions as a small line, 1 at the top, so a line going up is a keyword going up.
     A dashed line marks where it started, so above it is better and below it worse. Search Console's daily average over its
     last 28 final days when that is the chosen source (Google only), otherwise our own checks with the same tool. */
  function sparkSvg(values) {
    const W = 84, H = 24, pad = 3;
    let lo = Math.min(...values), hi = Math.max(...values);
    if (hi - lo < 2) { const mid = (hi + lo) / 2; lo = mid - 1; hi = mid + 1; }
    const x = (i) => pad + (values.length === 1 ? 0 : (i / (values.length - 1)) * (W - pad * 2));
    const y = (v) => pad + ((v - lo) / (hi - lo)) * (H - pad * 2); // a smaller position (better) sits higher
    const path = values.map((v, i) => `${i ? "L" : "M"}${x(i).toFixed(1)},${y(v).toFixed(1)}`).join("");
    const last = values.length - 1;
    return `<svg class="kw-spark-svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" aria-hidden="true"><line class="kw-spark-start" x1="${pad}" x2="${W - pad}" y1="${y(values[0]).toFixed(1)}" y2="${y(values[0]).toFixed(1)}"/><path class="kw-spark-line" d="${path}"/><circle class="kw-spark-end" cx="${x(last).toFixed(1)}" cy="${y(values[last]).toFixed(1)}" r="2.6"/></svg>`;
  }
  function trendCell(row, view, e) {
    const gsc = e === "google" && kwbSource() === "gsc";
    const values = gsc ? (row.gsc_daily || []).map((x) => x.p) : (view.trend || []).map((x) => x.p);
    // Lost / New say why a keyword counts as Down or Up (the one rule, seo/serp/moves.py): a tag beside the line, its reason in the tip.
    const kind = gsc ? row.gsc_move?.kind : view.move;
    const why = kind === "lost" ? t(gsc ? "shown in the first 7 days, not at all in the last 7." : "found on the check before, not in the top {n} now.").replace("{n}", view.main?.depth || "") : kind === "new" ? t(gsc ? "not shown in the first 7 days, shown in the last 7." : "not in the top {n} on the check before, found now.").replace("{n}", view.main?.depth || "") : "";
    const tag = why ? `<span class="kw-trend-tag ${kind === "lost" ? "down" : "up"}">${esc(moveWord(kind))}</span>` : "";
    if (values.length < 2) {
      const none = t(gsc ? "No Search Console position in the last 28 days." : "Needs 2 checks, same tool");
      const tip = why ? `${moveWord(kind)}: ${why}` : none;
      return why ? `<span class="kw-trend-tag ${kind === "lost" ? "down" : "up"}" role="img" data-tip="${esc(tip)}" aria-label="${esc(tip)}">${esc(moveWord(kind))}</span>`
        : `<span class="muted dash" role="img" data-tip="${esc(tip)}" aria-label="${esc(tip)}">—</span>`;
    }
    const a = values[0], b = values[values.length - 1];
    // The move the chips count: Search Console's first 7 days against its last 7, 1 place or more; our checks' last two.
    const m = gsc ? row.gsc_move : null;
    const moved = gsc ? (m && (m.kind === "up" || m.kind === "down") ? m.places : 0) : Math.round((a - b) * 10) / 10;
    const from = gsc ? t("Search Console, {n} days").replace("{n}", "28") : t("Our checks");
    const said = why ? ` ${moveWord(kind)}: ${why}` : moved ? ` (${t(moved > 0 ? "Up" : "Down")} ${dec(Math.abs(moved))})` : "";
    const words = `${from}: ${t("{a} → {b}").replace("{a}", dec(a)).replace("{b}", dec(b))}.${said} ${t("Higher on the line is better.")}`;
    return `<span class="kw-trend"><span class="kw-spark ${moved > 0 || kind === "new" ? "up" : moved < 0 || kind === "lost" ? "down" : ""}" role="img" data-tip="${esc(words)}" aria-label="${esc(words)}">${sparkSvg(values)}</span>${tag ? tag.replace("<span ", '<span aria-hidden="true" ') : ""}</span>`;
  }
  /* Google: the position in the keyword's own country when Search Console has it, on one line with the country's flag.
     The all-countries average then has its own column (K.worldCol, worldCell), so each row stays one line high (2026-11-13). */
  const localOf = (row, e) => { const local = e === "google" ? row?.own_country : null; return local && local.position !== null && local.position !== undefined ? local : null; };
  // With the All countries column folded into Columns (Track C: Volume and the trend took its room), its number is the
  // tooltip of this cell, so it's one pointing away.
  const worldTip = (view) => (K.worldCol && !K.showWorld && view.own !== null && view.own !== undefined ? `${t("All countries")}: ${dec(Math.round(view.own * 10) / 10)}` : "");
  const ownCell = (view, row = null, e = "") => {
    const local = localOf(row, e), tip = worldTip(view);
    if (local) return `<span class="nowrap"${tip ? ` data-tip="${esc(tip)}"` : ""}><span class="tabular">${dec(local.position)}</span> ${UI.flag(local.country)}</span>`;
    if (K.worldCol) { const why = [t("No Search Console data in the keyword's country."), tip].filter(Boolean).join(" "); return `<span class="muted dash" role="img" data-tip="${esc(why)}" aria-label="${esc(why)}">—</span>`; }
    return view.own === null || view.own === undefined
      ? `<span class="muted dash" data-tip="${esc(t("Not connected for this site, or no data for this keyword."))}" aria-label="${esc(t("Not connected for this site, or no data for this keyword."))}" role="img">—</span>`
      : `<span class="tabular">${dec(Math.round(view.own * 10) / 10)}</span>`;
  };
  const worldCell = (view) => (view.own === null || view.own === undefined ? `<span class="muted dash">—</span>` : `<span class="tabular">${dec(Math.round(view.own * 10) / 10)}</span>`);

  /* Each engine's own numbers only (2026-11-17): Google's impressions are Search Console's, Bing's and Yandex's their own
     webmaster tools'. The AI column and Search Console's pages are Google's, so other tabs leave them out. */
  const impressionsOf = (row, e = "google") => (e === "google" ? row.impressions ?? row.volume ?? null : OWN_TOOL[e] ? row.engines[e]?.impressions ?? null : null);
  const hasImpressions = (e) => Boolean(OWN_TOOL[e]);
  const googleOnly = (e) => e === "google";
  const showCol = (key, e) => state.cols[key] && (key === "vol" ? hasImpressions(e) : key === "ai" ? googleOnly(e) : true);
  /* While no keyword has a search volume (no Bing key, no file), an all-dash Volume column says nothing: the Impressions column
     stands in its place, under its own name, so the table still shows demand (SEO-expert test 2026-12-05). Volume is still
     never filled with impressions. K.noVol is set in filtered(). */
  const colSv = () => state.cols.sv && !K.noVol;
  const colVol = (e) => showCol("vol", e) || Boolean(state.cols.sv && K.noVol && hasImpressions(e));
  /* The page that ranked: this engine's newest check. On Google, Search Console's most-shown page is said apart when it differs. */
  function pageCell(row, e) {
    const view = row.engines[e], url = view.main?.url || null;
    const gsc = e === "google" && row.gsc_page && (!url || row.gsc_page.replace(/\/$/, "") !== url.replace(/\/$/, "")) ? row.gsc_page : null;
    const changed = view.url_changed ? `<span class="kw-url-changed" data-tip="${esc(t("The ranking page changed since the last check."))}">${esc(t("URL changed"))}</span>` : "";
    const main = url ? PageLink.html(url, { text: shortPath(url), title: "" }) : '<span class="muted dash">—</span>';
    const most = gsc ? `<span class="second kw-gsc-page" data-tip="${esc(`${t("Most shown in Search Console")}: ${gsc}`)}"><span class="sr">${esc(t("Most shown in Search Console"))}: </span>${brandLabel("Search Console")} ${PageLink.html(gsc, { text: shortPath(gsc), title: "" })}</span>` : "";
    // Two pages: a small "+N" after the page (Track C, 2026-11-20); the panel lists the pages.
    // The tip says the number the badge shows: "+4" said "Two of your pages rank for it." (test walk 2026-11-23).
    const more = Math.max(1, otherPages(row).length), twoTip = more === 1 ? t("Two of your pages rank for it.") : t("{n} more of your pages rank for it.").replace("{n}", num(more));
    const two = e === "google" && row.two_pages ? ` <span class="kw-two" role="img" data-tip="${esc(twoTip)}" aria-label="${esc(twoTip)}">+${num(more)}</span>` : "";
    return `<td class="url-cell mono small" data-label="${t("Page")}" ${url ? `data-tip="${esc(url)}"` : ""}>${main}${changed}${two}${most}</td>`;
  }
  /* A row's check is old: amber, with its age, in simple mode too. When the main tool's check was too old and a newer one
     from another tool is shown, the badge says so (store.pick_main). */
  function oldMark(m) {
    if (!m) return "";
    if (m.passed_over) {
      const words = t("{tool}'s check is {age} old, so this newer one is shown.").replace("{tool}", t(m.passed_over.tool)).replace("{age}", age(m.passed_over.age_days));
      return `<span class="kw-age kw-age-old" role="img" data-tip="${esc(words)}" aria-label="${esc(words)}">${icon("clock")}${esc(age(m.passed_over.age_days))}</span>`;
    }
    if (!(m.old || m.age_days > OLD_DAYS)) return "";
    const words = t("Checked {age} ago.").replace("{age}", age(m.age_days));
    return `<span class="kw-age kw-age-old" role="img" data-tip="${esc(words)}" aria-label="${esc(words)}">${icon("clock")}${esc(age(m.age_days))}</span>`;
  }
  /* Up / Down for the chips and the filter: the one rule of seo/serp/moves.py (owner, 2026-11-23). With Search Console
     chosen (Google), the server's gsc_move: the trend line's first 7 days against its last 7, impression-weighted, a move
     of 1 place or more, and "lost" (shown before, not at all now) as Down, "new" as Up. Otherwise our checks' like-for-like
     move, a move in or out of the depth checked counting too. Half a place counted before 2026-11-23, and lost never did. */
  const MOVE_DIR = { up: 1, new: 1, down: -1, lost: -1 };
  // The Up and Down chips say their rule on hover and focus, on the ranking they count with.
  const moveTip = (id) => {
    if (id !== "up" && id !== "down") return "";
    const gsc = engineOf() === "google" && kwbSource() === "gsc";
    const words = t(id === "up"
      ? (gsc ? "Search Console: up 1 place or more, last 7 days against the first 7 of 28, or newly shown." : "Our checks: up 1 place or more since the check before, or newly found.")
      : (gsc ? "Search Console: down 1 place or more, last 7 days against the first 7 of 28, or lost (not shown now)." : "Our checks: down 1 place or more since the check before, or lost (not found now)."));
    return ` data-tip="${esc(words)}"`;
  };
  const topTip = (id) => (id === "top3" || id === "top10" ? ` data-tip="${esc(t(TOP_RULE))}"` : "");
  function movedOf(row, view, e) {
    if (e === "google" && kwbSource() === "gsc") return MOVE_DIR[row.gsc_move?.kind] || 0;
    return goesUp(view) ? 1 : goesDown(view) ? -1 : 0;
  }
  function passes(row, e) {
    const view = row.engines[e], p = view.main?.status === "ok" && view.trust ? view.main.p : null; // Top 3 / Top 10: sure positions only
    switch (state.filter) {
      case "top3": return p && p <= 3;
      case "top10": return p && p <= 10;
      case "up": return movedOf(row, view, e) > 0;
      case "down": return movedOf(row, view, e) < 0;
      case "none": return notRanked(view);
      case "cited": return row.ai.state === "cited";
      case "two": return row.two_pages;
      case "run": return Boolean(K.runFilter?.has(row.id));
      default: return true;
    }
  }
  /* The search box: words of the keyword, or of its site or page, ignoring case and accents. */
  /* Typing in Search keywords while a chip is on searches inside that chip: said under the search, with a way out, so the
     results don't look incomplete (Fable expert test 2026-12-05). */
  function searchScope(chips) {
    if (!kwPages().q.trim() || !state.filter || state.filter === "all") return "";
    const label = (chips.find(([id]) => id === state.filter) || [])[1];
    if (!label) return "";
    return `<p class="small sec kw-search-scope" role="status">${esc(t("Searching inside {chip}").replace("{chip}", t(label)))} · <button type="button" class="link-btn" data-filter="all">${t("Search all keywords")}</button></p>`;
  }
  const searched = (rows) => rows.filter((row) => TP.matches(KW_PAGES, row.keyword, row.page, state.site === "all" ? row.site : ""));
  function filtered() {
    const e = engineOf();
    K.worldCol = state.engine !== "all" && e === "google" && allRows().some((row) => localOf(row, e)); // read by ownCell, rowHtml and table
    K.showWorld = K.worldCol && state.cols.world !== false; // the All countries column, a Columns choice since Track C
    K.noVol = !allRows().some((row) => row.search_volume);
    const value = (row) => { const v = row.engines[e]; return { k: row.keyword, own: K.worldCol ? localOf(row, e)?.position ?? null : v.own, world: v.own, pos: v.main?.status === "ok" ? v.main.p : null, chg: v.move === "lost" ? -1000 : v.move === "new" ? 1000 : v.change, vol: impressionsOf(row, e), sv: row.search_volume?.searches ?? null }[state.sort.key]; };
    const sign = state.sort.dir === "ascending" ? 1 : -1;
    return searched(allRows()).filter((row) => passes(row, e)).sort((a, b) => {
      const x = value(a), y = value(b);
      if (x === null || x === undefined) return y === null || y === undefined ? 0 : 1; // unknowns go last, whichever way it's sorted
      if (y === null || y === undefined) return -1;
      return (typeof x === "string" ? x.localeCompare(y, UI.locale()) : x - y) * sign;
    });
  }

  /* A column heading sorts; its definition (shared-ui.js) shows on hover and on keyboard focus of the heading's button. */
  function sortHeader(key, label, align = "", sub = "", tip = "", brand = false) {
    const on = state.sort.key === key;
    const def = tip || UI.def?.(UI.defKey?.(key === "vol" ? "Impressions (28 days)" : key === "own" ? "avg position" : label)) || "";
    return `<th scope="col" class="${align}" ${on ? `aria-sort="${state.sort.dir}"` : ""}><button data-sort="${key}" ${def ? `data-tip="${esc(def)}"` : ""}><span>${brand ? brandLabel(label) : esc(label)}${sub ? `<span class="th-sub">${esc(sub)}</span>` : ""}</span>${icon(on && state.sort.dir === "ascending" ? "arrow-up" : "arrow-down")}</button></th>`;
  }

  function rowHtml(row) {
    const e = engineOf(), view = row.engines[e];
    const trend = trendCell(row, view, e);
    const cells = state.engine === "all"
      ? shownEngines().map(([id, label]) => `<td data-label="${label}">${scrapedCell(row, id)}</td>`).join("")
      : `${OWN_TOOL[e] ? `<td class="c" data-label="${OWN_TOOL[e]} · ${t(K.worldCol ? "in its country" : "avg position")}">${ownCell(view, row, e)}</td>` : ""}
         ${K.showWorld ? `<td class="c" data-label="${t("All countries")}">${worldCell(view)}</td>` : ""}
         <td data-label="${t("Our check")}">${scrapedCell(row, e)}</td>
         ${K.changeHidden ? "" : `<td class="c" data-label="${t("Change")}">${changeCell(view)}</td>`}
         ${colVol(e) ? `<td class="c" data-label="${t("Impressions (28 days)")}">${impressionsOf(row, e) === null ? '<span class="muted dash">—</span>' : e === "google" && row.other_spellings ? `<span class="tabular" data-tip="${esc(t("Includes other spellings of it, such as without accents."))}">${num(impressionsOf(row, e))}<sup class="kw-spell" aria-hidden="true">*</sup><span class="sr"> (${esc(t("Includes other spellings of it, such as without accents."))})</span></span>` : num(impressionsOf(row, e))}</td>` : ""}
         ${colSv() ? `<td class="c" data-label="${t("Volume")}">${volCell(row)}</td>` : ""}
         ${state.cols.trend ? `<td data-label="${t("Trend")}">${trend}</td>` : ""}
         ${state.cols.page ? pageCell(row, e) : ""}
         ${showCol("ai", e) ? `<td data-label="${t("AI")}">${aiCell(row)}</td>` : ""}`;
    // The keyword is a button on every screen: Tab reaches it and Enter opens the panel (expert test 2026-12-05: the simpler
    // screens drew it as text, so the keyboard never reached it). The whole row still opens the panel on a click.
    const kwName = `<button type="button" class="kw${simple() ? " kw-plain" : ""}" data-kwr-open="${esc(row.id)}" dir="auto" style="text-align:start">${esc(row.keyword)}</button>`;
    return `<tr data-kwr-row="${esc(row.id)}" class="${K.selected.has(row.id) ? "sel" : ""} ${K.panel?.id === row.id && $("#panel") ? "open" : ""}">
      <td class="chk-cell"><input type="checkbox" class="chk" data-kwr-select="${esc(row.id)}" ${K.selected.has(row.id) ? "checked" : ""} aria-label="${t("selected")}: ${esc(row.keyword)}"></td>
      <td class="head-cell">${kwName}${autoFor(row) ? ` <span class="tag kw-auto-tag" data-tip="${esc(t("Its own automatic check, over the site's"))}">${icon("clock")}${t(autoFor(row) === "off" ? "Auto off" : AUTO_WORD[autoFor(row)])}</span>` : ""}${state.site === "all" ? `<span class="second mono" dir="auto">${esc(row.site)}</span>` : ""}</td>
      ${cells}</tr>`;
  }

  function table(all) {
    K.shownList = null;
    if (!all.length && kwPages().q.trim()) return `<div class="table-wrap"><div class="empty"><h3>${t("No keyword matches.")}</h3><p dir="auto">${esc(kwPages().q.trim())}</p><button class="btn" data-kwr-search-clear>${t("Clear search")}</button></div></div>`;
    if (!all.length) return `<div class="table-wrap"><div class="empty"><h3>${t("No keyword matches")}</h3><p>${t("Try another filter.")}</p><button class="btn" data-filter="all">${t("Show all")}</button></div></div>`;
    const hint = changeHint(all); // before the rows are drawn: their Change cells read K.changeQuiet
    const view = TP.view(KW_PAGES, all), rows = view.rows;
    // A pick counts on the page it was made on, so the bar acts on what's in view. After "Select all N keywords" in the bar,
    // picks count on every page of this list (its chip, search and filters) until the selection is cleared.
    const here = new Set((K.allPages ? view.list : rows).map((row) => row.id));
    [...K.selected].forEach((id) => { if (!here.has(id)) K.selected.delete(id); });
    if (!K.selected.size) K.allPages = false;
    const e = engineOf();
    const head = state.engine === "all"
      ? shownEngines().map(([id, label]) => `<th scope="col"><span class="th-engine">${logo(id, 16)}${label}</span></th>`).join("")
      : `${OWN_TOOL[e] ? sortHeader("own", OWN_TOOL[e], "c", t(K.worldCol ? "in its country" : "avg position"), [K.worldCol ? t("Search Console's average position in the keyword's own country.") : UI.def?.(UI.defKey?.("avg position")) || "", t(TWO_SOURCES)].filter(Boolean).join(" "), true) : ""}
         ${K.showWorld ? sortHeader("world", t("All countries"), "c", t("avg position"), t("Search Console's average position across every country.")) : ""}
         ${sortHeader("pos", t("Our check"), "", "", [UI.def?.(UI.defKey?.("Scraped results")) || "", OWN_TOOL[e] ? t(TWO_SOURCES) : ""].filter(Boolean).join(" "))}${K.changeHidden ? "" : sortHeader("chg", t("Change"), "c", t("vs last check"))}
         ${colVol(e) ? sortHeader("vol", t("Impressions"), "c", e === "google" ? t("28 days") : t(OWN_TOOL[e]), e === "google" ? `${t("Search Console impressions, last 28 days. Exact volume isn't available for free.")}${K.noVol && !state.cols.vol ? ` ${t("No search volume yet, so impressions show here. Add a file or get Bing's in Volumes.")}` : ""}` : "") : ""}
         ${colSv() ? sortHeader("sv", t("Volume"), "c", t("a month"), t("Searches a month, with where the number comes from: Bing (Bing's own searches) or a file you added. Never Search Console's impressions, and never Google's volume unless the file is.")) : ""}
         ${state.cols.trend ? `<th scope="col">${t("Trend")}</th>` : ""}${state.cols.page ? `<th scope="col"><span data-tip="${esc(t("The page our check found. Search Console's most-shown page over 28 days is another one."))}">${t("Page")}</span></th>` : ""}${showCol("ai", e) ? `<th scope="col">${t("AI")}</th>` : ""}`;
    const every = rows.length > 0 && rows.every((row) => K.selected.has(row.id));
    K.shownList = { total: view.total, pageFull: every };
    const quiet = simple(), source = quiet ? sourceLine(rows) : "";
    return `<div class="ov-list">${hint}<div class="table-wrap ${state.dense ? "dense" : ""}"><table class="data" id="kw-table" aria-label="${t("Keywords")}" ${quiet ? "data-tt-own-count" : ""}>
      <thead><tr><th scope="col" class="chk-cell"><input type="checkbox" class="chk" id="kwr-select-all" ${every ? "checked" : ""} aria-label="${t("All")}"></th>${sortHeader("k", t("Keyword"))}${head}</tr></thead>
      <tbody>${rows.map(rowHtml).join("")}</tbody></table></div>${TP.footer(KW_PAGES, view, { noun: t(view.total === 1 ? "keyword" : "keywords") })}${source}</div>`;
  }
  /* The simpler screens: which tool read the rows on show, and how long ago, said once under the table ("Scraped results:
     SerpApi · 14 min – 2 d"). When they all share one tool, the rows leave its logo out (K.oneTool, read by scrapedCell). */
  function sourceLine(rows) {
    const e = engineOf(), mains = state.engine === "all" ? [] : rows.map((row) => row.engines[e]?.main).filter(Boolean);
    const tools = [...new Set(mains.map((m) => m.tool))];
    K.oneTool = tools.length === 1;
    if (!mains.length) return "";
    const ages = mains.map((m) => m.age_days).filter((a) => a !== null && a !== undefined).sort((a, b) => a - b);
    const newest = ages.length ? age(ages[0]) : "", oldest = ages.length ? age(ages[ages.length - 1]) : "";
    const when = newest === oldest ? newest : `${newest} – ${oldest}`;
    return `<p class="kw-src small muted" id="kw-src">${t("Checked by")}: ${tools.map((tool) => `<span class="kw-src-tool">${logo(tool, 14)}${esc(t(tool))}</span>`).join(", ")}${when ? ` · ${esc(when)}` : ""}</p>`;
  }

  /* The heading's box ticks the page on show; the bar offers the whole list, on every page, as Gmail does. */
  function selectionBar() {
    if (!K.selected.size) return "";
    const n = K.selected.size, list = K.shownList;
    // Offered from the first tick, since on a phone the rows are cards with no heading box to tick a whole page.
    const offer = Boolean(list) && list.total > n;
    const words = K.allPages && list && n === list.total ? fill("All {n} keywords selected", num(n)) : offer && !K.allPages && list.pageFull ? fill("{n} selected on this page", num(n)) : `${num(n)} ${t("selected")}`;
    return `<div class="selbar" id="kwr-selbar" role="region" aria-label="${t("selected")}"><b>${words}</b>${offer ? `<button class="link-btn kwr-sel-all" id="kwr-sel-all">${fill("Select all {n} keywords", num(list.total))}</button>` : ""}
      <button class="btn btn-main btn-small" id="kwr-sel-refresh">${icon("refresh-cw")}${t("Refresh")}</button>
      <button class="btn btn-small" id="kwr-sel-task">${t("Create task")}</button>
      ${K.auto && K.auto.siteId === (UI.siteIdPicked?.() || null) ? `<label class="kw-auto-pick"><span class="sr">${t("Automatic check")}</span><select class="select" id="kwr-sel-auto" style="width:auto"><option value="">${t("Automatic check…")}</option><option value="site">${t("Follow the site")}</option><option value="daily">${t("Daily")}</option><option value="weekly">${t("Weekly")}</option><option value="off">${t("Off")}</option></select></label>` : ""}
      <button class="icon-btn" id="kwr-sel-clear" aria-label="${t("Clear selection")}" data-tip="${t("Clear selection")}">${icon("x")}</button></div>`;
  }

  /* ---- Check AI Overviews for all keywords (Track C) ---------------------------------------------------------------------
     The keywords whose AI column says Not checked, on Google, checked once with the tools that read AI Overviews (Semscraper, then SerpApi),
     through the usual Refresh path: its dialog shows how many and what it uses before anything runs. Only this click starts it. */
  const aiTools = () => (K.tools || []).filter((tool) => tool.gives_ai && (tool.engines || []).includes("google"));
  const aioUnchecked = (rows) => rows.filter((row) => row.ai?.state === "not-captured");
  function aioButton(rows) {
    const n = aioUnchecked(rows).length;
    if (!n) return "";
    return `<button type="button" class="btn btn-small" id="kw-aio-all" data-tip="${esc(t("Check AI Overviews for all keywords"))}">${icon("sparkles")}${t("Check AI Overviews")}<b class="tt-count">${num(n)}</b><span class="sr"> · ${esc(t("{n} not checked").replace("{n}", num(n)))}</span></button>`;
  }
  function openAioCheck() {
    const rows = aioUnchecked(allRows()), ids = [...new Set(rows.map((row) => row.keyword_id))];
    openRefresh(ids, ["google"], 10, "ai", [], null, { count: ids.length }); // mode "ai": Semscraper first, SerpApi the fallback
  }

  /* ---- Volumes: where search volume comes from (Track C, plan item 7) ----------------------------------------------------
     Bing's own searches with the Bing key in Settings, or a file someone adds. Google Ads' own volume stays parked. */
  async function openVolumes(opener) {
    UI.openPanel(`${UI.panelHead(t("Search volume"))}<div class="panel-body"><p class="small muted">${t("Loading…")}</p></div>`, opener, { key: "kw-volumes", reopen: () => openVolumes(opener) });
    await paintVolumes();
  }
  async function paintVolumes(note = "") {
    let src;
    try { src = await api("GET", "keyword-volumes"); } catch (err) {
      if ($("#panel")) UI.setHTML($("#panel"), `${UI.panelHead(t("Search volume"))}<div class="panel-body">${UI.failCard(err.message, { title: "Couldn't load the volume sources.", retry: 'id="kw-volumes-retry"' })}</div>`);
      return;
    }
    if (!$("#panel")) return;
    K.volSrc = src;
    const siteId = UI.siteIdPicked?.() || allRows()[0]?.site_id || null;
    const running = siteId && src.bing.running_sites.includes(siteId);
    const plural = (n, one, many) => t(n === 1 ? one : many).replace("{n}", num(n));
    const bing = !src.bing.key
      ? `<p class="note">${icon("info")}<span>${t("Add the Bing Webmaster key in Settings first.")} <button type="button" class="link-btn" data-go="settings">${t("Open Settings")}</button></span></p>`
      : `<p class="small">${src.bing.keywords ? esc(plural(src.bing.keywords, "{n} keyword has a Bing volume.", "{n} keywords have a Bing volume.")) : ""}</p>
         ${running ? `<p class="note" role="status">${icon("refresh-cw", "spin")}<span>${t("Bing is being read in the background. Volumes appear as each keyword comes back.")}</span></p>`
           : `<button type="button" class="btn btn-small" id="kw-vol-bing" ${siteId ? "" : "disabled"}>${t("Get Bing volumes")}</button>`}`;
    const files = src.files.length
      ? `<ul class="kw-vol-files">${src.files.map((f) => `<li><span class="kw-vol-fname" dir="auto">${esc(f.name)}</span><span class="small muted">${esc(plural(f.keywords, "{n} keyword", "{n} keywords"))}${f.added_at ? ` · ${esc(UI.fmtStamp(f.added_at))}` : ""}</span><button type="button" class="btn btn-small btn-ghost danger" data-kw-vol-remove="${esc(f.name)}">${icon("trash-2")}${t("Remove")}</button></li>`).join("")}</ul>`
      : `<p class="small muted">${t("No file yet.")}</p>`;
    UI.setHTML($("#panel"), `${UI.panelHead(t("Search volume"))}
      <div class="panel-body kw-vol-panel">
        ${note}
        <h3 class="brand-mention">${logo("bing", 16)}<span>${t("From Bing")}</span></h3>
        <p class="small muted">${t("Bing's own searches, read with the key in Settings. Free.")}</p>
        ${bing}
        <h3>${t("From a file")}</h3>
        <p class="small muted">${t("A CSV with a Keyword column and a Volume column. Country and Month are optional. Keyword Planner's export works as it is.")}</p>
        <div class="kwr-file"><input class="kwr-file-input" id="kw-vol-file" type="file" accept=".csv,.tsv,.txt" aria-labelledby="kw-vol-file-label"><label class="btn btn-small" for="kw-vol-file" id="kw-vol-file-label">${icon("paperclip")}${t("Add a file")}</label></div>
        <p id="kw-vol-error" role="alert"></p>
        <h4 class="kwt-h">${t("Files added")}</h4>
        ${files}
        <p class="small muted kw-vol-foot">${t("Search Console's impressions stay in their own column: they are your own impressions, not how often people search.")} ${t("Google's own volume needs a Google Ads account: parked for now.")}</p>
      </div>`);
  }
  async function addVolumeFile(input) {
    const file = input.files?.[0];
    if (!file) return;
    const form = new FormData();
    form.append("file", file);
    const box = $("#kw-vol-error");
    try {
      const answer = await api("POST", "keyword-volumes/file", undefined, { form });
      const skipped = answer.skipped ? `<p class="small muted">${esc(t(answer.skipped === 1 ? "{n} row skipped: no number in the volume column." : "{n} rows skipped: no number in the volume column.").replace("{n}", num(answer.skipped)))}</p>` : "";
      UI.toast(t("Volumes added from {name}").replace("{name}", answer.name));
      K.stale = true; load();
      await paintVolumes(skipped);
    } catch (err) {
      if (box) UI.setHTML(box, `<span class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></span>`);
      input.value = "";
    }
  }
  async function removeVolumeFile(button) {
    const fname = button.dataset.kwVolRemove;
    if (!window.confirm(t("Remove the volumes from {name}?").replace("{name}", fname))) return;
    try { await api("DELETE", `keyword-volumes/file?name=${encodeURIComponent(fname)}`); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return; }
    UI.toast(t("Volumes from {name} removed").replace("{name}", fname));
    K.stale = true; load();
    await paintVolumes();
  }
  async function startBing(button) {
    const siteId = UI.siteIdPicked?.() || allRows()[0]?.site_id;
    button.disabled = true;
    try { await api("POST", "keyword-volumes/bing", { site_id: siteId }); UI.toast(t("Bing started")); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); button.disabled = false; return; }
    await paintVolumes();
    // Look again now and then while the job runs, so the column fills in without a reload.
    clearInterval(K.bingPoll);
    K.bingPoll = setInterval(async () => {
      if (!K.volSrc?.bing.running_sites.includes(siteId) || !$("#panel .kw-vol-panel")) { clearInterval(K.bingPoll); K.stale = true; load(); return; }
      await paintVolumes(); K.stale = true; load();
    }, 5000);
  }

  /* ---- By bucket: the board (owner's reference, 2026-11-20) ---------------------------------------------------------------
     Five number cards, then one column per position band, one card per keyword: its position, how it moved over the period
     chosen in the head, its impressions, and "AI" when an AI Overview cites the site. The change is the position at the end of
     the comparison window (the day before the period starts, or a year before its end) against the position now, from the
     same tool, place and depth only (rankings.py "history", which keeps the "not found" checks): a keyword found now and not
     found then "entered", the other way it is "lost". No check before the period: no change, never a guess. */
  const BANDS = [
    { id: "top3", label: "Top 3", test: (p) => p !== null && p <= 3 },
    { id: "top10", label: "4 to 10", test: (p) => p !== null && p > 3 && p <= 10 },
    { id: "top20", label: "11 to 20", test: (p) => p !== null && p > 10 && p <= 20 },
    { id: "top50", label: "21 to 50", test: (p) => p !== null && p > 20 && p <= 50 },
    { id: "out", label: "Outside top 50", test: () => true },
  ];
  const BAND_SHOWN = 12; // cards a column shows before its "Show all"
  const dayOf = (at) => String(at || "").slice(0, 10);
  // The check in force on a day: the last one made on or before it. undefined: none yet. Its p is null when not found.
  const atDay = (history, day) => { let hit; for (const h of history || []) { if (dayOf(h.at) <= day) hit = h; else break; } return hit; };
  /* Where the board's positions come from (owner, 2026-11-20): Search Console by default, because our own checks only
     started on 11 Nov 2026 and a period needs a "before"; or our checks. Never one for "before" and the other for "now".
     Search Console's are 7-day impression-weighted averages, the keyword's own country when that reaches back far enough
     (rankings.py gsc_positions). Remembered in this browser only. */
  // The app's one choice of ranking (rank-trends.js RankSource, 2026-11-23): the same one the Keywords by ranking card uses.
  const kwbSource = () => window.RankSource?.get() || "gsc";
  function gscReadings(g) {
    const then = g.compare === "none" ? g.to : g.compareTo;
    const siteId = UI.siteIdPicked?.() || null, key = `${siteId || "all"}|${then}|${g.to}`;
    if (!K.gsc) K.gsc = {};
    if (!K.gsc[key]) {
      K.gsc[key] = "loading";
      const site = siteId ? `site_id=${encodeURIComponent(siteId)}&` : "";
      const redraw = () => { if (state.route === "keywords" && state.view === "bucket") UI.render({ keepScroll: true }); };
      api("GET", `rankings/positions?${site}then=${then}&to=${g.to}`).then((answer) => { K.gsc[key] = answer; redraw(); }).catch((err) => { K.gsc[key] = { error: err.message || "error" }; redraw(); });
    }
    return K.gsc[key];
  }
  function gscModel(all, g) {
    const base = g.compare === "none" ? null : g.compareTo;
    const r = gscReadings(g);
    if (r === "loading" || r.error) return { source: "gsc", loading: r === "loading", error: r.error || "", items: [], spark: [], days: [], top10: null, top10Then: null, base };
    const round = (v) => (v === null || v === undefined ? null : Math.max(1, Math.round(v)));
    const items = all.map((row) => {
      const x = r.rows[row.id] || {}, is = round(x.now), was = round(x.then);
      // The move is the one rule's (rankings.gsc_positions → moves.py): 1 place or more, lost / new included.
      const mv = x.move || null, move = !base || !mv ? null : mv.kind === "up" || mv.kind === "down" ? { kind: "diff", n: Math.round(mv.places) || Math.sign(mv.places) } : mv.kind === "same" ? { kind: "diff", n: 0 } : { kind: mv.kind };
      return { row, p: is, avg: x.now ?? null, checked: true, nodata: is === null, depth: null, move, band: BANDS.find((b) => b.test(is)).id,
        wasBand: base && was !== null && is !== null ? BANDS.find((b) => b.test(was)).id : null, thenBand: base && was !== null ? BANDS.find((b) => b.test(was)).id : null };
    });
    const top10Then = base ? all.filter((row) => { const v = round(r.rows[row.id]?.then); return v !== null && v <= 10; }).length : null;
    const sites = Object.values(r.through || {});
    return { source: "gsc", items, spark: [], days: [], top10: items.filter((x) => x.p !== null && x.p <= 10).length, top10Then, base, windows: sites.length === 1 ? sites[0] : null, windowDays: r.window_days || 7 };
  }
  function bucketModel(all) {
    const e = engineOf(), g = UI.range.get(), src = kwbSource();
    if (src === "gsc") return gscModel(all, g);
    const key = [K.data?.rows?.length, e, g.from, g.to, g.compare, g.compareTo, UI.siteHostPicked()].join("|");
    if (K.bm?.key === key && K.bm.data === K.data && K.bm.n === all.length) return K.bm.model;
    const live = !["custom", "lm"].includes(g.preset); // a period that ends now reads today's checks, not only up to its last day
    const base = g.compare === "none" ? null : g.compareTo;
    const items = all.map((row) => {
      const v = row.engines[e] || {}, hist = v.history || [];
      let now; // { p } with p null when not found, or undefined when never checked
      if (live) now = v.main && v.main.status === "ok" ? { p: v.main.p || null } : undefined;
      else { const h = atDay(hist, g.to); now = h ? { p: h.p ?? null } : undefined; }
      const then = base && now ? atDay(hist, base) : undefined;
      let move = null;
      if (then && now) {
        const was = then.p ?? null, is = now.p ?? null;
        move = was !== null && is !== null ? { kind: "diff", n: was - is } : was === null && is !== null ? { kind: "new" } : was !== null && is === null ? { kind: "lost" } : { kind: "diff", n: 0 };
      }
      const p = now ? now.p ?? null : null;
      return { row, p, checked: Boolean(now), depth: v.main?.depth || null, move, band: BANDS.find((b) => b.test(p)).id, wasBand: then ? BANDS.find((b) => b.test(then.p ?? null)).id : null, thenBand: then && then.p ? BANDS.find((b) => b.test(then.p)).id : null };
    });
    // Top 10 on each day of the period, for the card's graph; a long period is drawn one point a week.
    const days = [];
    for (let d = new Date(`${g.from}T12:00:00Z`), end = new Date(`${g.to}T12:00:00Z`), step = (g.days || 0) > 120 ? 7 : 1; d <= end; d.setUTCDate(d.getUTCDate() + step)) days.push(d.toISOString().slice(0, 10));
    const top10On = (day) => all.reduce((n, row) => { const h = atDay(row.engines[e]?.history, day); return n + (h && h.p && h.p <= 10 ? 1 : 0); }, 0);
    const spark = days.map(top10On);
    const top10 = items.filter((x) => x.p !== null && x.p <= 10).length;
    const top10Then = base && all.some((row) => atDay(row.engines[e]?.history, base)) ? top10On(base) : null;
    const model = { source: "checks", items, spark, days, top10, top10Then, base };
    K.bm = { key, data: K.data, n: all.length, model };
    return model;
  }
  function bucketTiles(all) {
    const m = bucketModel(all), e = engineOf(), gsc = m.source === "gsc";
    const ranked = m.loading || m.error ? null : m.items.filter((x) => x.p !== null).length;
    const overview = all.filter((r) => r.ai.state === "cited" || r.ai.state === "overview").length, cited = all.filter((r) => r.ai.state === "cited").length;
    return `<section class="tiles kwb-tiles" id="kw-tiles">
      ${UI.card({ id: "kw-tracked", label: t("Tracked"), value: all.length, cls: "tile" })}
      ${UI.card({ id: "kw-ranked", label: t("Ranked"), value: ranked, sub: `${t("of")} ${num(all.length)} · ${gsc ? brandLabel("Search Console") : brandLabel(name(e))}`, cls: "tile" })}
      ${UI.card({ id: "kw-top10", label: t("Top 10"), def: "Top 10", value: m.top10, change: m.top10Then !== null && m.top10 !== null ? { now: m.top10, before: m.top10Then } : null, sub: m.top10Then === null ? (gsc ? "" : t("No check before the period")) : sinceLine(m), spark: m.spark.length >= 2 ? { now: m.spark, days: m.days } : null, cls: "tile" })}
      ${UI.card({ id: "kw-overview", label: t("With AI Overview"), def: false, value: overview, sub: `${t("of")} ${num(all.length)}`, cls: "tile" })}
      ${UI.card({ id: "kw-cited", label: t("Cited by AI"), value: cited, sub: `${t("of")} ${num(all.length)}`, cls: "tile" })}
    </section>`;
  }
  /* "17 → 43 since 22 Oct": the card's change names what it is compared with (benchmark 2026-11-20: HubSpot, Stripe). */
  function sinceLine(m) {
    const day = m.source === "gsc" ? m.windows?.then : m.base;
    const fig = `${num(m.top10Then)} → ${num(m.top10)}`;
    return day ? `${fig} <span class="muted">${esc(t("since {day}").replace("{day}", UI.fmtDay(day, { day: "numeric", month: "short" })))}</span>` : fig;
  }
  const bandLabel = (id) => t(BANDS.find((b) => b.id === id).label);
  function moveBadge(move) {
    if (!move) return "";
    if (move.kind === "new") return `<span class="kwb-mv up">${t("entered")}</span>`;
    if (move.kind === "lost") return `<span class="kwb-mv down">${t("lost")}</span>`;
    if (!move.n) return `<span class="kwb-mv same" aria-label="${esc(t("No change"))}"><span aria-hidden="true">=</span></span>`;
    return `<span class="kwb-mv ${move.n > 0 ? "up" : "down"}" aria-label="${esc(`${t(move.n > 0 ? "Up" : "Down")} ${Math.abs(move.n)}`)}">${move.n > 0 ? "+" : "−"}${Math.abs(move.n)}</span>`;
  }
  function bucketCard(x) {
    const { row } = x, impr = impressionsOf(row);
    const pos = x.p !== null ? `<span class="kwb-pos"${x.avg !== null && x.avg !== undefined ? ` data-tip="${esc(t("Search Console average: {n}").replace("{n}", dec(x.avg)))}"` : ""}>${x.p}</span>`
      : x.nodata ? `<span class="kwb-pos none" data-tip="${esc(t("No Search Console impressions in these 7 days"))}">—</span>`
      : x.checked ? `<span class="kwb-pos none" data-tip="${esc(t("Not in the first {n} results").replace("{n}", x.depth || "?"))}">${x.depth ? `&gt;${x.depth}` : "—"}</span>`
        : `<span class="kwb-pos none">—</span>`;
    return `<li><button type="button" class="kwb-card" data-kwr-open="${esc(row.id)}">
      <span class="kwb-kw" dir="auto">${esc(row.keyword)}</span>${state.site === "all" ? `<span class="kwb-site" dir="auto">${esc(row.site)}</span>` : ""}
      <span class="kwb-meta">${pos}${moveBadge(x.move)}${x.wasBand && x.wasBand !== x.band ? `<span class="kwb-from">${esc(t("from {band}").replace("{band}", bandLabel(x.wasBand)))}</span>` : ""}${x.checked ? "" : `<span class="kwb-vol">${t("Not checked")}</span>`}${impr !== null && impr !== undefined ? `<span class="kwb-vol" data-tip="${esc(t("Search Console impressions, last 28 days. Exact volume isn't available for free."))}">${num(impr)} ${t("impr.")}</span>` : ""}${row.ai.state === "cited" ? `<span class="kwb-ai" data-tip="${esc(t("Cited in Google's AI Overview"))}">${t("AI")}</span>` : ""}</span>
    </button></li>`;
  }
  function bucketView(rows) {
    const m = bucketModel(rows);
    if (!K.bucketAll) K.bucketAll = new Set();
    const rank = (x) => [x.p ?? 999, x.move?.kind === "lost" ? 0 : 1, -(impressionsOf(x.row) || 0)];
    const cmp = (a, b) => { const A = rank(a), B = rank(b); for (let i = 0; i < A.length; i += 1) if (A[i] !== B[i]) return A[i] - B[i]; return a.row.keyword.localeCompare(b.row.keyword); };
    const src = m.source;
    const fmt = (d) => UI.fmtDay(d, { day: "numeric", month: "short" });
    const span = (end) => { const a = new Date(`${end}T12:00:00Z`); a.setUTCDate(a.getUTCDate() - ((m.windowDays || 7) - 1)); return `${fmt(a.toISOString().slice(0, 10))} – ${fmt(end)}`; };
    const when = src === "gsc" && m.windows ? (m.base ? t("7-day averages: {then} vs {now}").replace("{then}", span(m.windows.then)).replace("{now}", span(m.windows.now)) : t("7-day average: {now}").replace("{now}", span(m.windows.now))) : "";
    const bar = `<div class="kwb-bar"><span class="seg kwb-src" role="group" aria-label="${esc(t("Positions from"))}">${[["gsc", "Search Console"], ["checks", "Our checks"]].map(([id, label]) => `<button type="button" data-kwb-src="${id}" aria-pressed="${src === id}">${t(label)}</button>`).join("")}</span>
      ${UI.info(src === "gsc" ? "Search Console: Google's own average position for real searches, over 7 days, in the keyword's country when Google has it. Our checks: one reading from one place, only since 11 Nov 2026." : "Our checks: one reading from one place and one tool. They started on 11 Nov 2026, so a longer period has no \"before\" yet.")}
      ${when ? `<span class="small muted kwb-when">${esc(when)}</span>` : ""}</div>`;
    if (m.loading) return `${bar}<p class="small muted kwb-note" role="status">${t("Loading Search Console…")}</p>`;
    if (m.error) return `${bar}${UI.failCard(m.error, { title: "Couldn't load Search Console positions.", retry: 'data-kwb-src="gsc"' })}`;
    const note = m.base ? "" : `<p class="small muted kwb-note">${t("No comparison chosen: changes are hidden.")}</p>`;
    // Each column's count against the same column at the start (only keywords read both times), and how many moved up or
    // down, as Moz, AccuRanker and Advanced Web Ranking show next to their bands (benchmark 2026-11-20).
    // Ranked now in the band, against ranked in it at the start, so Top 3 + 4 to 10 add up to the Top 10 card's change.
    // "Outside top 50" mixes "no data" with "not found", so it gets no change.
    const bandDelta = (id) => {
      if (!m.base || id === "out" || !m.items.some((x) => x.thenBand)) return "";
      const d = m.items.filter((x) => x.band === id && x.p !== null).length - m.items.filter((x) => x.thenBand === id).length;
      return d ? `<span class="kwb-delta ${(d > 0) === (id !== "out") ? "up" : "down"}" aria-label="${esc(`${t(d > 0 ? "Up" : "Down")} ${Math.abs(d)}`)}">${d > 0 ? "+" : "−"}${Math.abs(d)}</span>` : "";
    };
    const ups = m.items.filter((x) => x.move?.kind === "new" || (x.move?.kind === "diff" && x.move.n > 0)).length;
    const downs = m.items.filter((x) => x.move?.kind === "lost" || (x.move?.kind === "diff" && x.move.n < 0)).length;
    const moves = m.base ? `<p class="kwb-moves small"><span class="kwb-mv up">${icon("arrow-up")}${num(ups)}</span> ${esc(t("moved up"))} <span class="kwb-sep" aria-hidden="true">·</span> <span class="kwb-mv down">${icon("arrow-down")}${num(downs)}</span> ${esc(t("moved down"))}</p>` : "";
    return `${bar}${note}${moves}<div class="kwb-board">${BANDS.map((b) => {
      const list = m.items.filter((x) => x.band === b.id).sort(cmp), open = K.bucketAll.has(b.id);
      const shown = open ? list : list.slice(0, BAND_SHOWN);
      return `<section class="kwb-col kwb-${b.id}" aria-labelledby="kwb-h-${b.id}">
        <h3 class="kwb-head" id="kwb-h-${b.id}"><span>${t(b.label)}</span><span class="kwb-count"><b class="tabular">${num(list.length)}</b>${bandDelta(b.id)}</span></h3>
        ${list.length ? `<ol class="kwb-list">${shown.map(bucketCard).join("")}</ol>` : `<p class="kwb-empty">${t("No keyword here")}</p>`}
        ${list.length > BAND_SHOWN ? `<button type="button" class="link-btn kwb-more" data-kwb-more="${b.id}" aria-expanded="${open}">${open ? t("Show fewer") : t("Show all {n}").replace("{n}", num(list.length))}</button>` : ""}
      </section>`;
    }).join("")}</div>`;
  }

  function queriesView() {
    const e = engineOf();
    const key = `${e}`;
    if (!K.queries[key]) { K.queries[key] = "loading"; api("GET", `rankings/queries?engine=${e}`).then((answer) => { K.queries[key] = answer.rows; if (state.view === "queries") UI.render({ keepScroll: true }); }).catch(() => { K.queries[key] = []; if (state.view === "queries") UI.render({ keepScroll: true }); }); }
    if (K.queries[key] === "loading") return UI.skeleton("table", { rows: 8 });
    const host = UI.siteHostPicked();
    const rows = K.queries[key].filter((row) => !host || row.site === host);
    if (!rows.length) {
      const words = e === "google" ? ["No Search Console data yet", "Connect it in Settings; queries appear within 3 days."] : [e === "bing" ? "No Bing Webmaster data yet" : "No Yandex Webmaster data yet", "Connect it in Settings; queries appear here."];
      return `<div class="table-wrap"><div class="empty"><h3>${t(words[0])}</h3><p>${t(words[1])}</p><button class="btn" data-go="settings">${t("Open Settings")}</button></div></div>`;
    }
    // Exact spellings tracked (any case), and the spelling tracked for each accent-free key: "cafe" isn't "café", but Track on
    // "cafe" first says "You already track café" and offers to track this spelling too (Google ranks them apart).
    const exact = new Set(allRows().map((row) => `${row.site}|${row.keyword.toLowerCase()}`));
    const twins = new Map(allRows().map((row) => [`${row.site}|${kwKey(row.keyword)}`, row.keyword]));
    const trackCell = (row) => {
      if (exact.has(`${row.site}|${row.query.toLowerCase()}`)) return "";
      const twin = twins.get(`${row.site}|${kwKey(row.query)}`);
      return `<button class="btn btn-small" data-kwr-follow="${esc(row.query)}" data-site-host="${esc(row.site)}" ${twin ? `data-twin="${esc(twin)}"` : ""}>${t("Track")}</button>`;
    };
    const found = sortedQueries(rows.filter((row) => TP.matches(Q_PAGES, row.query, state.site === "all" ? row.site : "")));
    const tools = `<div class="kw-find">${TP.search(Q_PAGES, t("Search queries"))}</div>`;
    if (!found.length) return `${tools}<div class="table-wrap"><div class="empty"><h3>${t("No query matches.")}</h3><p dir="auto">${esc(TP.state(Q_PAGES).q.trim())}</p><button class="btn" data-kwq-search-clear>${t("Clear search")}</button></div></div>`;
    const view = TP.view(Q_PAGES, found);
    const head = (id, label) => {
      const on = K.qsort?.id === id;
      return `<th scope="col" class="c" aria-sort="${on ? (K.qsort.dir === "asc" ? "ascending" : "descending") : "none"}"><button type="button" class="th-btn" data-kwq-sort="${id}">${label}${on ? icon(K.qsort.dir === "asc" ? "arrow-up" : "arrow-down") : ""}</button></th>`;
    };
    return `${tools}<div class="ov-list"><div class="table-wrap"><table class="data" id="kwq-table"><thead><tr><th scope="col">${t("Keyword")}</th>${head("clicks", t("Clicks"))}${head("impressions", "Impressions")}${head("ctr", t("Click rate"))}${head("position", t("Position"))}<th scope="col"><span class="sr">${t("Action")}</span></th></tr></thead>
      <tbody>${view.rows.map((row) => `<tr style="cursor:default"><td class="head-cell kw">${KeywordLink.html(row.query, { host: row.site })}${state.site === "all" ? `<span class="second mono">${esc(row.site)}</span>` : ""}</td><td class="c" data-label="${t("Clicks")}">${num(row.clicks)}</td><td class="c" data-label="Impressions">${num(row.impressions)}</td><td class="c" data-label="${t("Click rate")}">${row.impressions ? `${dec(Math.round((row.clicks / row.impressions) * 1000) / 10)}%` : "—"}</td><td class="c" data-label="${t("Position")}">${row.position === null ? "—" : dec(Math.round(row.position * 10) / 10)}</td><td class="r">${trackCell(row)}</td></tr>`).join("")}</tbody></table></div>
      ${TP.footer(Q_PAGES, view, { noun: t(view.total === 1 ? "query" : "queries") })}</div>`;
  }
  /* The Queries table keeps the server's order (most clicks first) until a heading is pressed. Numbers go biggest first,
     the position best first; a third press goes back to the usual order. */
  const Q_SORTS = {
    clicks: { get: (row) => row.clicks, first: "desc" }, impressions: { get: (row) => row.impressions, first: "desc" },
    ctr: { get: (row) => (row.impressions ? row.clicks / row.impressions : null), first: "desc" }, position: { get: (row) => row.position, first: "asc" },
  };
  function sortedQueries(rows) {
    if (!K.qsort || !Q_SORTS[K.qsort.id]) return rows;
    const { get } = Q_SORTS[K.qsort.id], dir = K.qsort.dir === "asc" ? 1 : -1;
    return [...rows].sort((a, b) => {
      const x = get(a), y = get(b);
      if (x === null || x === undefined) return y === null || y === undefined ? 0 : 1; // unknowns go last, whichever way
      if (y === null || y === undefined) return -1;
      return (x - y) * dir;
    });
  }

  /* An engine no connected tool can search, with nothing checked on it and no webmaster numbers: one card instead of a table
     of "Not checked" rows (2026-11-17). Its own webmaster tool's numbers, when there are some, keep the table. */
  function noToolCard(rows) {
    const e = state.engine;
    if (e === "all" || !K.tools) return "";
    if (K.tools.some((tool) => tool.connected && (tool.engines || []).includes(e))) return "";
    if (rows.some((row) => row.engines[e]?.main || row.engines[e]?.away?.length || (row.engines[e]?.own !== null && row.engines[e]?.own !== undefined))) return "";
    return `<div class="table-wrap kw-engine-empty"><div class="empty"><h3>${esc(t("{engine} isn't checked: no tool can search it.").replace("{engine}", name(e)))}</h3><p>${t("Connect one in Settings, then press Refresh.")}</p><button class="btn" data-go="settings">${t("Open Settings")}</button></div></div>`;
  }
  /* When every connected tool for this engine has no free checks left, Keywords says so where the unchecked rows are. */
  function outOfChecks(rows) {
    const e = engineOf();
    const tools = (K.tools || []).filter((tool) => tool.connected && (tool.engines || []).includes(e) && !tool.manual_only);
    if (!tools.length || tools.some((tool) => tool.left === null || tool.left === undefined || tool.left > 0)) return "";
    const waiting = rows.filter((row) => !row.engines[e]?.main).length;
    const refill = tools.every((tool) => tool.refills === "one-time") ? t("They don't refill; connect another tool in Settings.") : t("They refill monthly, or connect another tool in Settings.");
    return `<div class="note warn" role="status">${icon("triangle-alert")}<span><b>${t("No free checks left for")} ${esc(name(e))}.</b> ${waiting ? `${num(waiting)} ${t(waiting === 1 ? "keyword stays Not checked." : "keywords stay Not checked.")} ` : ""}${refill} <button class="link-btn" data-go="settings">${t("Open Settings")}</button></span></div>`;
  }

  /* The newest check on screen, whether a Refresh made it or the first check after adding: the header and the rows agree. */
  function lastCheckWords(rows) {
    let newest = null;
    const only = state.engine === "all" ? shownEngines() : ENGINES.filter(([e]) => e === state.engine); // this tab's engine only
    rows.forEach((row) => only.forEach(([e]) => { const a = row.engines[e]?.main?.age_days; if (a !== null && a !== undefined && (newest === null || a < newest)) newest = a; }));
    const refreshAge = K.data.last_refresh ? (Date.now() - new Date(K.data.last_refresh).getTime()) / 864e5 : null;
    // The last Refresh speaks for this tab only when it made this tab's newest check (a run takes up to an hour). A
    // Bing-only run must not make two-week-old Google positions read "Refreshed today" (full-app test 2026-11-26).
    if (newest === null) return t("No check yet");
    if (refreshAge !== null && Math.abs(newest - refreshAge) <= 1 / 24) return `${t("Refreshed")} ${esc(UI.fmtStamp(K.data.last_refresh))}`;
    return `${t("Last check")} ${esc(age(newest))}`;
  }

  function page() {
    const title = t("Keywords"), lead = t("Rankings from engines' own tools and our own checks");
    const addButton = `<button class="btn" id="kwr-add">${icon("plus")}${t("Add keywords")}</button>`;
    if (K.stale && !K.loading) load();
    if (!K.data) {
      const body = K.error ? UI.failCard(K.error, { title: "Couldn't load the keywords.", retry: 'id="kwr-retry"' }) : UI.skeleton("page", { chart: false, rows: 8 });
      return UI.topbar(title, lead, "", false) + `<div class="content page-enter">${body}</div>`;
    }
    if (!window.BOOT.sites.length && !window.SITES.length) {
      return UI.topbar(title, lead, "", false) + `<div class="content page-enter"><div class="table-wrap"><div class="empty"><h3>${t("Add a site first")}</h3><p>${t("Keywords belong to a site.")}</p><button class="btn btn-main" data-go="settings">${t("Open Settings")}</button></div></div></div>`;
    }
    const all = allRows();
    keepEngineShown();
    if (!all.length) {
      return UI.topbar(title, lead, "", false) + `<div class="content page-enter"><div class="table-wrap"><div class="empty"><h3>${t("No keywords yet")}</h3><p>${t("Add the keywords to follow.")}</p><button class="btn btn-main" id="kwr-add">${t("Add keywords")}</button></div></div>${ideasCard()}</div>`;
    }
    const e = engineOf();
    const local = K.data.tiles[e], view = (row) => row.engines[e], good = (row) => (view(row).main?.status === "ok" ? view(row).main.p : null);
    const sure = sureOf(e), aged = cardAge(all, e);
    const found = searched(all);
    const counts = { all: found.length, top3: found.filter((r) => sure(r) && sure(r) <= 3).length, top10: found.filter((r) => sure(r) && sure(r) <= 10).length, up: found.filter((r) => movedOf(r, view(r), e) > 0).length, down: found.filter((r) => movedOf(r, view(r), e) < 0).length, none: found.filter((r) => notRanked(view(r))).length, cited: found.filter((r) => r.ai.state === "cited").length, two: found.filter((r) => r.two_pages).length };
    const moved = (() => { // the same rule as the server's tile, on the rows this site shows
      let change = 0, compared = 0;
      all.forEach((r) => { if (!view(r).move) return; compared += 1; change += top10Step(view(r)); });
      return { change, compared };
    })();
    const chips = [["all", "All"], ["top3", "Top 3"], ["top10", "Top 10"], ["up", "Up"], ["down", "Down"], ["none", "Not ranked"], ...(googleOnly(state.engine) || state.engine === "all" ? [["cited", "Cited by AI"], ["two", "Two pages"]] : []), ...(K.runFilter?.size ? [["run", "This Refresh"]] : [])];
    counts.run = found.filter((r) => K.runFilter?.has(r.id)).length;
    const shown = filtered();
    if (simple()) return simplePage({ title, all, e, good, sure, aged, counts, chips, shown, moved, addButton });
    const body = state.view === "bucket" ? bucketView(all) : state.view === "queries" ? queriesView() : `
      <div class="kw-find">${TP.search(KW_PAGES, t("Search keywords"))}</div>
      <div class="chips" role="group" aria-label="${t("Keywords")}">
        ${chips.map(([id, label]) => `<button class="chip" data-filter="${id}" aria-pressed="${state.filter === id}"${moveTip(id) || topTip(id)}>${t(label)}<b>${num(counts[id])}</b></button>`).join("")}
        <span style="margin-left:auto" class="table-tools">
          ${e === "google" && state.engine !== "all" ? aioButton(all) : ""}<button type="button" class="btn btn-small" id="kw-volumes">${icon("activity")}${t("Volumes")}</button>
          <button class="icon-btn" id="density" aria-label="${t(state.dense ? "Comfortable rows" : "Compact rows")}" data-tip="${t(state.dense ? "Comfortable rows" : "Compact rows")}">${icon("rows-3")}</button>
          <button class="icon-btn" id="columns" aria-label="${t("Columns")}" data-tip="${t("Columns")}">${icon("columns-3")}</button>
        </span>
      </div>
      ${searchScope(chips)}${outOfChecks(all)}
      ${noToolCard(all) || `${table(shown)}${selectionBar()}`}`;
    const sub = [K.data.data_through ? `${t("Data through")} ${UI.fmtDateOnly(K.data.data_through)}` : "", lastCheckWords(all)].filter(Boolean).join(" · ");
    const phone = phoneActions();
    const main = `${addButton}<button class="btn ${K.selected.size ? "" : "btn-main"}" id="kwr-refresh">${icon("refresh-cw")}${t("Refresh")}</button>`;
    return UI.topbar(title, sub, main, false) + `
      <div class="content page-enter">
        ${phone}
        ${ocean() ? ocean().keywords({ all, e, engine: state.engine, good, sure, ...aged, moved, gsc: e === "google" && state.engine !== "all" && kwbSource() === "gsc", through: K.data.data_through, engineName: name(e), brand: brandLabel }) : `<section class="tiles" id="kw-tiles">
          ${UI.tile(t("Tracked"), num(all.length), "", { ic: "key-round" })}
          ${UI.tile(t("Ranked"), num(all.filter((r) => good(r)).length), `<span class="ab">${t("of")} ${num(all.length)} · ${brandLabel(name(e))}${aged.checkedAgo ? ` · ${esc(aged.checkedAgo)}` : ""}</span>`, { ic: "list-ordered" })}
          ${UI.tile(`${t("Top 10")} <span class="muted">· ${t(state.engine === "all" ? "Google only" : "our checks")}</span>`, num(all.filter((r) => sure(r) && sure(r) <= 10).length), `${moved.compared ? `${moved.change ? UI.delta(moved.change, { noWord: false }) : ""}<span class="ab">${num(moved.compared)} ${t("compared")}</span>` : ""}<span class="ab" data-tip="${esc(t(TOP_RULE))}">${t("only when sure")}</span>`, { ic: "target" })}
          ${googleOnly(state.engine) || state.engine === "all" ? UI.tile(`${t("Cited by AI")}${state.engine === "all" ? ` <span class="muted kw-google-only">· ${t("Google only")}</span>` : ""}`, num(all.filter((r) => r.ai.state === "cited").length), `<span class="ab">${t("of")} ${num(all.length)}</span>`, { ic: "sparkles" }) : ""}
        </section>`}
        ${window.RankTrends && (googleOnly(state.engine) || state.engine === "all") ? window.RankTrends.card("keywords") : ""}${/* the card ranks Google only: on Bing it listed Google #1s beside "Ranked 0" (test walk 2026-11-23) */ ""}
        <div class="tabs-row">
          <div class="tabs" role="tablist" aria-label="${t("Engines")}">
            ${engineTabs().map(([id, label]) => `<button class="tab" role="tab" data-engine="${id}" aria-selected="${state.engine === id}">${id === "all" ? "" : logo(id, 16)}${label}</button>`).join("")}
          </div>
          <span class="seg" role="group" aria-label="${t("Positions")}">${[["positions", "Positions"], ["bucket", "By bucket"], ["queries", "Queries"]].map(([id, label]) => `<button data-view="${id}" aria-pressed="${state.view === id}">${t(label)}</button>`).join("")}</span>
        </div>
        ${autoLine()}${body}
        ${ideasCard()}
      </div>`;
  }

  /* On a phone the top bar's buttons shrink to icons in a corner, so the screen's two actions sit, labelled, above the cards. */
  const phoneActions = () => `<div class="kwr-phone-acts" role="group" aria-label="${t("Phone actions")}"><button class="btn" id="kwr-add-phone">${icon("plus")}${t("Add keywords")}</button><button class="btn ${K.selected.size ? "" : "btn-main"}" id="kwr-refresh-phone">${icon("refresh-cw")}${t("Refresh")}</button></div>`;

  /* ---- the simpler screens' Keywords (see simple() at the top) ------------------------------------------------------------ */
  // The tool of the newest check on screen, for the head's "Last check 29 min with SerpApi".
  function newestTool(rows) {
    let best = null;
    const only = state.engine === "all" ? shownEngines() : ENGINES.filter(([e]) => e === state.engine); // this tab's engine only
    rows.forEach((row) => only.forEach(([e]) => { const m = row.engines[e]?.main; if (m && m.age_days !== null && m.age_days !== undefined && (!best || m.age_days < best.age_days)) best = m; }));
    return best?.tool || "";
  }
  // The head's line: where the engines' own numbers come from and how fresh, then the last check and its tool.
  function headLine(all) {
    const day = String(K.data.data_through || "").slice(0, 10), e = state.engine;
    // Search Console's date is Google's: said on the Google and All engines tabs. Bing's and Yandex's tabs name their own tool.
    const own = e === "google" || e === "all"
      ? (/^\d{4}-\d{2}-\d{2}$/.test(day) ? `<span class="head-src">${brandLabel("Search Console")}, ${esc(t("through {day}").replace("{day}", UI.fmtDay(day, { day: "numeric", month: "short" })))}</span>` : "")
      : OWN_TOOL[e] && all.some((row) => row.engines[e]?.own !== null && row.engines[e]?.own !== undefined) ? `<span class="head-src">${brandLabel(OWN_TOOL[e])}</span>` : "";
    const tool = newestTool(all);
    const last = `<span class="head-src">${lastCheckWords(all)}${tool ? ` ${esc(t("with {tool}").split("{tool}")[0])}${brandLabel(tool)}${esc(t("with {tool}").split("{tool}")[1] || "")}` : ""}</span>`;
    return [own, last].filter(Boolean).join('<span class="head-sep"> · </span>');
  }
  function simplePage({ title, all, e, good, sure, aged, counts, chips, shown, moved, addButton }) {
    const ranked = all.filter((r) => good(r)).length, top10 = all.filter((r) => sure(r) && sure(r) <= 10).length, cited = all.filter((r) => r.ai.state === "cited").length;
    const views = [["positions", "Positions"], ["bucket", "By bucket"], ["queries", "Queries"]];
    const positions = state.view !== "bucket" && state.view !== "queries";
    // One search and one Filter (2026-11-12): the chips, the view, compact rows, columns and the per-column filter sit inside it.
    const active = 0; // the chips are on show above the table now (Track C); Filter counts only its per-column filters
    const filterButton = `<button type="button" class="btn btn-small kw-filter-btn" id="kw-filter" aria-expanded="${K.filterOpen ? "true" : "false"}" aria-controls="kw-filter-panel">${icon("filter")}${t("Filter")}<b class="tt-count" id="kw-filter-count" data-base="${active}" ${active ? "" : "hidden"}>${num(active)}</b></button>`;
    const panel = !K.filterOpen ? (positions ? '<span class="kw-tt-slot" data-tt-slot="kw-table" hidden></span>' : "") : `<div class="kw-filter-panel" id="kw-filter-panel" role="group" aria-label="${t("Filter")}">
        ${positions ? `<div class="kw-fp-row"><span class="kw-fp-lab">${t("Rows")}</span><button type="button" class="btn btn-small" id="density" aria-pressed="${state.dense ? "true" : "false"}">${icon("rows-3")}${t("Compact rows")}</button></div>
        <div class="kw-fp-row"><span class="kw-fp-lab" id="kw-fp-cols">${t("Columns")}</span><span class="kw-fp-cols" role="group" aria-labelledby="kw-fp-cols">${Object.entries({ world: "All countries", sv: "Volume", vol: "Impressions (28 days)", trend: "Trend", page: "Page", ai: "AI" }).map(([k, label]) => `<label class="opt"><input type="checkbox" class="chk" style="margin:0" data-col="${k}" ${state.cols[k] ? "checked" : ""}>${t(label)}</label>`).join("")}</span></div>
        <div class="kw-fp-row"><span class="kw-fp-lab">${t("By column")}</span><span class="kw-tt-slot" data-tt-slot="kw-table"></span></div>` : ""}
        <div class="kw-fp-end"><button type="button" class="link-btn" id="kw-filter-close">${t("Close filters")}</button></div>
      </div>`;
    // The view is a switch on the page, never inside Filter: every tool compared (Monday, Notion, ClickUp, HubSpot) shows it.
    const viewSwitch = `<span class="seg kw-views" role="group" aria-label="${esc(t("View"))}">${views.map(([id, label]) => `<button type="button" data-view="${id}" aria-pressed="${(state.view || "positions") === id}">${t(label)}</button>`).join("")}</span>`;
    // Mickaz's chips (owner, 2026-11-20): always on show with their counts, one click, under the search; they follow the
    // search and the per-column filters, and the pager starts again on page 1 (bind()).
    const chipRow = `<div class="chips kw-chips" role="group" aria-label="${esc(t("Show"))}">${chips.map(([id, label]) => `<button class="chip" data-filter="${id}" aria-pressed="${state.filter === id}"${moveTip(id) || topTip(id)}>${t(label)}<b>${num(counts[id])}</b></button>`).join("")}</div>`;
    const aio = e === "google" && state.engine !== "all" ? aioButton(all) : "";
    const vols = `<button type="button" class="btn btn-small" id="kw-volumes">${icon("activity")}${t("Volumes")}</button>`;
    const bar = `<div class="kw-bar">${viewSwitch}${positions ? `<div class="kw-find">${TP.search(KW_PAGES, t("Search keywords"))}</div>` : ""}${positions ? `<span class="kw-bar-end">${aio}${vols}${filterButton}</span>` : ""}</div>${positions ? panel + chipRow : ""}`; // By bucket and Queries have nothing to filter
    const body = state.view === "bucket" ? bar + bucketView(all) : state.view === "queries" ? bar + queriesView() : `${bar}
      ${searchScope(chips)}${outOfChecks(all)}
      ${noToolCard(all) || `${table(shown)}${selectionBar()}`}`;
    const main = `${addButton}<button class="btn ${K.selected.size ? "" : "btn-main"}" id="kwr-refresh">${icon("refresh-cw")}${t("Refresh")}</button>`;
    const head = UI.head({ title, period: state.view === "bucket", line: headLine(all), info: ["Rankings from engines' own tools and our own checks"], main });
    return head + `
      <div class="content page-enter kw-simple">
        ${phoneActions()}
        <div class="kw-tabs-row">
          <div class="page-tabs kw-engines" role="tablist" aria-label="${t("Engines")}">
            ${engineTabs().map(([id, label]) => `<button class="page-tab" role="tab" data-engine="${id}" aria-selected="${state.engine === id}">${id === "all" ? "" : logo(id, 16)}${label}</button>`).join("")}
          </div>
        </div>
        ${state.view !== "bucket" && ocean() ? ocean().keywords({ all, e, engine: state.engine, good, sure, ...aged, moved, gsc: e === "google" && state.engine !== "all" && kwbSource() === "gsc", through: K.data.data_through, engineName: name(e), brand: brandLabel }) : state.view === "bucket" ? bucketTiles(all) : `<section class="tiles" id="kw-tiles">
          ${UI.card({ id: "kw-tracked", label: t("Tracked"), value: all.length, cls: "tile" })}
          ${UI.card({ id: "kw-ranked", label: t("Ranked"), value: ranked, sub: `${t("of")} ${num(all.length)} · ${brandLabel(name(e))}${aged.checkedAgo ? ` · ${esc(aged.checkedAgo)}` : ""}`, cls: "tile" })}
          ${UI.card({ id: "kw-top10", label: `${t("Top 10")} <span class="muted">· ${t(state.engine === "all" ? "Google only" : "our checks")}</span>`, def: "Top 10", value: top10, change: moved.compared ? { value: moved.change, unit: "" } : null, sub: `${moved.compared ? `${num(moved.compared)} ${t("compared")} · ` : ""}<span data-tip="${esc(t(TOP_RULE))}">${t("only when sure")}</span>`, cls: "tile" })}
          ${googleOnly(state.engine) || state.engine === "all" ? UI.card({ id: "kw-cited", label: `${t("Cited by AI")}${state.engine === "all" ? ` <span class="muted kw-google-only">· ${t("Google only")}</span>` : ""}`, value: cited, sub: `${t("of")} ${num(all.length)}`, cls: "tile" }) : ""}
        </section>`}
        ${window.RankTrends && (googleOnly(state.engine) || state.engine === "all") ? window.RankTrends.card("keywords") : ""}${/* the card ranks Google only: on Bing it listed Google #1s beside "Ranked 0" (test walk 2026-11-23) */ ""}
        ${autoLine()}${body}
      </div>`;
  }

  // ---- add keywords ---------------------------------------------------------------------------
  /* Keyword ideas inside the Add keywords panel (simpler screens). Its search redraws the screen (screens-live.js), so after()
     draws the ideas again here, only when they changed, keeping the keyboard on the same control. */
  const ideasHtml = () => { K.ideasDrawn = ideasCard(); return K.ideasDrawn; };
  function redrawIdeas() {
    const slot = $("#kwr-ideas-slot");
    if (!slot) return;
    const html = ideasCard();
    if (html === K.ideasDrawn) return;
    const focused = slot.contains(document.activeElement) ? document.activeElement : null;
    const again = focused?.name ? `[name="${CSS.escape(focused.name)}"]` : focused?.type === "submit" ? "button[type=submit]" : null;
    K.ideasDrawn = html;
    UI.setHTML(slot, html);
    shareMarket();
    if (again) $(again, slot)?.focus({ preventScroll: true });
  }
  /* Add keywords with Keyword ideas has one Country and one Language: the form's. The ideas' own two pickers are hidden (CSS)
     and follow the form's, so a search for ideas and the keywords saved use the same place. */
  function shareMarket() {
    const ideas = $("#kwr-ideas-slot [data-lv-ideas]");
    if (!ideas) return;
    const c = $("#kwr-add-country"), l = $("#kwr-add-language");
    if (c && ideas.f_country) ideas.f_country.value = c.value;
    if (l && ideas.f_language) ideas.f_language.value = l.value;
  }
  // An idea's Add, or Add all, inside the panel: the words join the list (once each), with the ideas' country and language.
  function addToList(words, market, opener) {
    const box = $("#kwr-add-text");
    if (!box) return;
    const have = new Set(box.value.split("\n").map((w) => w.trim().toLowerCase()).filter(Boolean));
    const fresh = words.filter((w) => !have.has(String(w).trim().toLowerCase()));
    box.value = [box.value.replace(/\s+$/, ""), ...fresh].filter(Boolean).join("\n");
    if (market.country !== undefined) { const c = $("#kwr-add-country"); if (c) c.value = String(market.country || "").toUpperCase(); }
    if (market.language !== undefined) { const l = $("#kwr-add-language"); if (l) l.value = market.language || ""; }
    const why = $("#kwr-add-why");
    if (why && market.why) { why.textContent = t(market.why); why.hidden = false; }
    // The pressed Add says the word is in the list; Add all is spent once every idea is.
    if (opener?.matches?.("[data-lv-idea]")) { opener.disabled = true; UI.setHTML(opener, `${icon("check")}${t("In the list")}`); }
    if (opener?.matches?.("[data-lv-idea-all]")) $$("#kwr-ideas-slot [data-lv-idea]").forEach((b) => { b.disabled = true; UI.setHTML(b, `${icon("check")}${t("In the list")}`); });
    UI.toast(`${num(fresh.length)} ${t(fresh.length === 1 ? "keyword" : "keywords")} · ${t("In the list")}`, { kind: "info" });
  }
  function addPanel(opener, prefill = "", hostWanted = null, market = {}) {
    const sites = window.BOOT.sites.length ? window.SITES.filter((s) => window.BOOT.sites.some((x) => x.host === s.host)) : window.SITES;
    const picked = hostWanted || UI.siteHostPicked() || sites[0]?.host;
    // The simpler screens: Keyword ideas sits at the top of this panel (on Keywords), and its Add puts the words in the list
    // below (KW.track). The form stays the panel's first form, so its draft is the one kept; CSS shows the ideas first.
    const withIdeas = simple() && state.route === "keywords" && Boolean(window.LV?.ideasCard);
    // With the ideas in the panel, its one Country and Language start on the ones this site's keywords use most.
    const given = market.country || market.language, start = given ? market : withIdeas ? { ...mostUsed(), why: "Most used by this site's keywords." } : {};
    const why = start.country || start.language ? t(start.why || "Most used by this site's keywords.") : "";
    // Language is a list like Keyword ideas', not free text; a code saved before that isn't in the list stays picked.
    const lang = String(start.language || "").toLowerCase(), langList = UI.languageOptions(lang);
    const market2 = `<label class="field"><span>${t("Country")}</span><select class="select" id="kwr-add-country" form="kwr-add-form" style="width:100%"><option value="">${t("Any country")}</option>${UI.countryOptions((start.country || "").toUpperCase())}</select></label>
        <label class="field"><span>${t("Language")}</span><select class="select" id="kwr-add-language" form="kwr-add-form" style="width:100%"><option value="">${t("Any language")}</option>${langList}${lang && !langList.includes(`value="${lang}"`) ? `<option value="${esc(lang)}" selected>${esc(lang)}</option>` : ""}</select></label>`;
    UI.openPanel(`${UI.panelHead(t("Add keywords"), mainOnly() ? esc(t("One check each with {tool}, then on Refresh.").replace("{tool}", mainOnly())) + UI.tip(t("Only {tool} is used, as set in Settings. To use another tool, press Refresh and pick it under Choose tools.").replace("{tool}", mainOnly())) : t("One free check each, then only on Refresh.") + UI.tip("Each new keyword gets one check with a free tool, to see who really ranks. After that, keywords are checked when you press Refresh, or Daily or Weekly if you set that."))}
      ${withIdeas ? `<div class="panel-body kwr-add-body"><div class="kwr-market">${market2}<p class="small muted" id="kwr-add-why" style="margin:0" ${why ? "" : "hidden"}>${why}</p></div>` : ""}
      <form ${withIdeas ? 'class="kwr-add-fields"' : 'class="panel-body"'} id="kwr-add-form" novalidate>
        <label class="field"><span>${t("Site")}</span><select class="select" id="kwr-add-site" style="width:100%">${sites.map((s) => `<option value="${esc(s.host)}" ${s.host === picked ? "selected" : ""}>${esc(s.host)}</option>`).join("")}</select></label>
        <label class="field"><span>${t("Keywords, one per line")}</span><textarea class="input" id="kwr-add-text" rows="8" dir="auto" spellcheck="false" autocomplete="off" aria-describedby="kwr-add-error">${esc(prefill)}</textarea><span id="kwr-add-error" role="alert"></span></label>
        <div class="field"><span id="kwr-add-file-label">${t("Or upload a file")}</span><span class="kwr-file"><input class="kwr-file-input" id="kwr-add-file" type="file" accept=".csv,.txt,.tsv" aria-labelledby="kwr-add-file-label kwr-add-file-name"><label class="btn btn-small" for="kwr-add-file" aria-hidden="true">${icon("paperclip")}${t("Choose a file")}</label><span class="small muted" id="kwr-add-file-name" dir="auto">${t("No file chosen")}</span></span></div>
        ${withIdeas ? "" : `${market2}${why ? `<p class="small muted" style="margin:0">${why}</p>` : ""}`}
      </form>
      ${withIdeas ? `<div class="kwr-ideas" id="kwr-ideas-slot">${ideasHtml()}</div></div>` : ""}
      <div class="panel-foot"><button class="btn btn-main" id="kwr-add-save">${t("Add keywords")}</button><button class="btn" data-discard-panel>${t("Cancel")}</button></div>`, opener, { key: `kwr-add|${prefill}`, reopen: () => addPanel(opener, prefill, hostWanted, market) });
    shareMarket();
  }

  async function saveKeywords(button) {
    const text = $("#kwr-add-text").value, file = $("#kwr-add-file").files[0], host = $("#kwr-add-site").value;
    // Said under the keyword box, which names it (aria-describedby), and the box is marked as the one to fix.
    const fail = (message, field) => { UI.setHTML($("#kwr-add-error"), `<span class="error" style="margin:6px 0 0">${icon("octagon-alert")}<span>${esc(t(message))}</span></span>`); $("#kwr-add-text")?.setAttribute("aria-invalid", field === $("#kwr-add-text") ? "true" : "false"); field?.focus(); };
    if (!text.trim() && !file) { fail("Add a keyword or choose a file.", $("#kwr-add-text")); return; }
    const site = window.BOOT.sites.find((s) => s.host === host) || (await api("GET", "links/sites")).sites.find((s) => s.host === host);
    if (!site) { fail("Add a site first"); return; }
    button.disabled = true;
    try {
      if (file) {
        const form = new FormData();
        form.append("file", file); form.append("site_id", site.id); form.append("country", $("#kwr-add-country").value); form.append("language", $("#kwr-add-language").value);
        await api("POST", "keywords/upload", undefined, { form });
      } else {
        await api("POST", "keywords/upload", { site_id: site.id, text, country: $("#kwr-add-country").value, language: $("#kwr-add-language").value });
      }
      UI.forgetPanelForm(); UI.closePanel();
      UI.toast(t("Keywords added"));
      window.dispatchEvent(new CustomEvent("seocc:keywords-added"));
      K.stale = true; load(); // each new row says which tool is checking it, and load() asks again until the results are in
    } catch (err) { fail(err.message); button.disabled = false; }
  }

  // ---- refresh dialog -------------------------------------------------------------------------
  const refreshBody = (confirming = false) => {
    const r = K.refresh;
    // Check AI Overviews asks the most it can cost first (the limit at its top), then confirms with that estimate as the limit,
    // rounded up to the cent: it can never spend more than the dialog said.
    const cap = r.aio ? (confirming ? Math.max(0.01, Math.ceil((r.preview?.cap_units || 0) * 100 + 1e-9) / 100) : 1000) : r.cap;
    return { keyword_ids: r.ids, engines: [...r.engines], depth: r.depth, mode: r.mode, picked: [...r.picked], include_recent: r.includeRecent, allow_paid: r.paid, paid_cap: r.paid ? cap : undefined, site_id: undefined };
  };

  /* `deeper` is Check deeper's own view of the dialog: { keyword, tools } names the one keyword and the tools that missed it. */
  function openRefresh(ids, engines, depth = 10, mode = "auto", picked = [], deeper = null, aio = null) {
    const unique = [...new Set(ids)];
    const wanted = new Set(engines || [state.engine === "all" ? "google" : state.engine]);
    // A tool that is paid on every search (Semscraper), switched on in Settings and leading this Refresh: paid use starts
    // ticked. The dialog still shows its price in euros, and nothing runs before Confirm.
    // Automatic: only when it leads an engine's order (the main tool, or first in the order); chosen: when ticked.
    const leads = (tool) => (mode === "pick" ? picked.includes(tool.name) : [...wanted].some((e) => (K.order[e] || [])[0] === tool.name));
    const paidLeads = (K.tools || []).some((tool) => tool.always_paid && tool.paid_on && tool.connected && tool.engines.some((e) => wanted.has(e)) && leads(tool));
    K.refresh = { ids: unique, engines: wanted, depth, mode: aio ? "ai" : mode, picked: new Set(picked), includeRecent: Boolean(aio), /* AIO: each lacks an overview reading */ paid: paidLeads, cap: 5, token: token(), asked: 0, preview: null, deeper, aio };
    $("#dlg").classList.remove("wide");
    renderRefresh();
    $("#dlg").showModal();
  }

  /* Check deeper: this keyword on this engine only, past the depth already searched, with the tools whose latest result
     didn't find the site. A tool that found it isn't asked again. */
  function checkDeeper(row, e) {
    if (!row) return;
    const view = row.engines[e];
    const missed = [view.main, ...view.others].filter((x) => x && x.status === "ok" && !x.p && K.tools.some((tool) => tool.name === x.tool));
    const now = Math.max(view.main?.depth || 10, ...missed.map((x) => x.depth || 10)), next = [20, 30, 50].find((d) => d > now) || 50;
    const stops = missed.length ? missed.every((x) => x.tool === "Semscraper") : mainOnly() === "Semscraper";
    if (stops && now >= 30) { UI.toast(t("Semscraper stops at page 3."), { kind: "info" }); return; }
    if (!missed.length) { openRefresh([row.keyword_id], [e], next); return; } // only a suspect result: the usual dialog
    const tools = missed.map((x) => x.tool), ready = tools.filter((n) => K.tools.find((tool) => tool.name === n)?.connected);
    openRefresh([row.keyword_id], [e], next, "pick", ready, { keyword: row.keyword, tools });
  }

  /* Semscraper never reads past page 3 (owner, 2026-12-24): when it's the only tool in play, Top 50 isn't offered. */
  const depthsFor = (r) => {
    const names = r.mode === "pick" ? [...r.picked] : mainOnly() ? [mainOnly()] : [];
    return names.length && names.every((n) => n === "Semscraper") ? [10, 20, 30] : [10, 20, 30, 50];
  };
  function syncDepths() {
    const r = K.refresh, select = $("#kwr-depth"), offered = depthsFor(r);
    r.depth = Math.min(r.depth, offered.at(-1));
    if (select && select.options.length !== offered.length) UI.setHTML(select, offered.map((d) => `<option value="${d}" ${r.depth === d ? "selected" : ""}>${t("Top")} ${d}</option>`).join(""));
  }
  function renderRefresh() {
    const r = K.refresh;
    r.depth = Math.min(r.depth, depthsFor(r).at(-1));
    const credit = (tool) => (tool.always_paid ? `${t("Paid on every search")} · ${t(tool.price)}${tool.paid_on ? "" : ` · ${t("paid use off")}`}` : tool.left === null ? t("No credits needed") : `${num(tool.left)}/${num(tool.of)} ${t("left")} · ${t(tool.refills === "one-time" ? "Never refills" : "Refills monthly")}`);
    const anyPaid = K.tools.some((tool) => tool.paid_on && tool.connected);
    const euroTool = K.tools.some((tool) => tool.paid_on && tool.connected && tool.currency === "EUR");
    // Check deeper: one keyword on one engine, its tools picked; only the tools that missed it show until All tools.
    const deep = r.deeper, only = deep && !deep.all ? new Set(deep.tools) : null, engine = [...r.engines][0];
    if (r.aio) { renderAioCheck(r); return; }
    UI.setHTML($("#dlg"), `
      <div class="dlg-head"><h2 id="dlg-title">${t(deep ? "Check deeper" : "Refresh keywords")}</h2><button class="icon-btn" data-close-dlg aria-label="${t("Close")}">${icon("x")}</button></div>
      <div class="dlg-body">
        ${deep ? `<p class="kwr-deeper-kw" style="margin-bottom:12px;display:flex;align-items:center;gap:8px" dir="auto">${logoMark(engine, name(engine))}<b>${esc(deep.keyword)}</b></p>`
          : `<p style="margin-bottom:12px"><b>${num(r.ids.length)}</b> ${t(r.ids.length === 1 ? "keyword" : "keywords")}</p>
        <fieldset style="border:0;padding:0;margin:0 0 8px"><legend class="small sec" style="padding:0;margin-bottom:6px;font-weight:500">${t("Engines")}</legend>
          ${offeredEngines().map(([id, label]) => `<label class="opt engine-opt"><input type="checkbox" class="chk" style="margin:0" data-kwr-engine="${id}" ${r.engines.has(id) ? "checked" : ""}>${logo(id, 16)}${label}</label>`).join("")}
        </fieldset>`}
        <label class="field" style="margin-bottom:6px"><span>${t("Depth")}</span><select class="select" id="kwr-depth">${depthsFor(r).map((d) => `<option value="${d}" ${r.depth === d ? "selected" : ""}>${t("Top")} ${d}</option>`).join("")}</select></label>
        ${deep ? `<div class="ref-tools-head"><span>${t(only ? "Tools that missed it" : "Tools")}</span>${only ? `<button type="button" class="link-btn" id="kwr-deeper-all">${t("All tools")}</button>` : ""}</div>`
          : `<div class="ref-tools-head"><span>${t("Tools")}</span><span class="seg" role="group" aria-label="${t("Tools")}"><button type="button" data-kwr-mode="auto" aria-pressed="${r.mode === "auto"}">${mainOnly() ? esc(t("Only {tool}").replace("{tool}", mainOnly())) : t("Automatic: free first")}</button><button type="button" data-kwr-mode="pick" aria-pressed="${r.mode === "pick"}">${t("Choose tools")}</button></span></div>`}
        <div class="tool-list ${r.mode === "auto" ? "auto" : ""}" id="kwr-tool-list">
          ${orderedTools().filter((tool) => !only || only.has(tool.name)).map((tool) => `<label class="tool-row" data-kwr-tool-row="${esc(tool.name)}">
            <input type="checkbox" class="chk" style="margin:0" data-kwr-tool="${esc(tool.name)}" ${r.picked.has(tool.name) ? "checked" : ""}>
            ${logo(tool.name, 22)}
            <span class="tool-main"><span class="t">${esc(t(tool.name))}</span><span class="d">${esc(credit(tool))}${tool.price && !tool.always_paid ? ` · ${t("then")} ${esc(t(tool.price))}` : ""}</span></span>
            <span class="tool-engines" role="img" aria-label="${esc(tool.engines.map(name).join(", "))}" data-tip="${esc(tool.engines.map(name).join(", "))}">${tool.engines.map((e) => logo(e, 14)).join("")}</span>
            <span class="tool-checks"></span></label>`).join("")}
        </div>
        ${anyPaid ? `<div class="paid-row"><label class="opt"><input type="checkbox" class="chk" style="margin:0" id="kwr-paid" ${r.paid ? "checked" : ""}>${t("Use paid credits after free ones")}</label>
          <label class="paid-cap" id="kwr-paid-cap" ${r.paid ? "" : "hidden"}>${t("Limit to")} $<input class="input" id="kwr-cap" type="number" autocomplete="off" min="1" step="1" value="${r.cap}"></label></div>${euroTool ? `<p class="help" style="margin:4px 0 0">${t("Euro prices count at $1.20 per €1 toward this limit.")}</p>` : ""}` : ""}
        <div id="kwr-summary" aria-live="polite"></div>
      </div>
      <div class="dlg-foot"><span class="left" id="kwr-foot"></span><button class="btn" data-close-dlg>${t("Cancel")}</button><button class="btn btn-main" id="kwr-confirm" disabled>${t(deep ? "Check deeper" : "Refresh")}</button></div>`);
    updatePreview();
  }

  /* Check AI Overviews' own view of the dialog (owner, 2026-11-23): Semscraper is the main tool here, SerpApi the fallback. It
     says which tool it will use, how many keywords, the price in euros and the free searches left, and runs only on Confirm. The
     server's mode "ai" keeps to those two tools, in that order: Semscraper when its paid use is on, SerpApi when it isn't, has
     no key, is resting after a block, or fails during the run. */
  function renderAioCheck(r) {
    const lead = t(r.aio.count === 1 ? "{n} keyword has no AI Overview check yet." : "{n} keywords have no AI Overview check yet.").replace("{n}", num(r.aio.count));
    const none = !aiTools().some((tool) => tool.connected);
    UI.setHTML($("#dlg"), `
      <div class="dlg-head"><h2 id="dlg-title">${t("Check AI Overviews for all keywords")}</h2><button class="icon-btn" data-close-dlg aria-label="${t("Close")}">${icon("x")}</button></div>
      <div class="dlg-body">
        <p style="margin-bottom:8px"><b>${esc(lead)}</b></p>
        ${none ? `<p class="note warn">${icon("triangle-alert")}<span>${t("Connect a tool that reads AI Overviews in Settings first.")}</span></p>` : ""}
        <div id="kwr-aio-plan" aria-live="polite">${none ? "" : `<p class="small muted" style="margin:0">${t("Loading…")}</p>`}</div>
        <div id="kwr-summary" aria-live="polite"></div>
      </div>
      <div class="dlg-foot"><span class="left" id="kwr-foot"></span><button class="btn" data-close-dlg>${t("Cancel")}</button><button class="btn btn-main" id="kwr-confirm" style="white-space:normal;height:auto;min-height:36px;text-align:center" disabled>${t("Check AI Overviews")}</button></div>`);
    if (!none) updateAioPreview();
  }

  const euro = (n) => new Intl.NumberFormat(UI.locale(), { style: "currency", currency: "EUR" }).format(n);
  /* "about €0.05", or "less than €0.01" for a price that rounds to nothing. */
  const aboutEuro = (n) => (n > 0 && n < 0.005 ? t("less than {money}").replace("{money}", euro(0.01)) : t("about {money}").replace("{money}", euro(n)));

  async function updateAioPreview() {
    const r = K.refresh;
    if (!r?.aio) return;
    const asked = ++r.asked, confirm = $("#kwr-confirm"), box = $("#kwr-aio-plan");
    confirm.disabled = true;
    const sem = (K.tools || []).find((tool) => tool.name === "Semscraper"), serp = (K.tools || []).find((tool) => tool.name === "SerpApi");
    r.paid = Boolean(sem?.connected && sem.paid_on);
    let answer;
    try { answer = await api("POST", "refresh/preview", refreshBody()); } catch (err) {
      if (asked !== r.asked) return;
      UI.setHTML(box, `<p class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></p>`);
      return;
    }
    if (asked !== r.asked || K.refresh !== r) return;
    r.preview = answer;
    const used = answer.tools.filter((p) => p.checks), main = used[0], n = used.reduce((sum, p) => sum + p.checks, 0);
    const lines = [];
    if (main) {
      const words = main.always_paid
        ? plural2(main.checks, "{tool} checks {n} keyword: {money}.", "{tool} checks {n} keywords: {money}.", { tool: brandLabel(main.name), money: esc(aboutEuro(answer.cost_eur)) })
        : plural2(main.checks, "{tool} checks {n} keyword, free: uses {c} of your {left} free searches.", "{tool} checks {n} keywords, free: uses {c} of your {left} free searches.", { tool: brandLabel(main.name), c: esc(num(main.credits)), left: esc(num(main.left ?? 0)) });
      lines.push(`<p class="kwr-aio-tool" id="kwr-cost" style="margin:0 0 8px">${words}</p>`);
      if (main.always_paid && main.free_serps_left !== null && main.free_serps_left !== undefined) {
        lines.push(`<p class="small sec" style="margin:0 0 8px">${esc(t("About {n} of the first {of} free Semscraper searches left, by the app's count. Free ones cost nothing.").replace("{n}", num(main.free_serps_left)).replace("{of}", num(main.free_serps_of || 1000)))}</p>`);
      }
      if (used.length > 1) lines.push(`<p class="small sec" style="margin:0 0 8px">${plural2(used[1].checks, "{tool} checks the last {n}.", "{tool} checks the last {n}.", { tool: brandLabel(used[1].name) })}</p>`);
    } else lines.push(`<p class="small sec" style="margin:0">${t("Nothing to check.")}</p>`);
    // Semscraper is the main tool here: say why it isn't the one used, and offer the one click that changes it.
    if (main && !main.always_paid && sem) {
      if (!sem.connected) lines.push(`<p class="note" style="margin:0 0 8px">${icon("info")}<span>${t("Semscraper reads AI Overviews for €0.30 per 1,000. Paste its key in Settings to use it first.")} <button type="button" class="link-btn" data-kwr-connect="Semscraper">${t("Connect")}</button></span></p>`);
      else if ((answer.paid_off || []).includes("Semscraper")) lines.push(`<p class="note" style="margin:0 0 8px">${icon("info")}<span>${t("Semscraper's paid use is off, so SerpApi checks them for free.")} <button type="button" class="link-btn" id="kwr-aio-paid-on">${t("Use Semscraper (€0.30 per 1,000)")}</button></span></p>`);
      else if ((answer.blocked || []).some((b) => b.name === "Semscraper")) lines.push(`<p class="note warn" style="margin:0 0 8px">${icon("triangle-alert")}<span>${t("Semscraper is resting after a block, so SerpApi checks them.")}</span></p>`);
    }
    if (main?.always_paid && serp?.connected) lines.push(`<p class="small sec" style="margin:0">${icon("info")} ${t("If Semscraper fails, SerpApi takes over, on its free searches.")}</p>`);
    if (answer.runs_out_after !== null) lines.push(`<p class="note warn" style="margin:8px 0 0">${icon("triangle-alert")}<span>${t("Runs out after")} ${num(answer.runs_out_after)} ${t(answer.runs_out_after === 1 ? "check" : "checks")}.</span></p>`);
    UI.setHTML(box, lines.join(""));
    UI.setHTML($("#kwr-summary"), "");
    confirm.disabled = !answer.checks;
    const label = used.length === 1 ? plural2(n, "Check with {tool} · {n} search", "Check with {tool} · {n} searches", { tool: brandLabel(used[0].name) }) : plural2(n, "Check · {n} search", "Check · {n} searches");
    UI.setHTML(confirm, answer.checks ? (answer.cost_eur ? `${label} · ${esc(aboutEuro(answer.cost_eur))}` : label) : esc(t("Check AI Overviews")));
    $("#kwr-foot").textContent = answer.checks && !answer.cost_eur && !answer.cost ? t("No charge.") : "";
  }

  function orderedTools() {
    const r = K.refresh;
    const first = [...r.engines][0] || "google", order = K.order[first] || [];
    const place = (tool) => { const at = order.indexOf(tool.name); return at < 0 ? 99 : at; };
    return [...K.tools].sort((a, b) => place(a) - place(b));
  }

  async function updatePreview() {
    const r = K.refresh;
    if (!r) return;
    syncDepths();
    const asked = ++r.asked;
    const confirm = $("#kwr-confirm"), box = $("#kwr-summary");
    confirm.disabled = true;
    $("#kwr-tool-list").classList.toggle("auto", r.mode === "auto");
    if (!r.engines.size || (r.mode === "pick" && !r.picked.size)) {
      UI.setHTML(box, `<p class="note" style="margin:10px 0 0">${icon("info")}<span>${t(!r.engines.size ? "Pick an engine." : "Pick a tool.")}</span></p>`);
      UI.setHTML(confirm, esc(t(r.deeper ? "Check deeper" : "Refresh"))); // never the last plan's count on a button that can't run
      $("#kwr-foot").textContent = "";
      r.preview = null;
      paintToolRows(null);
      return;
    }
    let answer;
    try { answer = await api("POST", "refresh/preview", refreshBody()); } catch (err) {
      if (asked !== r.asked) return;
      UI.setHTML(box, `<p class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></p>`);
      return;
    }
    if (asked !== r.asked || K.refresh !== r) return;
    r.preview = answer;
    paintToolRows(answer);
    const plural = (n, one, many) => `${num(n)} ${t(n === 1 ? one : many)}`;
    const notes = [];
    if (answer.no_tools_for.length) notes.push(`<p class="note warn" style="margin:10px 0 0">${icon("triangle-alert")}<span>${t("No tool can search")} ${esc(answer.no_tools_for.map(name).join(", "))}. ${t("It will be skipped.")} ${t("Connect one in Settings.")}</span></p>`);
    if (r.mode === "pick") (answer.blocked || []).filter((b) => r.picked.has(b.name)).forEach((b) => {
      const tool = K.tools.find((x) => x.name === b.name), covers = [...r.engines].filter((e) => tool?.engines.includes(e));
      const others = K.tools.filter((x) => x.name !== b.name && x.connected && !x.manual_only && covers.some((e) => x.engines.includes(e)) && !answer.blocked.some((y) => y.name === x.name)).map((x) => t(x.name));
      notes.push(`<p class="note warn" style="margin:10px 0 0">${icon("triangle-alert")}<span>${esc(t(b.name))} ${t("hit a bot check")} ${esc(window.COMP.ago(b.at))}, ${t("so it will probably stop at once.")}${others.length ? ` ${t("Pick one of these instead:")} ${esc(others.join(", "))}.` : ""}</span></p>`);
    });
    if (answer.runs_out_after !== null) notes.push(`<p class="note warn" style="margin:10px 0 0">${icon("triangle-alert")}<span>${t("Runs out after")} ${plural(answer.runs_out_after, "check", "checks")}.</span></p>`);
    if (answer.running.length) notes.push(`<p class="note" style="margin:10px 0 0">${icon("info")}<span>${t("Already refreshing:")} ${esc(answer.running.slice(0, 5).map((x) => `${x.keyword}${x.by ? ` (${`${t("by")} ${x.by}`})` : ""}`).join(", "))}${answer.running.length > 5 ? ` +${answer.running.length - 5}` : ""}</span></p>`);
    if (answer.recent.length || r.includeRecent) notes.push(`<div style="margin:10px 0 0">${answer.recent.length ? `<p class="small sec" style="margin:0 0 4px" dir="auto">${t("Checked within")} ${num(answer.just_checked_hours)} ${t("h, left out:")} ${esc(answer.recent.slice(0, 5).map((x) => x.keyword).join(", "))}${answer.recent.length > 5 ? ` +${answer.recent.length - 5}` : ""}</p>` : ""}<label class="opt small"><input type="checkbox" class="chk" style="margin:0" id="kwr-recent" ${r.includeRecent ? "checked" : ""}>${t("Refresh them too")}</label></div>`);
    if (r.mode === "pick" && r.picked.has("Browser on this Mac")) notes.push(`<p class="note" style="margin:10px 0 0">${icon("info")}<span>${t("Uses a real browser on this Mac; stops at the first captcha.")}</span></p>`);
    const sum = answer.checks ? `<p class="small kwr-cost" id="kwr-cost" style="margin:0">${costLine(answer)}</p>` : `<p class="small sec" style="margin:0">${t("Nothing to check.")}</p>`;
    const hadFocus = document.activeElement?.id === "kwr-recent";
    UI.setHTML(box, sum + notes.join(""));
    if (hadFocus) $("#kwr-recent")?.focus(); // the summary is redrawn, and the keyboard stays where it was
    confirm.disabled = !answer.checks;
    UI.setHTML(confirm, answer.checks ? confirmWords(answer) : esc(t(r.deeper ? "Check deeper" : "Refresh")));
    // "Free tools only" only when it's true: every planned search is on a tool that needs no credits.
    const used = answer.tools.filter((p) => p.checks);
    $("#kwr-foot").textContent = used.length && used.every((p) => p.left === null && !p.paid_credits) ? t("Free tools only") : "";
  }
  const money = (n) => new Intl.NumberFormat(UI.locale(), { style: "currency", currency: "USD" }).format(n);
  /* Dollars and euros, each in its own currency: "$0.50 + €0.05". A euro price under a cent keeps its own digits: €0.0003. */
  const moneyBoth = (answer) => [answer.cost ? money(answer.cost) : "", answer.cost_eur ? new Intl.NumberFormat(UI.locale(), { style: "currency", currency: "EUR", maximumFractionDigits: answer.cost_eur < 0.01 ? 4 : 2 }).format(answer.cost_eur) : ""].filter(Boolean).join(" + ");
  // The sentence escaped, then its values put in: numbers, and a tool as its logo and name (HTML).
  const plural2 = (n, one, many, values) => Object.entries({ n: esc(num(n)), ...values }).reduce((out, [k, v]) => out.split(`{${k}}`).join(v), esc(t(n === 1 ? one : many)));
  /* One plain line: what this spends from each tool's free searches, what is paid, and what it costs. */
  function costLine(answer) {
    const parts = [];
    answer.tools.filter((p) => p.checks).forEach((p) => {
      const tool = brandLabel(p.name);
      if (p.left === null) parts.push(plural2(p.checks, "{n} {tool} search, no credits needed", "{n} {tool} searches, no credits needed", { tool }));
      if (p.left !== null && p.credits) parts.push(plural2(p.credits, "Uses {n} of your {left} free {tool} search", "Uses {n} of your {left} free {tool} searches", { tool, left: esc(num(p.left)) }));
      if (p.paid_credits) parts.push(plural2(p.paid_credits, "{n} paid {tool} search", "{n} paid {tool} searches", { tool }));
    });
    const end = esc(answer.cost || answer.cost_eur ? t("Up to {money}.").replace("{money}", moneyBoth(answer)) : t("No charge."));
    return `${parts.join(" · ")}${parts.length ? ". " : ""}${end}`;
  }
  /* The button names the cost: "Check with SerpApi · 2 searches", "Refresh · 14 searches", "… · up to $0.50". */
  function confirmWords(answer) {
    // One search per keyword and engine, the same count the tool rows show. Credits (2 on SerpApi when Google sends an AI
    // Overview, 10 a page on HasData) are said in the cost line, never added in here: 131 + 25 checks read as "181" before.
    const used = answer.tools.filter((p) => p.checks), n = used.reduce((sum, p) => sum + p.checks, 0);
    const label = K.refresh?.deeper || K.refresh?.aio
      ? (used.length === 1 ? plural2(n, "Check with {tool} · {n} search", "Check with {tool} · {n} searches", { tool: brandLabel(used[0].name) }) : plural2(n, "Check · {n} search", "Check · {n} searches"))
      : plural2(n, "Refresh · {n} search", "Refresh · {n} searches");
    return answer.cost || answer.cost_eur ? esc(t("{label} · up to {money}")).replace("{label}", label).replace("{money}", esc(moneyBoth(answer))) : label;
  }

  function paintToolRows(answer) {
    const r = K.refresh;
    orderedTools().forEach((tool) => {
      const row = $$("[data-kwr-tool-row]").find((x) => x.dataset.kwrToolRow === tool.name);
      if (!row) return;
      const planned = answer?.tools.find((x) => x.name === tool.name);
      const fits = [...r.engines].some((e) => tool.engines.includes(e));
      const usable = tool.connected && fits, pick = r.mode === "pick";
      row.classList.toggle("off", !usable || (!pick && tool.manual_only));
      const box = $("input", row);
      box.disabled = !pick || !usable;
      const checks = planned?.checks || 0;
      const rest = (answer?.blocked || []).find((b) => b.name === tool.name);
      const restTip = rest ? `${translateSentences(rest.why)} ${t("Automatic runs try it again in")} ${num(Math.max(1, Math.ceil((new Date(rest.until).getTime() - Date.now()) / 3600000)))} h.` : "";
      const words = !tool.connected ? (tool.manual_only ? "" : `<button type="button" class="link-btn" data-kwr-connect="${esc(tool.name)}">${t("Connect")}</button>`)
        : !fits ? `<span class="quiet">${t("Not for these engines")}</span>`
        : !pick && tool.manual_only ? `<span class="quiet">${t("Only if picked")}</span>`
        : rest && !pick ? `<span class="quiet" data-tip="${esc(restTip)}">${t("Skipped: bot check")}<span class="sr">. ${esc(restTip)}</span></span>`
        : checks ? `${rest ? `<span data-tip="${esc(restTip)}" role="img" aria-label="${esc(restTip)}">${icon("triangle-alert", "warn")}</span> ` : ""}${num(checks)} ${t(checks === 1 ? "check" : "checks")}${planned.paid_credits ? ` · ${num(planned.paid_credits)} ${t("paid")}` : ""}` : "";
      UI.setHTML($(".tool-checks", row), words);
    });
  }

  async function confirmRefresh(button) {
    const r = K.refresh;
    button.disabled = true; // the first click of a double click wins, and the token makes a second one harmless anyway
    let run;
    try { run = await api("POST", "refresh/runs", { ...refreshBody(true), token: r.token }); } catch (err) {
      UI.setHTML($("#kwr-summary"), `<p class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></p>`);
      button.disabled = false;
      return;
    }
    $("#dlg").close();
    UI.ignoreClicks();
    remember(run, r.ids, [...r.engines]);
    K.refresh = null;
    K.selected.clear();
    if (run.excluded?.length) UI.toast(`${t("Already refreshing:")} ${run.excluded.slice(0, 3).map((x) => `${x.keyword}${x.by ? ` (${x.by})` : ""}`).join(", ")}`, { kind: "info" });
    follow(run);
    if (state.route === "keywords") UI.render({ keepScroll: true });
  }

  // ---- tray -----------------------------------------------------------------------------------
  /* What a Refresh started here checks, and each one's position before it, so its end can say what moved. */
  K.runInfo = new Map();
  function remember(run, ids, engines) {
    if (!run?.id) return;
    const want = new Set(ids.map(Number)), before = new Map();
    (K.data?.rows || []).forEach((row) => { if (want.has(row.keyword_id)) engines.forEach((e) => { const m = row.engines[e]?.main; before.set(`${row.id}|${e}`, m?.status === "ok" ? m.p || null : null); }); });
    K.runInfo.set(run.id, { ids: want, engines, before, started: Date.now() });
  }
  /* Up, down (the app's own Change, same tool only) and new in the top 10, on the keywords this Refresh checked. */
  function movesOf(info) {
    const out = { up: [], down: [], top10: [], left10: [], rows: new Set() };
    (K.data?.rows || []).forEach((row) => {
      if (!info.ids.has(row.keyword_id)) return;
      info.engines.forEach((e) => {
        const view = row.engines[e], m = view?.main;
        if (!m || m.status !== "ok" || m.age_days === null || m.age_days * 864e5 > Date.now() - info.started + 120000) return; // not checked by this run
        // The same like-for-like rule as Change (view.move, view.was), never the last result of any tool.
        if (goesUp(view)) { out.up.push(row.id); out.rows.add(row.id); }
        if (goesDown(view)) { out.down.push(row.id); out.rows.add(row.id); }
        const step = top10Step(view);
        if (step > 0) { out.top10.push(row.id); out.rows.add(row.id); }
        if (step < 0) { out.left10.push(row.id); out.rows.add(row.id); }
      });
    });
    return out;
  }
  function movedWords(moves) {
    const bits = [];
    if (moves.up.length) bits.push(fill("{n} up", num(moves.up.length)));
    if (moves.down.length) bits.push(fill("{n} down", num(moves.down.length)));
    if (moves.top10.length) bits.push(state.lang === "fr" && moves.top10.length === 1 ? "1 nouveau dans le top 10" : fill("{n} new in top 10", num(moves.top10.length)));
    if (moves.left10.length) bits.push(state.lang === "fr" && moves.left10.length === 1 ? "1 sorti du top 10" : fill("{n} dropped out of top 10", num(moves.left10.length)));
    return bits.join(" · ");
  }
  /* One tray, one block per Refresh: a second Refresh (another keyword, Check deeper, a panel Refresh) can start while the
     first one runs; the server leaves out any keyword already being checked and names it. K.runs: run id → { run, poll }. */
  const runBlock = (id) => $(`#tray [data-run="${id}"]`);
  function dropBlock(block) {
    const tray = block?.closest("#tray");
    block?.remove();
    if (tray && !tray.querySelector(".kwr-run")) $("#tray-root").replaceChildren();
  }
  function follow(run) {
    if (!run || K.runs.has(run.id)) return;
    let tray = $("#tray");
    if (!tray) { UI.setHTML($("#tray-root"), `<div class="tray" id="tray" role="status"></div>`); tray = $("#tray"); }
    tray.classList.remove("pill");
    // Stopping a Refresh is a change: only someone who can edit Keywords, Competitors or AI search gets the button.
    const canStop = () => !window.ACCESS || ["keywords", "competitors", "ai"].some((s) => window.ACCESS.canEdit(s));
    // A finished run's block (Stopped, failures to retry) gives way to the new one, as the old single tray did; running ones stay.
    tray.querySelectorAll(".kwr-run").forEach((old) => { if (!K.runs.has(Number(old.dataset.run))) old.remove(); });
    const block = document.createElement("div");
    block.className = "kwr-run"; block.dataset.run = run.id;
    UI.setHTML(block, `<div class="top">${icon("refresh-cw", "spin")}<span class="tray-title">${t("Refreshing")}</span><span class="end tabular tray-count"></span></div>
      <div class="bar"><i class="tray-bar"></i></div>
      <div class="msg tray-msg"></div>
      <div class="tray-actions" style="margin-top:8px">${canStop() ? `<button class="btn btn-small kwr-stop" data-stop="${run.id}">${t("Stop")}</button>` : ""}</div>`);
    tray.append(block);
    K.runs.set(run.id, { run, poll: null });
    paintTray(run);
    startPoll(run.id);
  }
  function paintTray(run) {
    const block = runBlock(run.id), done = run.done + run.failed + run.not_run;
    if (!block) return;
    $(".tray-count", block).textContent = `${num(done)} / ${num(run.total)}`;
    $(".tray-bar", block).style.setProperty("--p", run.total ? done / run.total : 0);
    const bits = [];
    if (run.keywords?.length === 1) bits.push(run.keywords[0]);
    if (run.moved) bits.push(`${t(run.moved.from)} ${t(run.moved.why || "stopped working")}, ${t("continuing with")} ${t(run.moved.to)}`);
    if (run.by && run.by !== window.ME?.name) bits.push(`${t("started by")} ${run.by}`);
    $(".tray-msg", block).textContent = bits.join(" · ");
  }
  /* Each run is followed with the app's one poller (COMP.poll in competitors.js): it pauses while the tab is hidden, waits longer
     after each failure, respects a 429 cool-down, and stops on 404 or 401 or after 6 failures in a row (F21). */
  function startPoll(id) {
    const entry = K.runs.get(id);
    if (!entry) return;
    entry.poll?.stop?.();
    entry.poll = window.COMP.poll(async () => {
      if (K.runs.get(id) !== entry) return false;
      const run = await api("GET", `refresh/runs/${id}`);
      entry.run = run;
      paintTray(run);
      if (run.status === "queued" || run.status === "running") return true;
      finishTray(run);
      return false;
    }, { every: 1000, grow: 1.15, slowest: 15000, errors: 6, onEnd: (why, err) => { if ((why === "gone" || why === "errors" || why === "ceiling") && K.runs.get(id) === entry) lostTray(id, why === "errors" ? err?.message || "" : ""); } });
  }
  function lostTray(id, message) {
    K.runs.get(id)?.poll?.stop?.(); K.runs.delete(id);
    const block = runBlock(id);
    if (!block) return;
    UI.setHTML($(".top", block), `${icon("triangle-alert", "warn")}<span>${esc(t("Lost track of this Refresh"))}</span>`);
    $(".tray-msg", block).textContent = message ? `${t(message)} ${t("Progress is saved. Reload to see it.")}` : t("Progress is saved. Reload to see it.");
    UI.setHTML($(".tray-actions", block), `<button class="btn btn-small kwr-tray-close">${t("Close")}</button>`);
  }
  function finishTray(run) {
    K.runs.delete(run.id);
    const saved = `${num(run.done)} ${t("saved")}${run.failed ? ` · ${num(run.failed)} ${t("failed")}` : ""}`;
    const title = run.status === "cancelled" ? `${t("Stopped")} · ${saved}` : run.status === "stopped" ? `${t(/No free tools left/.test(run.stop_reason || "") ? "Stopped: no free tools left" : "Stopped")} · ${saved}` : `${t("Finished")} · ${saved}`;
    const block = runBlock(run.id);
    if (block) {
      UI.setHTML($(".top", block), `${run.status === "done" && !run.failed ? icon("circle-check", "good") : icon("triangle-alert", "warn")}<span class="tray-title">${esc(title)}</span>`);
      UI.setHTML($(".tray-actions", block), run.status === "stopped" ? `<button class="btn btn-small kwr-tray-close">${t("Close")}</button>` : "");
      const why = run.stop_reason ? translateSentences(run.stop_reason) : "";
      // Which searches failed and why, with a Retry for those only. The run lists them in `failures` (keyword, engine, error).
      const fails = Array.isArray(run.failures) ? run.failures : [];
      if (why) UI.setHTML($(".tray-msg", block), trayFails([], run.stop_reason));
      if (run.failed && fails.length) {
        UI.setHTML($(".tray-msg", block), `${trayFails(fails, run.stop_reason)}${run.spent ? `<p class="small muted" style="margin:6px 0 0">${t("Only successful searches were charged.")}</p>` : ""}`);
        const ids = [...new Set(fails.map((f) => f.keyword_id).filter(Boolean))], engines = [...new Set(fails.map((f) => f.engine).filter(Boolean))];
        UI.setHTML($(".tray-actions", block), `${ids.length ? `<button class="btn btn-small btn-main kwr-tray-retry" data-ids="${ids.join(",")}" data-engines="${esc(engines.join(","))}">${icon("refresh-cw")}${t("Refresh")} (${num(ids.length)})</button> ` : ""}<button class="btn btn-small kwr-tray-close">${t("Close")}</button>`);
      } else if (run.failed) {
        // Older answers have no list: say so plainly, and keep the block until it's closed.
        $(".tray-msg", block).textContent = `${why ? `${why} ` : ""}${t("The keyword's own panel shows each failed check.")}`;
        UI.setHTML($(".tray-actions", block), `<button class="btn btn-small kwr-tray-close">${t("Close")}</button>`);
      }
    }
    document.dispatchEvent(new CustomEvent("seocc:refresh-done", { detail: { id: run.id, status: run.status, done: run.done } })); // other screens showing checks
    const info = K.runInfo.get(run.id);
    K.runInfo.delete(run.id);
    K.stale = true; K.queries = {}; window.RankTrends?.stale();
    load().then(() => {
      if (K.panel) loadPanel(K.panel);
      if (!block?.isConnected) return;
      // What moved, with a button that shows just those keywords. A result with something in it stays until it's closed.
      // Any run that saved checks says what moved, a stopped one too: its saved results are as real as a finished run's.
      const moves = info && run.done > 0 ? movesOf(info) : null;
      if (moves?.rows.size) {
        K.runFilter = moves.rows;
        UI.setHTML($(".top", block), `${run.failed ? icon("triangle-alert", "warn") : icon("circle-check", "good")}<span class="tray-title">${esc(`${t(run.status === "done" ? "Finished" : "Stopped")} · ${movedWords(moves)}${run.failed ? ` · ${num(run.failed)} ${t("failed")}` : ""}`)}</span>`);
        if (!run.failed && !run.stop_reason) $(".tray-msg", block).textContent = `${num(run.done)} ${t("saved")}`;
        const rest = $(".tray-actions", block).innerHTML; // a Refresh of the failed ones, when there are some, stays
        UI.setHTML($(".tray-actions", block), `<button class="btn btn-small btn-main kwr-tray-moved" data-engines="${esc(info.engines.join(","))}">${t("Show them")}</button> ${rest.includes("kwr-tray-close") ? rest.replace("btn-main ", "") : `${rest}<button class="btn btn-small kwr-tray-close">${t("Close")}</button>`}`);
        if (state.route === "keywords") UI.render({ keepScroll: true }); // the This Refresh chip
        return;
      }
      if (info && run.status === "done" && !run.failed && !run.stop_reason) $(".tray-msg", block).textContent = t("Nothing moved");
      if (run.status !== "stopped" && !run.failed) {
        // Alone in the tray, it shrinks to a pill first; beside other runs, it just goes.
        setTimeout(() => { const tray = block.closest("#tray"); if (tray && tray.querySelectorAll(".kwr-run").length === 1) tray.classList.add("pill"); }, 5000);
        setTimeout(() => dropBlock(block), 9000);
      }
    });
  }
  // A server sentence is English: each one is translated if it's known, and stays readable if it isn't.
  const translateSentences = (text) => text.split(/(?<=\.)\s+/).map((part) => t(part)).join(" ");

  /* The tray's failed searches: one line per tool and error with a count, then each keyword with its engine's logo. A tool's stop
     reason joins its line ("dropped after 3 in a row"); one with no failed rows gets a line of its own. The whole sentences are
     the tooltips. [pattern, its own line, joined to a line, the tooltip when the server's sentence isn't the best one] */
  const STOPS = [
    [/\bfailed (\d+) searches in a row\b/i, "Dropped after {n} in a row", "dropped after {n} in a row", "It failed {n} searches in a row, so this Refresh stopped using it."],
    [/no free (?:checks|searches) left|no credits left|checks for this hour/i, "No free checks left", "no free checks left"],
    [/bot check|captcha/i, "Blocked by a bot check", "blocked by a bot check"],
    [/slow down/i, "Asked to slow down", "asked to slow down"],
    [/refused the key/i, "Key refused", "key refused"],
    [/can't read/i, "Unreadable answer", "unreadable answer"],
  ];
  const sentencesOf = (text) => String(text || "").trim().split(/(?<=\.)\s+/).filter(Boolean);
  function toolNamed(sentence, names) {
    const hit = names.find((n) => sentence.startsWith(`${n} `) || sentence.startsWith(`${n}'s `));
    if (hit) return hit;
    return /browser backup|captcha/i.test(sentence) ? "Browser on this Mac" : "";
  }
  // One entry per tool: a sentence that names none ("The app won't bypass it.") belongs to the one before it.
  function stopsOf(text, names) {
    const out = [];
    sentencesOf(text).forEach((s) => {
      const tool = toolNamed(s, names), last = out[out.length - 1];
      if (!tool && last?.tool) last.text += ` ${s}`;
      else out.push({ tool, text: s });
    });
    return out.map((r) => {
      const hit = r.tool && STOPS.find(([re]) => re.test(r.text)), full = translateSentences(r.text);
      if (!hit) return { ...r, own: "", fold: t("dropped"), tip: full };
      const n = r.text.match(hit[0])[1] || "", fill = (words) => t(words).split("{n}").join(n ? num(Number(n)) : "");
      return { ...r, own: fill(hit[1]), fold: fill(hit[2]), tip: hit[3] ? fill(hit[3]) : full };
    });
  }
  // A failed search's error in a few words ("Empty answer (200)", from UI.errorParts), and its whole sentence for the tooltip.
  function failWords(error) {
    const [head = "", ...rest] = sentencesOf(error);
    const parts = UI.errorParts ? UI.errorParts(head.replace(/^(The request failed: \w+)\.$/, "$1")) : { words: UI.errorWords(head), full: "" };
    const after = rest.length ? translateSentences(rest.join(" ")) : "";
    return { words: parts.words || t("The search failed."), full: [parts.full || (after ? translateSentences(head) : ""), after].filter(Boolean).join(" ") };
  }
  function trayFails(fails, stopReason) {
    const names = [...new Set([...(K.tools || []).map((x) => x.name), ...Object.keys(CONN_ID), ...fails.map((f) => f.tool).filter(Boolean)])].sort((a, b) => b.length - a.length);
    const groups = new Map();
    fails.forEach((f) => {
      const key = `${f.tool || ""}|${f.error || ""}`;
      if (!groups.has(key)) groups.set(key, { tool: f.tool || "", error: f.error || "", rows: [] });
      groups.get(key).rows.push(f);
    });
    const stops = stopsOf(stopReason, names);
    stops.forEach((s) => { const g = s.tool && [...groups.values()].find((x) => x.tool === s.tool && !x.stop); if (g) { g.stop = s; s.used = true; } });
    const tipped = (tip, html) => `<span${tip ? ` data-tip="${esc(tip)}"` : ""}>${html}${tip ? `<span class="sr">. ${esc(tip)}</span>` : ""}</span>`;
    // The words may name the tool already, and that name gets its logo on screen (brands.js), so it isn't drawn twice.
    const lead = (tool, words) => (tool && !words.includes(tool) && !words.includes(t(tool)) ? logoMark(tool, t(tool)) : "");
    let rowsLeft = 20; // keyword rows shown, as before; each line's count still covers every one
    const lines = [...groups.values()].map((g) => {
      const { words, full } = failWords(g.error), shown = g.rows.slice(0, Math.max(0, rowsLeft));
      rowsLeft -= shown.length;
      const head = `${esc(words)}${g.rows.length > 1 ? ` ×${num(g.rows.length)}` : ""}${g.stop ? ` · ${esc(g.stop.fold)}` : ""}`;
      const charged = g.rows.some((f) => f.timed_out) ? `<li class="kwr-fk why">${esc(t("May have been charged: a Retry spends again."))}</li>` : "";
      const more = g.rows.length > shown.length ? `<li class="kwr-fk muted">+${num(g.rows.length - shown.length)}</li>` : "";
      return `<li class="kwr-fg">${lead(g.tool, words)}${tipped([full, g.stop?.tip].filter(Boolean).join(" "), head)}</li>${charged}${shown.map((f) => `<li class="kwr-fk"><span class="k">${KeywordLink.html(f.keyword || "", { id: f.keyword_id })}</span>${f.engine ? logoMark(f.engine, name(f.engine), 14) : ""}</li>`).join("")}${more}`;
    });
    stops.filter((s) => !s.used).forEach((s) => lines.push(s.own ? `<li class="kwr-fg">${logoMark(s.tool, t(s.tool))}${tipped(s.tip, esc(s.own))}</li>` : `<li class="kwr-fg kwr-plain"><span>${esc(s.tip)}</span></li>`));
    return lines.length ? `<ul class="tray-fails kwr-fails">${lines.join("")}</ul>` : "";
  }

  // ---- side panel -----------------------------------------------------------------------------
  const rowById = (id) => K.data?.rows.find((row) => row.id === id);
  async function openKeyword(id, opener) {
    const row = rowById(id);
    if (!row) return;
    const e = engineOf();
    K.panel = { id, siteId: row.site_id, keywordId: row.keyword_id, engine: e, table: false, line: null };
    $$("tr.open").forEach((tr) => tr.classList.remove("open"));
    $$("#kw-table tbody tr").find((tr) => tr.dataset.kwrRow === id)?.classList.add("open");
    UI.openPanel(`${UI.panelHead(row.keyword, `${esc(name(e))}`)}<div class="panel-body">${UI.skeleton ? UI.skeleton("panel") : `<p class="muted">${t("Loading…")}</p>`}</div>`, opener, simple() ? { wide: true } : null); // the simpler screens' 760 px row panel frame
    UI.syncUrl(); // the address names the open keyword, so a reload or a pasted link opens it again
    await loadPanel(K.panel);
  }
  async function loadPanel(info) {
    let detail;
    try { detail = await api("GET", `rankings/${info.keywordId}?site_id=${info.siteId}&engine=${info.engine}`); } catch (err) {
      if (K.panel === info && $("#panel")) UI.setHTML($("#panel"), `${UI.panelHead(t("Keywords"))}<div class="panel-body"><p class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></p></div>`);
      return;
    }
    if (K.panel !== info || !$("#panel")) return;
    info.detail = detail;
    paintPanel(info);
  }

  function chart(line) {
    const points = line.points;
    const known = points.map((p) => p.p).filter(Boolean);
    if (known.length < 2) return `<p class="note">${icon("info")}<span>${t("Needs 2 checks, same tool")}</span></p>`;
    const w = 440, h = 160, left = 26, right = 8, top = 10, bottom = 28;
    // Even steps from 1 (1, 2, 3 … or 1, 3, 5 … or 1, 6, 11 …), at most five lines, the last one at or past the worst position.
    const step = [1, 2, 5, 10, 20, 25, 50].find((n) => (Math.max(...known) - 1) / n <= 4) || 50;
    const hi = 1 + step * Math.max(1, Math.ceil((Math.max(...known) - 1) / step));
    const x = (i) => left + (points.length === 1 ? 0 : (i / (points.length - 1)) * (w - left - right));
    const y = (v) => top + ((v - 1) / Math.max(1, hi - 1)) * (h - top - bottom);
    const ticks = Array.from({ length: Math.round((hi - 1) / step) + 1 }, (_, i) => 1 + i * step);
    // A check beyond the depth leaves a gap, never a line down to a made-up number. A suspect result is a hollow dot on no line.
    let path = "", pen = false;
    points.forEach((p, i) => { if (!p.p || p.suspect) { pen = false; return; } path += `${pen ? "L" : "M"}${x(i).toFixed(1)},${y(p.p).toFixed(1)}`; pen = true; });
    const dateOf = (p) => UI.fmtDateOnly(p.at.slice(0, 10));
    const dots = points.map((p, i) => (p.p ? `<circle cx="${x(i).toFixed(1)}" cy="${y(p.p).toFixed(1)}" r="4" fill="${p.suspect ? "var(--panel-solid)" : "var(--series-1)"}" stroke="${p.suspect ? "var(--series-1)" : "var(--panel-solid)"}" stroke-width="2" data-tip="${esc(dateOf(p))}: #${p.p}${p.suspect ? ` · ${esc(t("Suspect result"))}` : ""}"/>` : "")).join("");
    const edges = [0, points.length - 1];
    return `<svg class="chart" viewBox="0 0 ${w} ${h}" role="img" aria-label="${t("Position history")}: ${esc(points.map((p) => `${dateOf(p)} ${p.p ? `#${p.p}` : `>${line.depth}`}`).join(", "))}">
      ${ticks.map((v) => `<line x1="${left}" x2="${w - right}" y1="${y(v)}" y2="${y(v)}" stroke="var(--line)"/><text x="${left - 6}" y="${y(v) + 4}" text-anchor="end">${v}</text>`).join("")}
      ${edges.map((i, n) => `<text x="${x(i)}" y="${h - 6}" text-anchor="${n ? "end" : "start"}">${esc(dateOf(points[i]))}</text>`).join("")}
      <path class="chart-line" d="${path}"/>${dots}</svg>`;
  }

  /* ---- Position over time, with what was done (plan step 2, Mickaz screenshots 2-3) ---------------------------------------
     Search Console's daily position (or our own checks) on a date axis, a dashed line on each day something was done
     (a bought link, an edit to the keyword's page, a finished task) and a shaded band for each Google update and traffic
     boost. Under it, "What we did": the same things as a list, with one chip per kind to hide or show it; pointing at a row
     lights its line. Labels never sit on the chart itself: they collide, and a phone has no hover. */
  const TL_SPANS = [[90, "3 months"], [180, "6 months"], [365, "12 months"]];
  window.KW_TIMELINE_RESET = () => { K.tl = {}; }; // a boost saved or deleted in Backlinks: the charts ask again
  /* Links are dashed lines in ink, never a series colour: blue, orange, teal and magenta belong to the pages' lines. */
  const TL_KINDS = { link: ["Bought link", "var(--text-2)"], found: ["Backlink found", "var(--c-grey)"], edit: ["Page edit", "var(--series-3)"], task: ["Task done", "var(--good)"], boost: ["Boost URL", "var(--warn)"], google: ["Google update", "var(--crit)"] };
  const isoDay = (d) => d.toISOString().slice(0, 10);
  /* One line per page that ranked (Track C): four at most, in this order (blue, orange, teal, magenta passed the
     colour-blindness check in both modes, dataviz validator 2026-11-20; violet is left out: it means a competitor), each
     with its own dash too, so the legend never rests on colour alone. */
  const PAGE_LINES = [["var(--ch-1)", ""], ["var(--ch-5)", "7 4"], ["var(--ch-3)", "2 3"], ["var(--ch-4)", "9 3 2 3"]];
  const LINK_KINDS = new Set(["link", "found"]);
  function timelineFor(info, row, view) {
    const span = K.tlSpan || 90;
    const to = isoDay(new Date()), fromD = new Date(); fromD.setUTCDate(fromD.getUTCDate() - span);
    const key = `${info.siteId}|${info.keywordId}|${span}`;
    if (!K.tl) K.tl = {};
    if (!K.tl[key]) {
      K.tl[key] = "loading";
      const pages = [row.page, view?.main?.url].filter(Boolean).map((p) => `&page=${encodeURIComponent(p)}`).join("");
      api("GET", `rankings/${info.keywordId}/timeline?site_id=${info.siteId}&from=${isoDay(fromD)}&to=${to}${pages}`)
        .then((answer) => { K.tl[key] = answer; if (K.panel === info && $("#panel")) paintPanel(info); })
        .catch((err) => { K.tl[key] = { error: err.message || "error" }; if (K.panel === info && $("#panel")) paintPanel(info); });
    }
    return K.tl[key];
  }
  function dateChart({ from, to, lines, dots, marks, bands, weekly }) {
    const w = 680, h = 244, left = 30, right = 10, top = 22, bottom = 50; // top: the links' labels; bottom: the markers' strip, then the dates
    const t0 = Date.parse(`${from}T12:00:00Z`), t1 = Date.parse(`${to}T12:00:00Z`);
    const x = (day) => left + ((Date.parse(`${day}T12:00:00Z`) - t0) / Math.max(1, t1 - t0)) * (w - left - right);
    const known = lines.flatMap((line) => line.points.map((p) => p.p)).filter((v) => v !== null && v !== undefined);
    const worst = Math.max(10, ...known);
    const step = [1, 2, 5, 10, 20, 25, 50].find((n) => (worst - 1) / n <= 4) || 50;
    const hi = 1 + step * Math.max(1, Math.ceil((worst - 1) / step));
    const y = (v) => top + ((v - 1) / Math.max(1, hi - 1)) * (h - top - bottom);
    const ticks = Array.from({ length: Math.round((hi - 1) / step) + 1 }, (_, i) => 1 + i * step);
    // A gap where Search Console had no impressions (a missing day, or week): never a line through a made-up number.
    const gapDays = weekly ? 8 : 1.5;
    const pathOf = (points, gap) => {
      let path = "", prev = null;
      points.forEach((p) => {
        if (p.p === null || p.p === undefined) { prev = null; return; }
        const far = prev && (Date.parse(p.day) - Date.parse(prev)) / 86400000 > gap;
        path += `${!prev || far ? "M" : "L"}${x(p.day).toFixed(1)},${y(p.p).toFixed(1)}`;
        prev = p.day;
      });
      return path;
    };
    const fmt = (d) => UI.fmtDay(d, { day: "numeric", month: "short" });
    const mid = isoDay(new Date((t0 + t1) / 2));
    const bandSvg = bands.map((b, i) => { const a = Math.max(left, x(b.day < from ? from : b.day)), z = Math.min(w - right, x(b.end > to ? to : b.end)); return `<rect class="kwt-band kwt-${b.kind}" data-kwt-i="b${i}" x="${a.toFixed(1)}" y="${top}" width="${Math.max(3, z - a).toFixed(1)}" height="${h - top - bottom}" style="fill:${TL_KINDS[b.kind][1]}"><title>${esc(`${t(TL_KINDS[b.kind][0])}: ${b.text} (${fmt(b.day)} – ${b.rolling ? t("still rolling out") : fmt(b.end)})`)}</title></rect>`; }).join("");
    /* Bought links and other backlinks to the ranking page: a labelled vertical line on their day, as Mickaz draws them
       (owner, 2026-11-20). Labels closer than LABEL_GAP px share one label ("site.fr +1"). Edits and tasks stay on the
       strip under the plot, one marker a day, their dashed guide shown when pointed at. */
    const LABEL_GAP = 13, PIN_GAP = 14, stripY = h - bottom + 14;
    const linkMarks = marks.map((m, i) => ({ m, i, at: x(m.day) })).filter((p) => LINK_KINDS.has(p.m.kind)).sort((a, b) => a.at - b.at);
    const labelGroups = [];
    linkMarks.forEach((p) => { const last = labelGroups[labelGroups.length - 1]; if (last && p.at - last.at0 < LABEL_GAP) last.items.push(p); else labelGroups.push({ at0: p.at, items: [p] }); });
    const linkSvg = labelGroups.map((g) => {
      const first = g.items[0].m, count = g.items.reduce((n, p) => n + (p.m.count || 1), 0);
      const words = g.items.map((p) => `${fmt(p.m.day)} · ${t(TL_KINDS[p.m.kind][0])}: ${p.m.text}${p.m.count > 1 ? ` +${p.m.count - 1}` : ""}`).join("\n");
      const label = `${first.text}${count > 1 ? ` +${count - 1}` : ""}`;
      const lx = g.items[0].at;
      return `<g class="kwt-link" data-kwt-ids="${g.items.map((p) => `m${p.i}`).join(" ")}"><title>${esc(words)}</title>
        ${g.items.map((p) => `<line class="kwt-vline kwt-v-${p.m.kind}" x1="${p.at.toFixed(1)}" x2="${p.at.toFixed(1)}" y1="${top}" y2="${h - bottom}" style="stroke:${TL_KINDS[p.m.kind][1]}"/>`).join("")}
        <text class="kwt-vlabel" transform="translate(${(lx + 3.5).toFixed(1)},${top + 2}) rotate(90)">${esc(label.length > 22 ? `${label.slice(0, 21)}…` : label)}</text></g>`;
    }).join("");
    const groups = [];
    marks.map((m, i) => ({ m, i, at: x(m.day) })).filter((p) => !LINK_KINDS.has(p.m.kind)).sort((a, b) => a.at - b.at).forEach((p) => {
      const last = groups[groups.length - 1];
      if (last && p.at - last.at0 < PIN_GAP) last.items.push(p); else groups.push({ at0: p.at, items: [p] });
    });
    const markSvg = `<line x1="${left}" x2="${w - right}" y1="${stripY}" y2="${stripY}" class="kwt-strip"/>` + groups.map((g) => {
      const cx = g.items.reduce((n, p) => n + p.at, 0) / g.items.length, kinds = new Set(g.items.map((p) => p.m.kind));
      const colour = kinds.size === 1 ? TL_KINDS[g.items[0].m.kind][1] : "var(--text-2)";
      const count = g.items.reduce((n, p) => n + (p.m.count || 1), 0);
      const words = g.items.map((p) => `${fmt(p.m.day)} · ${t(TL_KINDS[p.m.kind][0])}${p.m.count > 1 ? ` ×${p.m.count}` : ""}: ${p.m.text}`).join("\n");
      return `<g class="kwt-pin" data-kwt-ids="${g.items.map((p) => `m${p.i}`).join(" ")}"><title>${esc(words)}</title>
        ${g.items.map((p) => `<line class="kwt-guide" x1="${p.at.toFixed(1)}" x2="${p.at.toFixed(1)}" y1="${top}" y2="${stripY - 7}" style="stroke:${TL_KINDS[p.m.kind][1]}"/>`).join("")}
        <circle cx="${cx.toFixed(1)}" cy="${stripY}" r="${count > 1 ? 8 : 5.5}" style="fill:${colour}"/>${count > 1 ? `<text class="kwt-pin-n" x="${cx.toFixed(1)}" y="${stripY + 3.5}" text-anchor="middle">${count > 9 ? "9+" : count}</text>` : ""}</g>`;
    }).join("");
    const SPARSE_POINTS = 45;
    let bridged = false;
    const lineSvg = lines.map((line, n) => {
      const [colour, dash] = line.style || PAGE_LINES[0];
      // Search Console sends nothing for a day with no impressions, so a keyword seen on scattered days was short broken
      // strokes, or nothing at all (owner, 2026-12-24). A lone line then gets a dot on each day it has (every point when
      // they are few, else only those with no neighbour to join) and a faint dotted link across the days with none: the
      // link says "no data here", the solid line and the dots are the only real numbers.
      const gap = line.gap || gapDays, real = line.points.filter((p) => p.p != null);
      const near = (a, b) => a && b && (Date.parse(b.day) - Date.parse(a.day)) / 86400000 <= gap;
      const alone = lines.length === 1 && !dots;
      const dotted = dots ? line.points.filter((p) => p.p) : alone && real.length <= SPARSE_POINTS ? real : real.filter((p, i) => !near(real[i - 1], p) && !near(p, real[i + 1]));
      const bridge = alone ? real.map((p, i) => (i && !near(real[i - 1], p) ? `M${x(real[i - 1].day).toFixed(1)},${y(real[i - 1].p).toFixed(1)}L${x(p.day).toFixed(1)},${y(p.p).toFixed(1)}` : "")).join("") : "";
      if (bridge) bridged = true;
      const dotSvg = dotted.map((p) => `<circle cx="${x(p.day).toFixed(1)}" cy="${y(p.p).toFixed(1)}" r="${dots ? 3.5 : 3}" style="fill:${colour}" stroke="var(--panel-solid)" stroke-width="1.5"><title>${esc(`${fmt(p.day)}: ${p.p}${line.url ? ` · ${shortPath(line.url)}` : ""}`)}</title></circle>`).join("");
      return `${bridge ? `<path class="kwt-bridge" d="${bridge}" style="stroke:${colour}"/>` : ""}<path class="chart-line kwt-pline" data-kwt-line="${n}" d="${pathOf(line.points, dots ? 1e9 : gap)}" style="stroke:${colour}${dash ? `;stroke-dasharray:${dash}` : ""}"/>${dotSvg}`;
    }).join("");
    const first = lines[0]?.points.filter((p) => p.p) || [];
    const words = known.length ? `${t("Position over time")}: ${fmt(first[0]?.day || from)} ${first[0]?.p ?? ""}, ${fmt(first[first.length - 1]?.day || to)} ${first[first.length - 1]?.p ?? ""}${lines.length > 1 ? ` · ${lines.length} ${t("Other pages").toLowerCase()}` : ""}` : t("Position over time");
    return `<svg class="chart kwt-chart" viewBox="0 0 ${w} ${h}" role="img" aria-label="${esc(words)}">
      ${bandSvg}
      ${ticks.map((v) => `<line x1="${left}" x2="${w - right}" y1="${y(v)}" y2="${y(v)}" stroke="var(--line)"/><text x="${left - 6}" y="${y(v) + 4}" text-anchor="end">${v}</text>`).join("")}
      ${[[from, "start"], [mid, "middle"], [to, "end"]].map(([d, a]) => `<text x="${x(d).toFixed(1)}" y="${h - 6}" text-anchor="${a}">${esc(fmt(d))}</text>`).join("")}
      ${linkSvg}${lineSvg}${markSvg}</svg>${bridged ? `<p class="small muted kwt-note">${t("Dotted: days with no Search Console impressions.")}</p>` : ""}`;
  }
  /* The legend under the chart: each page's line sample, its address (a PageLink) and its impressions. */
  function pageLegend(lines, extra) {
    if (lines.length < 2) return "";
    return `<ul class="kwt-legend" aria-label="${esc(t("Position by page"))}">${lines.map((line) => `<li><svg class="kwt-swatch" width="22" height="8" aria-hidden="true"><line x1="1" x2="21" y1="4" y2="4" style="stroke:${line.style[0]}${line.style[1] ? `;stroke-dasharray:${line.style[1]}` : ""}"/></svg>${PageLink.html(line.url, { text: shortPath(line.url), title: "" })}${line.impressions ? ` <span class="small muted">${num(line.impressions)} ${t("impr.")}</span>` : ""}</li>`).join("")}${""}</ul>${extra ? `<p class="small muted kwt-legend-note">${esc(extra)}</p>` : ""}`;
  }
  /* A page line's daily Search Console points as 7-day averages from the period's first day, weighted by impressions. */
  function weeklyPoints(points, from, to) {
    const start = new Date(`${from}T12:00:00Z`).getTime(), buckets = new Map();
    points.filter((p) => p.p).forEach((p) => {
      const k = Math.floor((new Date(`${p.day}T12:00:00Z`).getTime() - start) / (7 * 864e5));
      if (!buckets.has(k)) buckets.set(k, []);
      buckets.get(k).push(p);
    });
    return [...buckets].sort((a, b) => a[0] - b[0]).map(([k, pts]) => {
      const w = pts.reduce((a, p) => a + (p.impressions || 1), 0), end = isoDay(new Date(start + (7 * k + 6) * 864e5));
      return { day: end < pts[pts.length - 1].day ? pts[pts.length - 1].day : end > to ? to : end, p: Math.round((pts.reduce((a, p) => a + p.p * (p.impressions || 1), 0) / w) * 10) / 10 };
    });
  }
  function timelineSection(info, row, view, shownLine) {
    const src = kwbSource(), span = K.tlSpan || 90;
    const tl = timelineFor(info, row, view);
    const switches = `<div class="kwt-bar"><span class="seg" role="group" aria-label="${esc(t("Positions from"))}">${[["gsc", "Search Console"], ["checks", "Our checks"]].map(([id, label]) => `<button type="button" data-kwt-src="${id}" aria-pressed="${src === id}">${t(label)}</button>`).join("")}</span>
      <span class="seg" role="group" aria-label="${esc(t("Period"))}">${TL_SPANS.map(([d, label]) => `<button type="button" data-kwt-span="${d}" aria-pressed="${span === d}">${t(label)}</button>`).join("")}</span></div>`;
    if (tl === "loading") return `<h3>${t("Position over time")}</h3>${switches}<p class="small muted" role="status">${t("Loading…")}</p>`;
    if (tl.error) return `<h3>${t("Position over time")}</h3>${switches}<p class="error small">${icon("octagon-alert")}<span>${esc(t(tl.error))}</span></p>`;
    let series, dots = false, lines, more = 0, smoothed = false;
    if (src === "gsc") {
      series = tl.series;
      // Two pages or more: one line each, from Search Console's page report (every country), so Google switching pages shows.
      const pages = (tl.url_lines || []).filter((line) => line.points.length && !/\?/.test(line.url || ""));
      // Several daily lines jumping between 1 and 100 tangle (real data, 2026-11-20): with two pages or more each line is its
      // 7-day averages (impression-weighted, like the lead), one point at the end of each week.
      lines = pages.length >= 2 ? pages.slice(0, PAGE_LINES.length).map((line, n) => ({ ...line, points: tl.weekly ? line.points : weeklyPoints(line.points, tl.from, tl.to), gap: tl.weekly ? undefined : 8, style: PAGE_LINES[n] })) : [{ points: series, style: PAGE_LINES[0] }];
      smoothed = pages.length >= 2 && !tl.weekly;
      more = pages.length >= 2 ? Math.max(0, pages.length - PAGE_LINES.length) : 0;
    } else {
      const pts = (shownLine?.points || []).filter((p) => !p.suspect && p.at.slice(0, 10) >= tl.from);
      series = pts.map((p) => ({ day: p.at.slice(0, 10), p: p.p || null }));
      dots = true;
      // Our checks: a line per page each check found, the most found first.
      const byUrl = new Map();
      pts.filter((p) => p.p && p.url).forEach((p) => { if (!byUrl.has(p.url)) byUrl.set(p.url, []); byUrl.get(p.url).push({ day: p.at.slice(0, 10), p: p.p }); });
      const urls = [...byUrl].sort((a, b) => b[1].length - a[1].length);
      lines = urls.length >= 2 ? urls.slice(0, PAGE_LINES.length).map(([url, points], n) => ({ url, points, style: PAGE_LINES[n] })) : [{ points: series, style: PAGE_LINES[0] }];
      more = urls.length >= 2 ? Math.max(0, urls.length - PAGE_LINES.length) : 0;
    }
    const hidden = K.tlHidden || (K.tlHidden = new Set());
    const marks = tl.markers.filter((m) => !hidden.has(m.kind)), bands = tl.bands.filter((b) => !hidden.has(b.kind));
    const kinds = Object.keys(TL_KINDS).filter((k) => tl.markers.some((m) => m.kind === k) || tl.bands.some((b) => b.kind === k) || (k === "link" && tl.undated.length));
    const known = series.filter((p) => p.p);
    const fmt = (d) => UI.fmtDay(d, { day: "numeric", month: "short" });
    // The lead compares the first and the last 7 days (impression-weighted, as By bucket does): one day of Search Console jumps.
    const week = (pts) => { const n = pts.reduce((a, p) => a + (p.impressions || 1), 0); return n ? { p: Math.round((pts.reduce((a, p) => a + p.p * (p.impressions || 1), 0) / n) * 10) / 10, day: pts[pts.length - 1].day, from: pts[0].day } : null; };
    const firstDay = known[0]?.day, lastDay = known[known.length - 1]?.day;
    const within = (a, b) => known.filter((p) => p.day >= a && p.day <= b);
    const plus = (d, n) => { const x = new Date(`${d}T12:00:00Z`); x.setUTCDate(x.getUTCDate() + n); return isoDay(x); };
    const first = src === "gsc" && !tl.weekly && firstDay ? week(within(firstDay, plus(firstDay, 6))) : known[0] ? { ...known[0], from: known[0].day } : null;
    const last = src === "gsc" && !tl.weekly && lastDay ? week(within(plus(lastDay, -6), lastDay)) : known[known.length - 1] ? { ...known[known.length - 1], from: known[known.length - 1].day } : null;
    const moved = first && last && known.length > 1 ? Math.round(first.p) - Math.round(last.p) : null;
    const when = (x) => (x.from === x.day ? fmt(x.day) : `${fmt(x.from)} – ${fmt(x.day)}`);
    const lead = last ? `<p class="kwt-lead"><span class="kwb-pos kwt-now">${Math.max(1, Math.round(last.p))}</span> ${moved ? `<span class="kwb-mv ${moved > 0 ? "up" : "down"}">${moved > 0 ? "+" : "−"}${Math.abs(moved)}</span>` : ""} <span class="small muted">${esc(t("{a} ({d1}) → {b} ({d2})").replace("{a}", dec(first.p)).replace("{d1}", when(first)).replace("{b}", dec(last.p)).replace("{d2}", when(last)))}${src === "gsc" ? ` · ${esc(tl.scope === "all" ? t("all countries") : UI.countryName(row.country) || row.country || tl.scope)}${tl.weekly ? ` · ${t("weekly averages")}` : ""}` : ""}</span></p>` : "";
    const hasLinks = marks.some((m) => LINK_KINDS.has(m.kind));
    const chartHtml = known.length >= 2 ? dateChart({ from: tl.from, to: tl.to, lines, dots, marks, bands, weekly: tl.weekly }) + pageLegend(lines, [more ? t("{n} more pages in this period").replace("{n}", num(more)) : "", smoothed ? t("weekly averages") : ""].filter(Boolean).join(" · ")) + (hasLinks ? `<p class="small muted kwt-note">${t("Bought links and other backlinks to this page are the dashed lines.")}</p>` : "")
      : `<p class="note">${icon("info")}<span>${t(src === "gsc" ? "No Search Console impressions for this keyword in this period." : "Our checks started on 11 Nov 2026: too few to draw yet.")}</span></p>`;
    const chips = kinds.length ? `<div class="chips kwt-kinds" role="group" aria-label="${esc(t("What we did"))}">${kinds.map((k) => `<button type="button" class="chip brand-mention" data-kwt-kind="${k}" aria-pressed="${!hidden.has(k)}"><i class="kwt-key" style="background:${TL_KINDS[k][1]}" aria-hidden="true"></i>${t(TL_KINDS[k][0])}</button>`).join("")}</div>` : "";
    const rowOf = (m, i, kind) => {
      const what = m.kind === "link" || m.kind === "found" ? `${m.url ? `<a href="${esc(m.url)}" target="_blank" rel="noopener">${esc(m.text)}</a>` : esc(m.text)}${m.count > 1 ? ` <span class="muted">+${m.count - 1}</span>` : ""}${m.detail ? ` <span class="muted">· ${esc(m.detail)}</span>` : ""}`
        : m.kind === "edit" ? `${esc(t("Changed"))}: ${esc(m.text)}`
          : m.kind === "google" || m.kind === "boost" ? `${m.url && m.kind === "google" ? `<a href="${esc(m.url)}" target="_blank" rel="noopener">${esc(m.text)}</a>` : esc(m.text || m.url || "")}${m.rolling ? ` <span class="muted">· ${t("still rolling out")}</span>` : ` <span class="muted">· ${t("until")} ${esc(fmt(m.end))}</span>`}`
            : esc(m.text);
      return `<li tabindex="0" data-kwt-row="${kind}${i}"><span class="kwt-day">${esc(fmt(m.day))}</span><span class="kwt-kind brand-mention"><i class="kwt-key" style="background:${TL_KINDS[m.kind][1]}" aria-hidden="true"></i>${t(TL_KINDS[m.kind][0])}</span><span class="kwt-what" dir="auto">${what}</span></li>`;
    };
    const all = [...marks.map((m, i) => [m, i, "m"]), ...bands.map((b, i) => [b, i, "b"])].sort((a, b) => (a[0].day < b[0].day ? 1 : -1));
    const undated = hidden.has("link") ? [] : tl.undated;
    const list = all.length || undated.length ? `<ul class="kwt-list">${all.map(([m, i, k]) => rowOf(m, i, k)).join("")}${undated.map((u) => `<li><span class="kwt-day muted">${t("No date")}</span><span class="kwt-kind brand-mention"><i class="kwt-key" style="background:${TL_KINDS.link[1]}" aria-hidden="true"></i>${t("Bought link")}</span><span class="kwt-what" dir="auto">${esc(u.text)}${u.placed ? ` <span class="muted">· ${esc(u.placed)}</span>` : ""}</span></li>`).join("")}</ul>`
      : `<p class="small muted">${t("Nothing logged for this keyword in this period: bought links, page edits, finished tasks, boosts.")}</p>`;
    return `<h3>${t("Position over time")}</h3>${switches}${lead}${chartHtml}<h4 class="kwt-h">${t("What we did")}</h4>${chips}${list}`;
  }

  function paintPanel(info) {
    const { detail } = info, row = detail.row, e = detail.engine, view = row.engines[e];
    const lineKey = (x) => `${x.tool}|${x.location}|${x.depth}`;
    const place = row.country ? (UI.countryName(row.country) || row.country) : t("Any country");
    const latest = {};
    if (view.main) latest[view.main.tool] = view.main;
    view.others.forEach((x) => { latest[x.tool] = x; });
    // A tool whose newest checks are all suspect still checked: its row shows the newest of them, greyed, never "never".
    const onlySuspect = new Set();
    view.suspects.forEach((x) => { if (!latest[x.tool] || onlySuspect.has(x.tool)) { latest[x.tool] = x; onlySuspect.add(x.tool); } });
    const listed = (detail.order || []).map((tool) => detail.tools.find((x) => x.name === tool)).filter((tool) => tool && (tool.connected || latest[tool.name]));
    const statusOf = (x) => (x.verdict === "suspect" || x.status === "suspect" ? suspectMark(x) : x.verdict === "unverifiable" ? `<span class="small sec" data-tip="${esc(t("First check with this tool, and nothing to compare it with yet."))}">${t("Not confirmed yet")}<span class="sr">: ${esc(t("First check with this tool, and nothing to compare it with yet."))}</span></span>` : okMark());
    const toolRows = listed.map((tool) => {
      const x = latest[tool.name];
      const low = tool.left !== null && tool.left < 10;
      const canRun = tool.connected && tool.engines.includes(e);
      const empty = tool.left !== null && tool.left < Math.max(1, tool.credits_per_search) && !tool.paid_on;
      const elsewhere = !x && view.away.find((a) => a.tool === tool.name);
      const button = !canRun ? `<span class="small muted">${t("Not connected")}</span>` : `<button class="btn btn-small" data-kwr-check="${esc(tool.name)}" data-low="${low ? tool.left : ""}" ${empty ? "disabled" : ""} ${empty ? `data-tip="${esc(t("No free checks left."))}"` : ""}>${t("Refresh")}</button>${tool.left === null ? "" : `<span class="second">${num(tool.left)} ${t("left")}</span>`}`;
      return `<tr${onlySuspect.has(tool.name) ? ' class="kw-row-suspect"' : ""}><td class="nowrap">${logo(tool.name, 16)} ${esc(t(tool.name))}</td><td>${x ? posBadge(x) : '<span class="muted">—</span>'}</td><td class="sec small nowrap">${x ? age(x.age_days) : elsewhere ? age(elsewhere.age_days) : t("never")}</td><td>${x ? statusOf(x) : elsewhere ? `<span class="small sec">${t("Another location")}</span>` : ""}</td><td class="r">${button}</td></tr>`;
    }).join("");
    const suspects = view.suspects.filter((x) => latest[x.tool] !== x).map((x) => `<tr class="kw-row-suspect"><td class="nowrap">${logo(x.tool, 16)} ${esc(t(x.tool))}</td><td>${posBadge(x)}</td><td class="sec small nowrap">${age(x.age_days)}</td><td>${suspectMark(x)}</td><td></td></tr>`).join("");
    const away = view.away.length
      ? `<table class="mini"><tbody>${view.away.map((x) => `<tr><td>${logoMark(x.tool, t(x.tool))} ${esc(UI.countryName(x.location) || x.location || "?")}</td><td>${posBadge(x)}</td><td class="sec small nowrap">${age(x.age_days)}</td></tr>`).join("")}</tbody></table>`
      : `<p class="small muted">${t("None yet")}</p>`;
    const lines = detail.lines;
    const wanted = info.line || (view.main ? lineKey(view.main) : lines[0] ? lineKey(lines[0]) : null);
    const shownLine = lines.find((x) => lineKey(x) === wanted) || lines[0];
    const picker = lines.length > 1 ? `<select class="select" id="kwr-line" aria-label="${t("Tool")}" style="margin-bottom:6px;width:100%">${lines.map((x) => `<option value="${esc(lineKey(x))}" ${x === shownLine ? "selected" : ""}>${esc(t(x.tool))} · ${esc(UI.countryName(x.location) || x.location || "?")} · ${t("Top")} ${x.depth}</option>`).join("")}</select>` : "";
    const checkRow = (p) => `<tr><td>${esc(UI.fmtDateOnly(p.at.slice(0, 10)))}</td><td>${p.p ? `#${p.p}` : p.suspect ? `<span data-tip="${esc(t(UNSURE))}" role="img" aria-label="${esc(t(UNSURE))}">?</span>` : `&gt;${shownLine.depth}`}</td><td>${p.suspect ? status("warn", t("Suspect result")) : okMark()}</td></tr>`;
    const history = !shownLine ? `<p class="small muted">${t("None yet")}</p>` : info.table
      ? `<table class="mini"><thead><tr><th>${t("Date")}</th><th>${t("Position")}</th><th>${t("Status")}</th></tr></thead><tbody>${shownLine.points.map(checkRow).join("")}</tbody></table>`
      : chart(shownLine);
    const hasSuspect = shownLine?.points.some((p) => p.suspect);
    const competitors = detail.competitors.length
      ? `<table class="mini"><thead><tr><th scope="col">${t("Position")}</th><th scope="col">${t("Site")}</th><th scope="col" class="r">${t("Change")}</th></tr></thead><tbody>${detail.competitors.slice(0, 20).map((c) => `<tr><td class="pos" style="width:40px">#${c.position}</td><td class="mono small" dir="auto">${c.hidden ? `<span class="muted">${t("Hidden by Google")}</span>` : c.mine ? `<b>${esc(c.host)}</b> <span class="who who-you"><i class="pt-key pt-key-you" aria-hidden="true"></i><span>${t("You")}</span></span>` : esc(c.host)}${c.rival ? ` <span class="who who-them"><i class="pt-key pt-key-them" aria-hidden="true"></i><span>${t("Competitor")}</span></span>` : ""}</td><td class="r">${c.change ? `<span class="chg ${c.change > 0 ? "good" : "crit"}">${icon(c.change > 0 ? "arrow-up" : "arrow-down")}${Math.abs(c.change)}</span>` : '<span class="muted">—</span>'}</td></tr>`).join("")}</tbody></table>`
      : `<p class="small muted">${t("None yet")}</p>`;
    const checks = detail.checks.length
      ? `<table class="mini"><thead><tr><th>${t("Date")}</th><th>${t("Tool")}</th><th>${t("Position")}</th><th>${t("URL")}</th><th>${t("Status")}</th></tr></thead><tbody>${detail.checks.slice(0, 30).map((c) => `<tr${c.status === "suspect" ? ' class="kw-row-suspect"' : ""}><td class="nowrap small">${esc(UI.fmtDateOnly(c.checked_at.slice(0, 10)))}</td><td class="small">${brandLabel(c.tool)}<span class="second">${esc(c.location || "—")} · ${t("Top")} ${c.depth}</span></td><td>${c.status === "failed" ? "—" : c.p ? `#${c.p}` : c.status === "suspect" ? `<span data-tip="${esc(t(UNSURE))}" role="img" aria-label="${esc(t(UNSURE))}">?</span>` : `&gt;${c.depth}`}</td><td class="mono small kw-page-url" dir="auto">${c.url ? PageLink.html(c.url, { text: shortPath(c.url), title: "" }) : '<span class="muted">—</span>'}</td><td>${c.status === "failed" ? `<span class="crit small" data-tip="${esc(c.error || "")}">${icon("octagon-alert")}${t("Failed")}${c.error ? `<span class="sr">: ${esc(c.error)}</span>` : ""}</span>` : c.status === "suspect" ? suspectMark(c) : c.differs ? `${okMark()}<span class="second kw-why">${esc(whyText(c.differs))}</span>` : okMark()}</td></tr>`).join("")}</tbody></table>`
      : `<p class="small muted">${t("Not checked")}</p>`;
    const own = OWN_TOOL[e];
    // Tools disagree with nothing to settle it: both numbers, said once at the top (the row's cell says "Tools disagree").
    const placeOf = (x) => (x.p ? `#${x.p}` : `>${x.depth}`);
    const split = view.main && view.disagree?.also ? `<p class="note warn kw-disagree-note">${icon("triangle-alert")}<span>${esc(t("Tools disagree: {a} · {b}. Nothing settles it yet, so it isn't counted in Top 3 or Top 10.").replace("{a}", `${t(view.main.tool)} ${placeOf(view.main)}`).replace("{b}", `${t(view.disagree.also.tool)} ${placeOf(view.disagree.also)}`))}</span></p>` : "";
    // The same search spelt with other accents (rankings.same_search): one search to Google, so the numbers should match.
    const twins = (detail.same_search || []).length ? `<p class="note kw-same-search">${icon("info")}<span>${esc(t("Same search as {list}: only accents or capitals differ."))
      .replace("{list}", detail.same_search.map((x) => `<button type="button" class="link-btn" data-kwr-open="${esc(x.id)}" dir="auto">“${esc(x.keyword)}”</button> ${x.p ? `#${x.p}` : x.depth ? `&gt;${x.depth}` : `<span class="muted">${t("Not checked")}</span>`}`).join(", "))}</span></p>` : "";
    const task = UI.taskButton ? UI.taskButton(findOf(row, e, view), { cls: "btn" }) : "";
    const scroll = $(".panel-body", $("#panel"))?.scrollTop || 0;
    UI.setHTML($("#panel"), `${UI.panelHead(row.keyword, `${esc(name(e))} · ${esc(place)} · Desktop`)}
      <div class="panel-body">
        <div class="kv">
          ${own ? `<div><div class="k">${brandLabel(own)}</div><div class="v">${view.own === null || view.own === undefined ? '<span class="muted">—</span>' : `${dec(Math.round(view.own * 10) / 10)} <span class="small muted" style="font-weight:400">${t("average")}</span>${UI.tip(TWO_SOURCES)}`}</div></div>` : ""}
          <div><div class="k">${t("Ranking now")}</div><div class="mono small kw-page-url" style="margin-top:6px" dir="auto">${view.main?.url ? pageAddress(view.main.url) : "—"}</div></div>
          ${e === "google" && row.gsc_page ? `<div><div class="k">${t("Most shown in Search Console")}</div><div class="mono small kw-page-url" style="margin-top:6px" dir="auto">${pageAddress(row.gsc_page)}</div></div>` : ""}
          <div><div class="k">${t("Volume")}</div><div class="v">${volPanel(row)}</div></div>
          ${impressionsOf(row, e) === null || impressionsOf(row, e) === undefined ? "" : `<div><div class="k">${t("Impressions (28 days)")}</div><div class="v">${num(impressionsOf(row, e))}</div></div>`}
        </div>
        ${split}${twins}
        ${timelineSection(info, row, view, shownLine)}
        ${otherPagesSection(row)}
        <h3>${t("Results")} · ${esc(place)}</h3>
        <table class="mini" id="tool-table"><thead><tr><th>${t("Tool")}</th><th>${t("Position")}</th><th>${t("Checked")}</th><th>${t("Status")}</th><th><span class="sr">${t("Action")}</span></th></tr></thead><tbody>${toolRows}${suspects}</tbody></table>
        ${notRanked(view) ? `<p style="margin-top:8px"><button class="link-btn" data-kwr-deeper="${esc(row.id)}" data-engine-id="${e}">${t("Check deeper")}</button></p>` : ""}
        <h3>${t("Other locations")}${view.away.length ? ` · ${t("not compared with")} ${esc(place)}` : ""}</h3>
        ${away}
        <h3>${t("Position history")} ${shownLine ? `<button class="link-btn end" id="kwr-chart-toggle">${t(info.table ? "Chart" : "Table")}</button>` : ""}</h3>
        <p class="small muted" style="margin-bottom:6px">${t("1 = top. One dot per check.")}${hasSuspect ? ` ${t("Hollow dots: suspect, left out of Change.")}` : ""}</p>
        ${picker}${history}
        <h3>${t("Competitors on this page")}</h3>
        ${competitors}
        ${e === "google" ? `<h3>${t("AI Overview")}</h3>${aiCell(row)}` : ""}
        <h3>${t("All results")}</h3>
        ${checks}
        ${UI.relatedTasks ? UI.relatedTasks({ host: row.site || "", keyword: row.keyword, page: row.page || "" }) : ""}
      </div>
      <div class="panel-foot">${task}<button class="btn btn-ghost danger" id="kwr-forget">${t("Stop tracking")}</button></div>`);
    const body = $(".panel-body", $("#panel"));
    if (body) body.scrollTop = scroll;
  }

  /* Volume in the panel: the number, its source in full, and the months the source has (Track C). */
  function volPanel(row) {
    const v = row.search_volume;
    if (!v) return `<span class="small muted">${t("No search volume yet. Add a file or get Bing's in Volumes.")}</span>`;
    const months = (v.months || []).length > 1 ? `<span class="kw-vol-months small muted">${v.months.map((m) => `${esc(monthName(m.month))} ${num(m.searches)}`).join(" · ")}</span>` : "";
    return `${num(v.searches)} <span class="small muted" style="font-weight:400">${esc(volSource(v))}</span>${months}`;
  }
  /* Every other page of mine that shows for the keyword, each a link with its impressions and our last check's position:
     the rows keep only a "+1" mark, and the Two pages chip finds these keywords (Track C). */
  function otherPagesSection(row) {
    const others = otherPages(row);
    if (!row.two_pages || !others.length) return "";
    const list = (pages) => `<ul class="kw-other-pages">${pages.map((p) => `<li><span class="mono small" dir="auto">${PageLink.html(p.url, { text: shortPath(p.url), title: p.url })}</span>${fact(p) ? `<span class="small muted">${esc(fact(p))}</span>` : ""}</li>`).join("")}</ul>`;
    const fact = (p) => [p.position ? `#${p.position}` : "", p.impressions !== null && p.impressions !== undefined ? `${num(p.impressions)} ${t("impr.")}` : ""].filter(Boolean).join(" · ");
    return `<h3>${t("Other pages ranking")} <span class="kw-count">${num(others.length)}</span></h3>
      ${list(others.slice(0, 3))}${others.length > 3 ? `<details class="kw-other-more"><summary class="link-btn">${t("Show all {n}").replace("{n}", num(others.length))}</summary>${list(others.slice(3))}</details>` : ""}`;
  }

  function findOf(row, e, view) {
    const p = view.main?.p, c = view.change, engine = name(e);
    const title = c && p ? `${row.keyword} ${t(c < 0 ? "fell" : "rose")} #${p + c} → #${p} ${t("on")} ${engine}` : p ? `${row.keyword} ${t("is at")} #${p} ${t("on")} ${engine}` : `${row.keyword}: ${t("not found on")} ${engine}`;
    const facts = [p ? `#${p} · ${view.main.tool} · ${age(view.main.age_days)}` : "", row.page || ""].filter(Boolean);
    // The task starts linked to this keyword and its page, and its link opens this keyword again (the address keeps it).
    return { title, host: row.site, keywords: [row.keyword], pages: row.page ? [row.page] : [], source: { type: "keyword", label: `${row.keyword} · ${engine}`, host: row.site, facts, link: `#keywords?site=${encodeURIComponent(row.site)}&kw=${encodeURIComponent(row.id)}`, key: `keyword|${row.site_id}|${row.keyword_id}|${e}` } };
  }

  async function recheck(button) {
    const info = K.panel, toolName = button.dataset.kwrCheck;
    if (button.dataset.low && !button.dataset.sure) { // a check costs a credit, and with few left the first click asks
      button.dataset.sure = "1";
      button.textContent = `${t("Use")} 1 ${t("of")} ${num(Number(button.dataset.low))}?`;
      return;
    }
    button.disabled = true;
    UI.setHTML(button, icon("refresh-cw", "spin"));
    const depth = info.detail.row.engines[info.engine].main?.depth || 10;
    const tool = (K.tools || []).find((x) => x.name === toolName);
    if (tool?.always_paid && !tool.paid_on) { UI.toast(t("{tool} costs money on every search: switch on its paid use in Settings, then allow paid use for this Refresh.").replace("{tool}", toolName), { kind: "info" }); button.disabled = false; button.textContent = t("Refresh"); return; }
    const paid = tool?.always_paid ? { allow_paid: true, paid_cap: 1 } : {}; // one search, a fraction of a cent
    // The first press respects the 12-hour guard; the server says when it was checked recently, and a second press spends anyway.
    const again = button.dataset.recent === "1";
    try {
      const run = await api("POST", "refresh/runs", { keyword_ids: [info.keywordId], engines: [info.engine], depth, mode: "pick", picked: [toolName], include_recent: again, token: token(), ...paid });
      delete button.dataset.recent;
      remember(run, [info.keywordId], [info.engine]);
      follow(run);
    } catch (err) {
      button.disabled = false;
      if (!again && /Checked recently/.test(err.message || "")) {
        button.dataset.recent = "1";
        button.textContent = t("Refresh anyway? 1 credit");
        UI.toast(t(err.message), { kind: "info" });
        return;
      }
      UI.toast(t(err.message), { kind: "crit" });
      button.textContent = t("Refresh");
    }
  }

  async function forget() {
    const info = K.panel, row = rowById(info.id);
    if (!window.confirm(t("Stop tracking this keyword here? Past checks stay."))) return;
    try {
      await api("DELETE", `rankings/${info.keywordId}?site_id=${info.siteId}`);
    } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return; }
    UI.closePanel();
    K.panel = null;
    K.stale = true; load();
    UI.toast(`${t("Stopped tracking")}: ${row?.keyword || ""}`, { undo: async () => { await api("POST", `rankings/${info.keywordId}/restore?site_id=${info.siteId}`); K.stale = true; load(); } });
  }

  // ---- Settings: the search tools -------------------------------------------------------------
  const toolOf = (c) => K.tools?.find((x) => x.name === c.tool);
  window.KW_REAL = {
    /* One line in Settings' panel: paid use for this tool. */
    connExtras(c) {
      // Semscraper's key panel (Extras) carries the same switch: one key, one switch, for rankings and AI Overviews.
      const tool = c.group === "serp" ? toolOf(c) : c.id === "semscraper" ? K.tools?.find((x) => x.name === "Semscraper") : null;
      if (!tool) return "";
      const error = tool.last_error && !window.FIX && c.group === "serp" ? `<p class="note warn" style="margin:0 0 12px">${icon("triangle-alert")}<span dir="auto">${esc(translateSentences(tool.last_error))}</span></p>` : "";
      if (tool.always_paid) {
        const free = tool.free_serps_left !== null && tool.free_serps_left !== undefined ? `<p class="help" style="margin:0 0 12px">${esc(t("About {n} of the first {of} free Semscraper searches left, by the app's count. Free ones cost nothing.").replace("{n}", num(tool.free_serps_left)).replace("{of}", num(tool.free_serps_of || 1000)))}</p>` : "";
        return `${error}<label class="opt" style="margin:0 0 4px"><input type="checkbox" class="chk" style="margin:0" id="kwr-paid-on" data-tool="${esc(tool.name)}" ${tool.paid_on ? "checked" : ""} ${tool.connected ? "" : "disabled"}>${t(c.group === "serp" ? "Allow paid use" : "Also check rankings and AI Overviews with it")}</label><p class="help" style="margin:0 0 12px">${t("Paid on every search: €0.30 per 1,000. Used only while this is on, and each Refresh shows its price in euros first.")}</p>${free}`;
      }
      if (!tool.paid_per) return error + (tool.auth === "key" || tool.auth === "key+zone" ? `<p class="help" style="margin:0 0 12px">${t("No pay-as-you-go price: paid use unavailable.")}</p>` : "");
      return `${error}<label class="opt" style="margin:0 0 4px"><input type="checkbox" class="chk" style="margin:0" id="kwr-paid-on" data-tool="${esc(tool.name)}" ${tool.paid_on ? "checked" : ""}>${t("Allow paid use")}</label><p class="help" style="margin:0 0 12px">${t("Refresh still uses free credits first; each run asks its own limit.")}</p>`;
    },
    /* The order is per engine, so the list says which engine it's showing. */
    orderPicker: () => mainToolPicker() + `<span class="seg" role="group" aria-label="${t("Order for")}" style="margin-left:auto">${ENGINES.map(([id, label]) => `<button type="button" data-kwr-order="${id}" aria-pressed="${K.orderEngine === id}">${label}</button>`).join("")}</span>${K.aiFirst?.[K.orderEngine]?.length && K.aiFirstWhy ? `<p class="small sec kwr-ai-first" style="flex-basis:100%;margin:6px 0 0">${icon("sparkles")} ${esc(t(K.aiFirstWhy))}${UI.tip("Semscraper and SerpApi read AI Overviews, so they go first for Google: Semscraper when its paid use is on, SerpApi while it has free searches.")}</p>` : ""}`,
    openRefresh,
    /* Insights' "Check for an AI Overview" (one finding's search): the usual dialog in mode "ai", the cost shown first. */
    async checkAio(ids) {
      if (!K.tools) { try { await loadTools(); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return; } }
      openRefresh(ids, ["google"], 10, "ai", [], null, { count: ids.length });
    },
    /* The usual Refresh dialog from another screen (the AI Overview watch's Check them): its tools are read first when the
       Keywords screen hasn't been opened yet, so the dialog lists them with their credits. */
    async checkWith(ids, engines, picked = []) {
      if (!K.tools) { try { await loadTools(); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return; } }
      openRefresh(ids, engines, 10, picked.length ? "pick" : "auto", picked);
    },
    wanted: () => { if (K.stale && !K.loading) load(); },
    commands: () => { if (!K.data && !K.loading) load(); return commandRows(); },
  };
  const commandRows = () => (K.data?.rows || []).map((row) => ({ label: row.keyword, kind: t("Keyword"), icon: "key-round", run: () => { const open = () => openKeyword(row.id); if (state.route === "keywords") open(); else { UI.go("keywords"); setTimeout(open, 300); } } }));
  Object.assign(window.KW_REAL, {
    filteredIds: () => filtered().map((row) => row.keyword_id),
  });

  async function saveTool(c, button) {
    const box = $("#conn-test-result");
    const fail = (message) => { if (box) UI.setHTML(box, `<span class="error" style="margin:0" role="alert">${icon("octagon-alert")}${esc(t(message))}</span>`); box?.scrollIntoView({ block: "nearest" }); };
    button.disabled = true;
    let changed = false;
    try {
      if (c.auth === "browser") {
        const country = $("#conn-country").value;
        changed = country !== (K.settings.mac_country || "");
        if (changed) await api("PATCH", "tools/settings", { mac_country: country });
      } else if (c.auth === "app") { // Semscraper: the app's one key, the same one Extras → Semscraper shows
        const key = ($("#conn-key")?.value || "").trim();
        changed = Boolean(key);
        if (changed) { await api("PUT", "app-keys/semscraper", { key }); window.LIVE?.reloadSources?.(); }
        else if (c.status === "off") { fail("Paste the key first."); button.disabled = false; $("#conn-key")?.focus(); return; }
      } else if (c.auth !== "none") {
        const key = ($("#conn-key")?.value || $("#conn-url")?.value || "").trim(), zone = $("#conn-zone")?.value.trim();
        changed = Boolean(key) || (c.auth === "key+zone" && c.status !== "off" && zone !== (c.zone || ""));
        if (changed) await api("PUT", `connections/${encodeURIComponent(c.tool)}`, { key, ...(c.auth === "key+zone" ? { zone } : {}) });
        else if (c.status === "off") { fail(c.auth === "url" ? "Paste the address first." : "Paste the key first."); button.disabled = false; $("[data-key-input]")?.focus(); return; }
      }
    } catch (err) { fail(err.message); button.disabled = false; return; }
    await loadTools();
    UI.forgetPanelForm(); UI.closePanel(); UI.render();
    if (!changed) { UI.toast(t("Nothing changed"), { kind: "info" }); return; }
    UI.toast(t("Connection saved"));
    $(`#conn-${c.id}`)?.classList.add("saved");
  }

  async function testTool(c, button) {
    const box = $("#conn-test-result");
    const typed = $$("[data-key-input]").some((input) => input.value.trim());
    if (typed) { UI.setHTML(box, `<span class="note inline-note">${icon("info")}<span>${t("Save the key first.")}</span></span>`); return; }
    button.disabled = true;
    try {
      const answer = await api("POST", `tools/${encodeURIComponent(c.tool)}/test`);
      if (answer.ok === true) $("#conn-fix")?.remove();
      UI.setHTML(box, answer.ok === true ? status("good", `${t(answer.message)}${answer.searches_left === null || answer.searches_left === undefined ? "" : ` ${num(answer.searches_left)} ${t("left")}`}${answer.balance !== undefined && answer.balance !== null ? ` ${t("Balance")}: ${new Intl.NumberFormat(UI.locale(), { style: "currency", currency: answer.currency || "EUR" }).format(answer.balance)}` : ""}`) : answer.ok === false ? `<span class="error" style="margin:0">${icon("octagon-alert")}${UI.errorHtml ? UI.errorHtml(answer.message) : esc(t(answer.message))}</span>${fixFor(c, answer.message)}` : `<span class="note inline-note">${icon("info")}<span>${esc(t(answer.message))}</span></span>`);
    } catch (err) { UI.setHTML(box, `<span class="error" style="margin:0">${icon("octagon-alert")}${UI.errorHtml ? UI.errorHtml(err) : esc(t(err.message))}</span>${fixFor(c, err.message)}`); }
    button.disabled = false;
  }
  // Under a failed Test, what to do about it. It takes the place of the advice at the top of the panel.
  function fixFor(c, message) {
    if (!window.FIX || !message) return "";
    $("#conn-fix")?.remove();
    return window.FIX.html(message, { tool: c.name, id: c.id, keyUrl: window.FIX.keyUrl(c), refills: c.refills || "", retry: "test" });
  }

  async function moveTool(button) {
    const toolName = button.dataset.tool, by = Number(button.dataset.toolMove), order = [...(K.order[K.orderEngine] || [])];
    const from = order.indexOf(toolName);
    if (from < 0) { UI.toast(t("This tool doesn't search this engine."), { kind: "info" }); return; }
    const to = from + by;
    if (to < 0 || to >= order.length) return;
    order.splice(to, 0, order.splice(from, 1)[0]);
    try { await api("PUT", "tools/order", { engine: K.orderEngine, order }); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return; }
    K.order[K.orderEngine] = order;
    syncSettings();
    K.stale = true; // which tool speaks for a row depends on this
    UI.render();
    const again = $$("[data-tool-move]").find((x) => x.dataset.tool === toolName && x.dataset.toolMove === button.dataset.toolMove);
    (again && !again.disabled ? again : $$("[data-tool-move]").find((x) => x.dataset.tool === toolName && !x.disabled))?.focus();
  }

  // ---- events ---------------------------------------------------------------------------------
  function bind() {
    // On the window, first: these replace what the sample screen does with the same Settings buttons.
    window.addEventListener("click", (e) => {
      const hit = (sel) => e.target.closest?.(sel);
      const serpConn = (id) => { const c = sampleConnections.find((x) => x.id === id); return c?.group === "serp" ? c : null; };
      let el, c;
      if ((el = hit("#conn-save")) && (c = serpConn(el.dataset.id))) { e.stopPropagation(); saveTool(c, el); return; }
      if ((el = hit("#conn-test")) && (c = serpConn($("#conn-save")?.dataset.id))) { e.stopPropagation(); testTool(c, el); return; }
      if ((el = hit("#conn-disconnect")) && (c = serpConn(el.dataset.id))) {
        e.stopPropagation();
        api("DELETE", `connections/${encodeURIComponent(c.tool)}`).then(async () => { await loadTools(); UI.forgetPanelForm(); UI.closePanel(); UI.render(); UI.toast(t("Disconnected")); }).catch((err) => UI.toast(t(err.message), { kind: "crit" }));
        return;
      }
      if ((el = hit("[data-tool-move]"))) { e.stopPropagation(); moveTool(el); return; }
      if ((el = hit("[data-kwr-order]"))) { e.stopPropagation(); K.orderEngine = el.dataset.kwrOrder; syncSettings(); UI.render(); $(`[data-kwr-order="${K.orderEngine}"]`)?.focus(); return; }
      if (hit("#tray-cancel")) return;
      // A chip, a heading, an engine or a view changes the list, so its table starts again on page 1 (before it's drawn).
      if (state.route === "keywords" && hit("[data-filter], [data-sort], [data-engine], [data-view]")) { TP.reset(KW_PAGES); if (hit("[data-engine]")) TP.reset(Q_PAGES); }
    }, true);

    // "What we did": pointing at a row (or focusing it) lights its line on the chart.
    // A marker under the chart lights its rows in "What we did", and a row lights its marker.
    const lightRows = (e, on) => { const pin = e.target.closest?.(".kwt-pin, .kwt-link"); if (!pin) return; pin.classList.toggle("on", on); pin.dataset.kwtIds.split(" ").forEach((id) => $(`[data-kwt-row="${id}"]`)?.classList.toggle("on", on)); };
    document.addEventListener("mouseover", (e) => lightRows(e, true)); document.addEventListener("mouseout", (e) => lightRows(e, false));
    const lightMark = (e, on) => { const li = e.target.closest?.("[data-kwt-row]"); if (!li) return; $$(`.kwt-chart [data-kwt-i="${li.dataset.kwtRow}"], .kwt-chart [data-kwt-ids~="${li.dataset.kwtRow}"]`).forEach((n) => n.classList.toggle("on", on)); };
    document.addEventListener("mouseover", (e) => lightMark(e, true)); document.addEventListener("mouseout", (e) => lightMark(e, false));
    document.addEventListener("focusin", (e) => lightMark(e, true)); document.addEventListener("focusout", (e) => lightMark(e, false));
    document.addEventListener("click", (e) => {
      const hit = (sel) => e.target.closest?.(sel);
      let el;
      if (hit("#kwr-retry")) { K.stale = true; K.error = ""; load(); UI.render(); return; }
      // The simpler screens: the whole row opens its panel (not its tick box, page link or a button in it); ⋯ pins its tools.
      if (simple() && (el = hit("#kw-table tbody tr[data-kwr-row]")) && !hit("a, button, input, select, textarea, label, [data-kwr-open], .chk-cell")) { openKeyword(el.dataset.kwrRow, el); return; }
      if ((el = hit("[data-kwt-src]"))) { const to = el.dataset.kwtSrc; window.RankSource?.set(to, "panel"); K.bm = null; if (K.panel) paintPanel(K.panel); $(`[data-kwt-src="${to}"]`)?.focus({ preventScroll: true }); return; }
      if ((el = hit("[data-kwt-span]"))) { K.tlSpan = Number(el.dataset.kwtSpan); if (K.panel) paintPanel(K.panel); $(`[data-kwt-span="${K.tlSpan}"]`)?.focus({ preventScroll: true }); return; }
      if ((el = hit("[data-kwt-kind]"))) { const k = el.dataset.kwtKind; K.tlHidden ||= new Set(); K.tlHidden.has(k) ? K.tlHidden.delete(k) : K.tlHidden.add(k); if (K.panel) paintPanel(K.panel); $(`[data-kwt-kind="${k}"]`)?.focus({ preventScroll: true }); return; }
      if (hit("#kw-aio-all")) { openAioCheck(); return; }
      if ((el = hit("#kw-volumes"))) { openVolumes(el); return; }
      if (hit("#kw-volumes-retry")) { paintVolumes(); return; }
      if ((el = hit("#kw-vol-bing"))) { startBing(el); return; }
      if ((el = hit("[data-kw-vol-remove]"))) { removeVolumeFile(el); return; }
      if (hit("#kw-filter")) { K.filterOpen = !K.filterOpen; UI.render({ keepScroll: true }); $(K.filterOpen ? "#kw-filter-panel button" : "#kw-filter")?.focus({ preventScroll: true }); return; }
      if (hit("#kw-filter-close")) { K.filterOpen = false; UI.render({ keepScroll: true }); $("#kw-filter")?.focus({ preventScroll: true }); return; }
      // Inside Filter, a chip or a view redraws the screen: the keyboard stays on what was pressed.
      if ((el = hit("#kw-filter-panel [data-filter], #kw-filter-panel [data-view]"))) { const sel = el.dataset.filter ? `[data-filter="${el.dataset.filter}"]` : `[data-view="${el.dataset.view}"]`; setTimeout(() => $(`#kw-filter-panel ${sel}`)?.focus({ preventScroll: true }), 0); }
      if (hit("[data-kwr-search-clear]")) { kwPages().q = ""; TP.reset(KW_PAGES); UI.render({ keepScroll: true }); $(`[data-tp-search][data-tp-key="${KW_PAGES}"]`)?.focus(); return; }
      if (hit("[data-kwq-search-clear]")) { TP.state(Q_PAGES).q = ""; TP.reset(Q_PAGES); UI.render({ keepScroll: true }); $(`[data-tp-search][data-tp-key="${Q_PAGES}"]`)?.focus(); return; }
      if ((el = hit("[data-kwq-sort]"))) {
        const id = el.dataset.kwqSort, first = Q_SORTS[id].first;
        K.qsort = K.qsort?.id !== id ? { id, dir: first } : K.qsort.dir === first ? { id, dir: first === "asc" ? "desc" : "asc" } : null;
        TP.reset(Q_PAGES); UI.render({ keepScroll: true }); $(`[data-kwq-sort="${id}"]`)?.focus({ preventScroll: true });
        return;
      }
      if ((el = hit("[data-kw-auto]"))) {
        const every = el.dataset.kwAuto;
        if (K.auto?.site === every) return;
        setAuto({ every })
          .then(() => { UI.render({ keepScroll: true }); UI.toast(t(every === "off" ? "Automatic check off" : "Automatic check: {every}").replace("{every}", t(AUTO_WORD[every]))); $(`[data-kw-auto="${every}"]`)?.focus({ preventScroll: true }); })
          .catch((err) => UI.toast(t(err.message), { kind: "crit" }));
        return;
      }
      if (hit("#kwr-refresh, #kwr-refresh-phone")) { openRefresh(K.selected.size ? idsOfSelected() : filtered().map((row) => row.keyword_id)); return; }
      if (hit("#kwr-sel-refresh")) { openRefresh(idsOfSelected()); return; }
      if (hit("#kwr-sel-clear")) { K.selected.clear(); K.allPages = false; UI.render({ keepScroll: true }); return; }
      if (hit("#kwr-sel-all")) {
        K.allPages = true;
        TP.view(KW_PAGES, filtered()).list.forEach((row) => K.selected.add(row.id)); // every page of this list, with its column filters
        UI.render({ keepScroll: true });
        $("#kwr-sel-refresh")?.focus({ preventScroll: true });
        return;
      }
      if (hit("#kwr-sel-task")) {
        const picked = [...K.selected].map(rowById).filter(Boolean);
        const hosts = [...new Set(picked.map((r) => r.site))];
        UI.openTask({ title: `${t("Keywords")}: ${picked.slice(0, 3).map((r) => r.keyword).join(", ")}${picked.length > 3 ? ` +${picked.length - 3}` : ""}`, opener: hit("#kwr-sel-task"), keywords: [...new Set(picked.map((r) => r.keyword))].slice(0, 50), ...(hosts.length === 1 ? { host: hosts[0] } : {}), source: { type: "keyword", label: `${num(picked.length)} ${t("keywords")}`, facts: picked.slice(0, 10).map((r) => r.keyword), link: "#keywords" } });
        return;
      }
      if (hit("#kwr-add, #kwr-add-phone")) { addPanel(hit("#kwr-add, #kwr-add-phone")); return; }
      if ((el = hit("#kwr-add-save"))) { saveKeywords(el); return; }
      if ((el = hit("[data-kwr-follow]"))) {
        if (el.dataset.twin && !el.dataset.sure) { // another spelling is tracked: say so first, never block, never duplicate silently
          const cell = el.parentElement;
          UI.setHTML(cell, `<span class="kw-twin small" role="status" dir="auto">${esc(t("You already track “{kw}”.").replace("{kw}", el.dataset.twin))}</span> <button class="btn btn-small" data-kwr-follow="${esc(el.dataset.kwrFollow)}" data-site-host="${esc(el.dataset.siteHost)}" data-twin="${esc(el.dataset.twin)}" data-sure="1">${t("Track this spelling too")}</button>`);
          $("[data-sure]", cell)?.focus();
          return;
        }
        addPanel(el, el.dataset.kwrFollow, el.dataset.siteHost);
        return;
      }
      if ((el = hit("[data-kwb-src]"))) { const to = el.dataset.kwbSrc; window.RankSource?.set(to, "board"); if (to === "gsc" && K.gsc) Object.keys(K.gsc).forEach((k) => { if (K.gsc[k]?.error) delete K.gsc[k]; }); K.bm = null; UI.render({ keepScroll: true }); $(`[data-kwb-src="${to}"]`)?.focus({ preventScroll: true }); return; }
      if ((el = hit("[data-kwb-more]"))) { const id = el.dataset.kwbMore; if (!K.bucketAll) K.bucketAll = new Set(); if (K.bucketAll.has(id)) K.bucketAll.delete(id); else K.bucketAll.add(id); UI.render({ keepScroll: true }); $(`[data-kwb-more="${id}"]`)?.focus({ preventScroll: true }); return; }
      if ((el = hit("[data-kwr-open]"))) { openKeyword(el.dataset.kwrOpen, el); return; }
      if ((el = hit("[data-kwr-deeper]"))) { checkDeeper(rowById(el.dataset.kwrDeeper), el.dataset.engineId); return; }
      if (hit("#kwr-deeper-all") && K.refresh?.deeper) { K.refresh.deeper.all = true; renderRefresh(); ($("#kwr-tool-list .chk:checked") || $("#kwr-tool-list .chk"))?.focus(); return; }
      if ((el = hit("[data-kwr-check]"))) { recheck(el); return; }
      if (hit("#kwr-forget")) { forget(); return; }
      if (hit("#kwr-chart-toggle")) { K.panel.table = !K.panel.table; paintPanel(K.panel); $("#kwr-chart-toggle")?.focus(); return; }
      if ((el = hit(".kwr-stop"))) { el.disabled = true; el.textContent = t("Stopping…"); api("POST", `refresh/runs/${el.dataset.stop}/cancel`).catch(() => {}); return; }
      if ((el = hit(".kwr-tray-close"))) { dropBlock(el.closest(".kwr-run")); return; }
      if ((el = hit(".kwr-tray-moved"))) {
        const engines = el.dataset.engines.split(",").filter(Boolean);
        if (engines.length === 1 && state.engine !== "all") state.engine = engines[0];
        state.filter = "run"; state.view = "positions"; kwPages().q = ""; TP.reset(KW_PAGES);
        if (state.route !== "keywords") UI.go("keywords"); else UI.render({ keepScroll: true });
        return;
      }
      if ((el = hit(".kwr-tray-retry"))) { const ids = el.dataset.ids.split(",").map(Number).filter(Boolean), engines = el.dataset.engines.split(",").filter(Boolean); dropBlock(el.closest(".kwr-run")); openRefresh(ids, engines.length ? engines : undefined); return; }
      if ((el = hit("[data-kwr-mode]"))) {
        const r = K.refresh;
        // Choose tools starts from what Automatic was about to use, ticked, so it never opens on an empty list.
        if (el.dataset.kwrMode === "pick" && r.mode !== "pick" && !r.picked.size && r.preview) r.preview.tools.filter((p) => p.checks).forEach((p) => r.picked.add(p.name));
        r.mode = el.dataset.kwrMode;
        $$("[data-kwr-mode]").forEach((b) => b.setAttribute("aria-pressed", b === el));
        $$("[data-kwr-tool]").forEach((b) => { b.checked = r.picked.has(b.dataset.kwrTool); });
        updatePreview();
        return;
      }
      if ((el = hit("[data-kwr-connect]"))) { const id = CONN_ID[el.dataset.kwrConnect]; $("#dlg").close(); K.refresh = null; UI.openConnection(id); return; }
      if (hit("#kwr-confirm") && !hit("#kwr-confirm").disabled) { confirmRefresh(hit("#kwr-confirm")); return; }
      // One click switches Semscraper's paid use on (owner's switch), from the AI Overviews dialog or under the main tool.
      if ((el = hit("#kwr-aio-paid-on, #kwr-main-paid-on"))) {
        const name = el.dataset.tool || "Semscraper", inDialog = el.id === "kwr-aio-paid-on";
        el.disabled = true;
        api("PUT", `tools/${encodeURIComponent(name)}/paid`, { on: true }).then(async () => {
          await loadTools();
          UI.toast(t("{tool}: paid use on").replace("{tool}", name));
          if (inDialog && K.refresh?.aio) { await updateAioPreview(); $("#kwr-confirm")?.focus(); } else { UI.render(); $("#kwr-main-tool")?.focus({ preventScroll: true }); }
        }).catch((err) => { el.disabled = false; UI.toast(t(err.message), { kind: "crit" }); });
        return;
      }
    });

    document.addEventListener("change", (e) => {
      const el = e.target;
      if (el.id === "kwr-auto-cap") {
        api("PATCH", "tools/settings", { auto_check_limit: el.value || "0" })
          .then(async () => { await loadTools(); loadAuto(); UI.toast(Number(el.value) > 0 ? t("Automatic checks may spend up to ${n} a month").replace("{n}", Number(el.value).toFixed(2)) : t("Automatic checks: free searches only")); })
          .catch((err) => UI.toast(t(err.message), { kind: "crit" }));
        return;
      }
      if (el.id === "kwr-sel-auto" && el.value) {
        const every = el.value, ids = idsOfSelected();
        setAuto({ keyword_ids: ids, every }, "keywords/auto/keywords")
          .then(() => { UI.render({ keepScroll: true }); UI.toast(t(every === "site" ? (ids.length === 1 ? "1 keyword follows the site again" : "{n} keywords follow the site again") : (ids.length === 1 ? "1 keyword: {every}" : "{n} keywords: {every}")).replace("{n}", num(ids.length)).replace("{every}", t(AUTO_WORD[every] || every))); $("#kwr-sel-auto")?.focus({ preventScroll: true }); })
          .catch((err) => { el.value = ""; UI.toast(t(err.message), { kind: "crit" }); });
        return;
      }
      if (el.id === "kwr-main-only") {
        const on = el.checked;
        api("PATCH", "tools/settings", { main_only: on ? "1" : "0" })
          .then(async () => { await loadTools(); UI.render({ keepScroll: true }); UI.toast(on ? t("Only {tool} checks your keywords").replace("{tool}", K.settings.main_tool) : t("Other tools can take over again")); $("#kwr-main-only")?.focus({ preventScroll: true }); })
          .catch((err) => { el.checked = !on; UI.toast(t(err.message), { kind: "crit" }); });
        return;
      }
      if (el.id === "kwr-main-tool") {
        const value = el.value;
        api("PATCH", "tools/settings", { main_tool: value })
          .then(async () => { await loadTools(); K.stale = true; load(); UI.toast(value ? t("{tool} is the main tool").replace("{tool}", value) : t("No main tool")); $("#kwr-main-tool")?.focus({ preventScroll: true }); })
          .catch((err) => UI.toast(t(err.message), { kind: "crit" }));
        return;
      }
      if (el.matches?.("[data-kwr-select]")) { if (el.checked) K.selected.add(el.dataset.kwrSelect); else K.selected.delete(el.dataset.kwrSelect); const id = el.dataset.kwrSelect; UI.render({ keepScroll: true }); $$("[data-kwr-select]").find((x) => x.dataset.kwrSelect === id)?.focus(); return; }
      if (el.id === "kwr-select-all") { TP.view(KW_PAGES, filtered()).rows.forEach((row) => { /* the rows on this page only */ if (el.checked) K.selected.add(row.id); else K.selected.delete(row.id); }); UI.render({ keepScroll: true }); $("#kwr-select-all")?.focus(); return; }
      if (el.matches?.("[data-kwr-engine]")) { if (el.checked) K.refresh.engines.add(el.dataset.kwrEngine); else K.refresh.engines.delete(el.dataset.kwrEngine); updatePreview(); return; }
      if (el.id === "kwr-depth") { K.refresh.depth = Number(el.value); updatePreview(); return; }
      if (el.matches?.("[data-kwr-tool]")) { if (el.checked) K.refresh.picked.add(el.dataset.kwrTool); else K.refresh.picked.delete(el.dataset.kwrTool); updatePreview(); return; }
      if (el.id === "kwr-recent") { K.refresh.includeRecent = el.checked; updatePreview(); return; }
      if (el.id === "kwr-paid") { K.refresh.paid = el.checked; $("#kwr-paid-cap").hidden = !el.checked; updatePreview(); return; }
      if (el.id === "kwr-cap") { K.refresh.cap = Number(el.value) || 0; updatePreview(); return; }
      if (el.dataset?.col && el.closest("#kw-filter-panel")) { const k = el.dataset.col; setTimeout(() => $(`#kw-filter-panel [data-col="${k}"]`)?.focus({ preventScroll: true }), 0); }
      if (el.id === "kw-vol-file") { addVolumeFile(el); return; }
      if (el.id === "kwr-add-file") { const f = el.files?.[0]; $("#kwr-add-file-name").textContent = f ? f.name : t("No file chosen"); return; }
      if (el.id === "kwr-add-country" || el.id === "kwr-add-language") { shareMarket(); return; }
      if (el.id === "kwr-line") { K.panel.line = el.value; paintPanel(K.panel); $("#kwr-line")?.focus(); return; }
      if (el.id === "kwr-paid-on") {
        const tool = el.dataset.tool;
        api("PUT", `tools/${encodeURIComponent(tool)}/paid`, { on: el.checked }).then(async () => { await loadTools(); if (state.route === "settings" && !$("#panel")) UI.render(); }).catch((err) => { el.checked = !el.checked; UI.toast(t(err.message), { kind: "crit" }); });
      }
    });
    document.addEventListener("close", (e) => { if (e.target.id === "dlg") K.refresh = null; }, true);
    // The simpler screens: Enter or Space on a focused row opens its panel; while it's open, ↑ and ↓ open the row above or below
    // (from the row, the panel itself or nowhere in particular, never from a field or a list inside the panel).
    document.addEventListener("keydown", (e) => {
      if (!simple() || state.route !== "keywords" || e.altKey || e.metaKey || e.ctrlKey) return;
      const row = e.target.matches?.("#kw-table tbody tr[data-kwr-row]") ? e.target : e.target.matches?.("#kw-table tbody [data-kwr-open]") ? e.target.closest("tr[data-kwr-row]") : null;
      if (row === e.target && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); openKeyword(row.dataset.kwrRow, row); return; } // the keyword button opens it itself
      if ((e.key !== "ArrowDown" && e.key !== "ArrowUp") || !K.panel || !$("#panel") || $("#dlg")?.open) return;
      if (!(row || e.target === $("#panel") || e.target === document.body)) return;
      const rows = $$("#kw-table tbody tr[data-kwr-row]"), at = rows.findIndex((tr) => tr.dataset.kwrRow === K.panel.id);
      const next = at < 0 ? null : rows[at + (e.key === "ArrowDown" ? 1 : -1)];
      if (!next) return;
      e.preventDefault();
      openKeyword(next.dataset.kwrRow, next);
    });
  }
  const idsOfSelected = () => [...new Set([...K.selected].map((id) => rowById(id)?.keyword_id).filter(Boolean))];

  window.KW_REAL.seen = () => filtered().map((row) => row.id); // export.js: the rows on screen, in their order
  window.SCREENS = window.SCREENS || {};
  window.SCREENS.keywords = {
    init(helpers) {
      UI = helpers;
      ({ t, esc, icon, num, dec, status, logo, $, $$, state } = helpers);
      bind();
      // Volume is a column of its own (Track C). The simpler screens show the trend line and fold Impressions into Columns,
      // so Volume and the trend fit without the table growing wider (the panel still has the impressions).
      if (state.cols.sv === undefined) state.cols.sv = true;
      if (simple()) {
        state.cols.vol = false;
        if (state.cols.world === undefined) state.cols.world = false;
        // The warm-up and the menu hover fetch what Keywords first shows (screen-data.js).
        window.SCREEN_DATA?.screen?.("keywords", () => ["rankings", "tools"]);
      }
      // Another page, another size or a search draws the screen again; the helper puts the focus back where it was.
      TP.on(KW_PAGES, () => UI.render({ keepScroll: true }));
      TP.on(Q_PAGES, () => UI.render({ keepScroll: true }));
      // Add a note in the bar (table-tools.js) writes one per picked keyword, on other pages too.
      window.TT?.ownSource?.("kwr-selbar", () => [KW_PAGES, [...K.selected].map(rowById).filter(Boolean)]);
      if (state.route === "keywords" || state.route === "settings") load(); // otherwise when Keywords, Settings or ⌘K first needs it (F17)
      // Every Refresh started before a reload, or by a colleague, still shows.
      api("GET", "refresh/runs").then((answer) => answer.runs.forEach(follow)).catch(() => {});
    },
    page,
    after() {
      if (K.stale && !K.loading) load();
      // Filter's count adds the per-column filters, which table-tools.js draws as chips in its slot.
      const count = $("#kw-filter-count");
      if (count) { const n = Number(count.dataset.base || 0) + $$('[data-tt-slot="kw-table"] .tt-chip').length; count.textContent = num(n); count.hidden = !n; }
      openWanted();
      if (simple()) redrawIdeas();
    },
    address() {
      const out = {};
      const p = kwPages();
      if (p.q.trim()) out.q = p.q.trim();
      if (p.page) out.page = p.page + 1;
      if (p.per !== TP.PER[0]) out.per = p.per;
      if (K.panel && $("#panel") && !$("#panel.closing")) out.kw = K.panel.id;
      return out;
    },
    fromAddress(q) {
      const p = kwPages();
      p.q = (q.get("q") || "").slice(0, 200);
      if (TP.PER.includes(Number(q.get("per")))) p.per = Number(q.get("per")); // otherwise the size this browser last chose
      p.page = Math.max(0, (Number(q.get("page")) || 1) - 1);
      K.wantOpen = q.get("kw") || null;
    },
  };
  /* A keyword named in the address opens once the rows are in. */
  function openWanted() {
    if (K.wantKeyword && K.data && state.route === "keywords") {
      const w = K.wantKeyword;
      const found = (w.keywordId && K.data.rows.find((r) => r.keyword_id === w.keywordId && (!w.host || r.site === w.host)))
        || (w.keywordId && K.data.rows.find((r) => r.keyword_id === w.keywordId))
        || K.data.rows.find((r) => sameWord(r.keyword, w.keyword) && (!w.host || r.site === w.host));
      K.wantKeyword = null;
      // Not tracked here: the search itself, in Overview → Queries, rather than a list with no panel (keyword-links.js).
      if (!found && w.text && window.OV?.openQuery) { window.OV.openQuery({ host: w.host, query: w.text }); return; }
      if (found) {
        K.wantOpen = found.id; kwPages().q = "";
        if (!filtered().some((r) => r.id === found.id)) state.filter = "all"; // a chip that hides it is lifted
        kwPages().page = Math.max(0, Math.floor(filtered().findIndex((r) => r.id === found.id) / kwPages().per));
      }
    }
    if (!K.wantOpen || !K.data || state.route !== "keywords") return;
    const id = K.wantOpen;
    K.wantOpen = null;
    if (rowById(id) && (!$("#panel") || K.panel?.id !== id)) setTimeout(() => openKeyword(id), 0); // another keyword's panel gives way
  }
  window.addEventListener("seocc:site-added", () => { K.stale = true; });
  // Keywords added elsewhere (Competitors → Keyword check → Add to my keywords) show here without a reload.
  // The one choice of ranking changed (the card's View menu, or the keyword panel's chart): the chips, trend and board follow.
  // From the card, the keyboard goes back to its View button; from the panel, it stays in the panel.
  document.addEventListener("rank-source:changed", (e) => {
    if (state.route !== "keywords" || e.detail?.from === "board") return;
    K.bm = null;
    if (e.detail?.from === "panel" && K.panel) { const held = document.activeElement; UI.render({ keepScroll: true }); if (held?.isConnected) held.focus({ preventScroll: true }); return; }
    UI.render({ keepScroll: true });
    if (e.detail?.from === "card") $("[data-rank-trends] [data-rt-view]")?.focus({ preventScroll: true });
  });
  document.addEventListener("keywords:changed", () => { K.stale = true; K.queries = {}; window.RankTrends?.stale(); if (state.route === "keywords" && !K.loading) load(); });
  /* Other screens track a query through the same panel, so there's one way to add a keyword. queries: one or many. */
  /* window.KW, for other screens:
       KW.track(queries, host, opener, market)   the Add keywords panel, filled in (one query or many). On the simpler screens,
                                                 from Keyword ideas inside that panel, the words join its list instead.
       KW.open({ keywordId, keyword, host })     Keywords on that site, with that keyword's panel open once the rows are in.
       KW.recheck(keywordIds, { engine = "google", opener })
                                                 the Refresh dialog for those tracked keyword ids (the keyword_id of
                                                 /api/rankings rows), on one engine, from any screen and without leaving it:
                                                 the same preview, free-credit cost and Confirm, and the tray once it runs.
                                                 It loads the search tools first when Keywords hasn't been opened yet.
                                                 Focus goes back to `opener` when the dialog closes. Resolves to true once the
                                                 dialog is open, false when there was nothing to check or the tools couldn't load.
                                                 Switch on or off alike. */
  /* The same keyword whatever its spacing, width or case, as the server compares them (seo/serp/store.py clean_keyword). */
  const cleanWord = (v) => String(v || "").normalize("NFKC").replace(/[\u200b-\u200f\u2060\ufeff\u00ad]/g, "").replace(/\s+/g, " ").trim().toLocaleLowerCase();
  const sameWord = (a, b) => cleanWord(a) === cleanWord(b);
  window.KW = {
    /* keyword_id of that keyword on that site (any site when host is null); null when the list is in and doesn't hold it;
       undefined when the list hasn't loaded yet, so nobody can say. */
    trackedId(keyword, host = null) {
      const rows = K.data?.rows || window.SCREEN_DATA?.peek?.("rankings")?.rows;
      if (!rows) return undefined;
      const hit = rows.find((r) => sameWord(r.keyword, keyword) && (!host || r.site === host));
      return hit ? hit.keyword_id : null;
    },
    track: (queries, host, opener, market) => {
      const words = [].concat(queries).filter(Boolean);
      if (simple() && opener?.closest?.("#kwr-ideas-slot") && $("#kwr-add-form")) { addToList(words, market || {}, opener); return; }
      addPanel(opener, words.join("\n"), host, market || {});
    },
    async recheck(keywordIds, { engine = "google", opener = null } = {}) {
      const ids = [...new Set([].concat(keywordIds ?? []).map(Number).filter((n) => Number.isInteger(n) && n > 0))];
      if (!ids.length) return false;
      if (!K.tools) {
        try { await loadTools(); } catch (err) { UI.toast(t(err.message), { kind: "crit" }); return false; }
      }
      if ($("#dlg")?.open) $("#dlg").close();
      openRefresh(ids, [ENGINES.some(([id]) => id === engine) ? engine : "google"]);
      const back = opener || document.activeElement;
      $("#dlg").addEventListener("close", () => { if (back?.isConnected) back.focus({ preventScroll: true }); }, { once: true });
      return true;
    },
    /* The Keywords Dashboard tab (dash-keywords-pages.js): what OceanKP.keywords needs, from a rankings answer, on one engine. */
    dashArgs(data, e = "google") {
      const host = UI.siteHostPicked();
      const all = (data?.rows || []).filter((row) => !host || row.site === host);
      const view = (row) => row.engines?.[e] || {}, good = (row) => (view(row).main?.status === "ok" ? view(row).main.p : null);
      let change = 0, compared = 0;
      all.forEach((r) => { if (!view(r).move) return; compared += 1; change += top10Step(view(r)); });
      return { all, e, engine: e, good, sure: sureOf(e), ...cardAge(all, e), moved: { change, compared }, gsc: e === "google" && kwbSource() === "gsc", through: data?.data_through, engineName: name(e), brand: brandLabel };
    },
    /* Open one keyword's panel from anywhere: Keywords opens on its site, and the panel opens once the rows are in. */
    open({ keywordId = null, keyword = "", host = null } = {}) {
      if (host) UI.pickSite(host);
      K.wantKeyword = { keywordId, keyword: String(keyword || ""), text: String(keyword || "").trim(), host };
      if (state.route !== "keywords") UI.go("keywords"); else openWanted();
      if (K.stale && !K.loading) load(); else openWanted();
    },
  };
})();
