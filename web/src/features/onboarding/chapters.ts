import type { Component } from 'svelte';
import ChartLineIcon from '@lucide/svelte/icons/chart-line';
import CompassIcon from '@lucide/svelte/icons/compass';
import DiamondIcon from '@lucide/svelte/icons/diamond';
import MapIcon from '@lucide/svelte/icons/map';
import PencilLineIcon from '@lucide/svelte/icons/pencil-line';
import ShieldCheckIcon from '@lucide/svelte/icons/shield-check';
import UserCheckIcon from '@lucide/svelte/icons/user-check';
import { gradeAtLeast } from '../../lib/session/grades';
import { CATALOG, type ChapterId, type ChapterMeta, type Viewer } from './catalog';
import type { Side } from './geometry';
import type { Target } from './targets';

export type StepAction =
  | { kind: 'key'; combos: string[] }
  | { kind: 'click' }
  | { kind: 'modal'; testid: string }
  | { kind: 'appear'; selector: string }
  | { kind: 'change' }
  | { kind: 'save' }
  | { kind: 'route'; pattern: string };

export interface Env {
  viewer: Viewer;
  compact: boolean;
}

export interface StepDef {
  id: string;
  route?: string;
  at?: string;
  screen?: Target;
  target?: Target;
  title: string;
  body: string;
  hint?: string;
  keys?: string;
  action?: StepAction;
  onNext?: 'click';
  focus?: 'target';
  prefer?: Side[];
  when?: (env: Env) => boolean;
}

export interface ChapterDef extends ChapterMeta {
  summary: string;
  icon: Component;
  practice?: boolean;
  returnOnEnd?: boolean;
  steps: StepDef[];
}

const meta = (id: ChapterId): ChapterMeta => CATALOG.find((c) => c.id === id)!;

export const isDataManager = (env: Env): boolean => gradeAtLeast(env.viewer.role, 'data_manager');

const SAVE_KEYS = ['Mod+Enter', 'Mod+Shift+Enter'];

export const CHAPTERS: ChapterDef[] = [
  {
    ...meta('basics'),
    summary: 'Barre latérale, palette de commandes, raccourcis et préférences d’affichage.',
    icon: CompassIcon,
    returnOnEnd: true,
    steps: [
      {
        id: 'sidebar',
        target: ['sidebar', 'sidebar.rail'],
        title: 'La barre latérale',
        body: 'Terrain pour saisir et suivre, Analyse pour comprendre les données. Au clavier, g puis une lettre y mène directement (g c : la carte).',
        prefer: ['right'],
      },
      {
        id: 'toggle',
        target: 'sidebar.toggle',
        title: 'Replier ou déplier',
        body: 'La touche [ réduit la barre à ses icônes ou la déplie ; dépliée, elle pousse le contenu sans le masquer. Votre choix reste le même d’une page à l’autre et au rechargement.',
        hint: 'Essayez :',
        keys: '[',
        action: { kind: 'key', combos: ['['] },
        prefer: ['right', 'bottom'],
      },
      {
        id: 'palette',
        target: 'topbar.search',
        title: 'La palette de commandes',
        body: 'Pages, actions, nids, marques : tout se trouve en tapant quelques lettres.',
        hint: 'Ouvrez-la, puis Échap :',
        keys: 'Mod+K',
        action: { kind: 'modal', testid: 'palette.dialog' },
        prefer: ['bottom'],
      },
      {
        id: 'shortcuts',
        target: 'sidebar.shortcuts',
        title: 'Les raccourcis',
        body: 'Tous s’affichent avec la touche ?, et ceux à une seule touche se désactivent dans les préférences.',
        hint: 'Affichez-les, puis Échap :',
        keys: '?',
        action: { kind: 'modal', testid: 'shortcuts.dialog' },
        prefer: ['right', 'top'],
      },
      {
        id: 'density',
        route: '/compte/preferences',
        screen: 'account.prefs.density',
        target: 'account.prefs.density',
        title: 'Densité et thème',
        body: 'Compacte pour voir plus de lignes, confortable pour lire. Le thème sombre se règle ici aussi.',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'help',
        target: 'sidebar.help',
        title: 'L’aide reste à portée',
        body: 'Ce tutoriel et les suivants se rejouent ici, ou avec la touche h. Le glossaire explique chaque mot des fiches.',
        prefer: ['right', 'top'],
      },
    ],
  },
  {
    ...meta('entry'),
    summary: 'Un exercice sur le vrai formulaire : rien n’est envoyé au serveur.',
    icon: PencilLineIcon,
    practice: true,
    returnOnEnd: true,
    steps: [
      {
        id: 'position',
        route: '/observations/nouvelle',
        screen: 'entry.obs.screen',
        target: 'entry.obs.position',
        title: 'Placer le point',
        body: 'Cliquez sur la carte à droite, ou tapez des coordonnées comme 48.68, 5.89.',
        hint: 'Essayez, l’exercice ne part nulle part.',
        action: { kind: 'change' },
        focus: 'target',
        prefer: ['bottom'],
      },
      {
        id: 'species',
        target: 'entry.obs.species',
        title: 'L’espèce au clavier',
        body: 'Tapez « cen » puis Entrée pour le busard cendré. Tab passe au champ suivant.',
        action: { kind: 'change' },
        focus: 'target',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'behaviour',
        target: 'entry.obs.behaviour',
        title: 'Comportement et sensibilité',
        body: 'Chaque comportement est décrit dans la liste, sans ouvrir d’aide. À partir de « Cris d’alarme », l’observation est sensible : sa localisation exacte est réservée aux membres vérifiés.',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'save',
        target: 'entry.obs.save_new',
        title: 'Enregistrer et enchaîner',
        body: 'Ctrl Maj Entrée enregistre et rouvre une fiche vide avec la même date : idéal pour une série. Ctrl Entrée enregistre seulement.',
        hint: 'Essayez, rien ne sera envoyé :',
        keys: 'Mod+Shift+Enter',
        action: { kind: 'save' },
        prefer: ['top'],
      },
      {
        id: 'media',
        target: 'upload.zone',
        title: 'Photos et vidéos',
        body: 'Glissez-les ici. Elles sont réduites et débarrassées de leurs métadonnées (EXIF, GPS) dans votre navigateur, avant tout envoi.',
        prefer: ['top', 'bottom'],
      },
      {
        id: 'nest',
        route: '/nids/nouveau',
        screen: 'entry.nest.screen',
        target: 'entry.nest.status',
        title: 'Un nid',
        body: 'Même formulaire pour un nid : espèce, type de nid, statut, type de culture, protection. Le bouton d’aide à côté de chaque champ explique les mots.',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'farmer',
        target: 'entry.nest.farmer_contact',
        title: 'Le contact de l’agriculteur',
        body: 'Visible du responsable du nid et des responsables de secteur seulement, jamais exporté.',
        prefer: ['top', 'bottom'],
      },
      {
        id: 'done',
        title: 'Exercice terminé',
        body: 'Rien n’a été envoyé et la fiche d’essai est effacée. Pour une vraie saisie : la touche n depuis la carte, ou « Nouvelle observation » dans la palette.',
      },
    ],
  },
  {
    ...meta('map'),
    summary: 'Carte et tableau liés, légende, couches, filtres et accès réservé aux membres vérifiés.',
    icon: MapIcon,
    steps: [
      {
        id: 'map',
        route: '/carte',
        screen: 'ws.map',
        target: 'ws.map',
        title: 'Carte et tableau, ensemble',
        body: 'Ils montrent les mêmes données : ce que vous sélectionnez sur l’une s’allume sur l’autre.',
        prefer: ['right', 'bottom'],
      },
      {
        id: 'legend',
        target: 'ws.legend.toggle',
        title: 'La légende',
        body: 'Un disque est une observation, un carré un nid ; la couleur donne l’espèce ou le statut du nid.',
        prefer: ['bottom'],
      },
      {
        id: 'layers',
        target: 'ws.layers',
        title: 'Couches et fonds',
        body: 'Fond plan ou photo aérienne (Ortho), puis observations, nids, secteurs et carte de chaleur.',
        prefer: ['bottom'],
      },
      {
        id: 'filters',
        target: ['filters.add', 'filters.bar'],
        title: 'Les filtres',
        body: 'Espèce, dates, statut… Ils vivent dans l’adresse de la page : copiez-la pour partager exactement cette vue.',
        prefer: ['bottom'],
      },
      {
        id: 'exact',
        target: 'ws.map',
        title: 'Positions exactes, accès réservé',
        body: 'Accès réservé aux membres vérifiés : chaque compte est validé avec sa carte d’adhérent LPO. Ne partagez pas ces positions : un nid repéré peut être détruit.',
        prefer: ['right', 'bottom'],
      },
      {
        id: 'split',
        target: 'ws.split.mode',
        title: 'Disposition',
        body: 'Carte seule, vue partagée ou tableau seul ; au clavier, m et t.',
        prefer: ['bottom', 'left'],
      },
    ],
  },
  {
    ...meta('nests'),
    summary: 'Statuts, fiche complète, visites et historique d’un nid.',
    icon: DiamondIcon,
    steps: [
      {
        id: 'list',
        route: '/nids',
        screen: 'ws.table',
        target: '[data-testid^="grid.row."]',
        title: 'Un nid par ligne',
        body: 'j et k parcourent la liste, Entrée ouvre le nid dans le panneau.',
        hint: 'Ouvrez-en un :',
        keys: 'Enter',
        action: { kind: 'appear', selector: '[data-testid="panel.nest"]' },
        onNext: 'click',
        prefer: ['bottom'],
      },
      {
        id: 'status',
        screen: 'panel.nest',
        target: ['panel.status', 'panel.nest'],
        title: 'Statut et prochaine étape',
        body: 'Supposé, localisé, jalonné (piquets posés), protégé (enclos), envol : le statut indique l’action conseillée.',
        prefer: ['left', 'bottom'],
      },
      {
        id: 'open',
        target: 'panel.open_full',
        title: 'La fiche complète',
        body: 'Visites, poussins et historique s’ouvrent en pleine page ; Maj Entrée y mène depuis la liste.',
        action: { kind: 'route', pattern: '/nids/*' },
        onNext: 'click',
        prefer: ['left', 'bottom'],
      },
      {
        id: 'visits',
        at: '/nids/*',
        screen: 'nest.screen',
        target: 'nest.visits',
        title: 'Les visites',
        body: 'Œufs, poussins et notes de chaque passage. Sur un nid que vous suivez, une visite s’ajoute en ligne, au clavier.',
        prefer: ['top', 'bottom'],
      },
      {
        id: 'timeline',
        target: ['nest.timeline', 'nest.history'],
        title: 'L’historique',
        body: 'Chaque changement de statut est daté et signé : la saison se relit d’un coup d’œil.',
        prefer: ['bottom', 'top'],
      },
    ],
  },
  {
    ...meta('analysis'),
    summary: 'Tableau de bord, graphes, atelier SQL, exports et aide IA.',
    icon: ChartLineIcon,
    steps: [
      {
        id: 'filters',
        route: '/analyse',
        screen: 'analysis.screen',
        target: ['filters.year', 'analysis.screen'],
        title: 'Les filtres du tableau de bord',
        body: 'Saison, espèces, zone : toute la page suit. Un clic sur un graphe filtre aussi les autres.',
        prefer: ['bottom'],
      },
      {
        id: 'tiles',
        target: 'analysis.tile.pairs_observed',
        title: 'Les chiffres clés',
        body: 'Comparés à la moyenne des saisons précédentes ; « n trop faible » signale un effectif peu fiable.',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'charts',
        target: 'analysis.chart.phenology',
        title: 'Les graphes',
        body: 'Chacun bascule en tableau et s’exporte en PNG ou en CSV.',
        prefer: ['right', 'top', 'bottom'],
      },
      {
        id: 'sql',
        when: isDataManager,
        route: '/sql',
        screen: 'sql.screen',
        target: 'sql.editor',
        title: 'L’atelier SQL',
        body: 'Le même jeu de données, interrogé dans votre navigateur.',
        hint: 'Exécutez la requête :',
        keys: 'Mod+Enter',
        action: { kind: 'appear', selector: '[data-testid="sql.result.rowcount"]' },
        prefer: ['bottom'],
      },
      {
        id: 'saved',
        when: isDataManager,
        target: 'sql.saved',
        title: 'Mes requêtes',
        body: 'Enregistrez une requête pour la retrouver ; « Exemples » donne des points de départ.',
        prefer: ['bottom', 'left'],
      },
      {
        id: 'exports',
        when: isDataManager,
        target: ['sql.export_csv', 'sql.run'],
        title: 'Les exports',
        body: 'CSV, Parquet ou PNG. Ces données sont réservées aux membres validés : ne les diffusez pas, un nid repéré peut être détruit.',
        prefer: ['bottom', 'left'],
      },
      {
        id: 'ai',
        when: isDataManager,
        target: 'sql.ai_help',
        title: 'L’aide IA',
        body: 'Votre assistant IA écrit la requête avec le guide des tables et des règles ; relisez-la toujours avant de l’exécuter.',
        prefer: ['bottom', 'left'],
      },
      {
        id: 'ai_guide',
        when: isDataManager,
        route: '/analyse/aide-ia',
        screen: 'ai.screen',
        target: ['ai.copy_guide', 'ai.screen'],
        title: 'Le guide pour votre assistant',
        body: 'Copiez-le au début de la conversation, sans jamais y coller la position d’un nid. Plus bas, le serveur MCP branche l’assistant avec un jeton personnel.',
        prefer: ['bottom', 'right'],
      },
    ],
  },
  {
    ...meta('account'),
    summary: 'Double authentification, codes de secours, sessions, jetons d’accès, carte d’adhérent et corbeille.',
    icon: ShieldCheckIcon,
    steps: [
      {
        id: 'mfa',
        route: '/compte/securite',
        screen: 'account.screen',
        target: ['account.mfa.status', 'account.mfa.enable'],
        title: 'La double authentification',
        body: 'Un code à 6 chiffres s’ajoute au mot de passe. Votre compte ouvre l’accès à des nids : protégez-le.',
        prefer: ['bottom', 'left'],
      },
      {
        id: 'recovery',
        target: 'account.recovery.regenerate',
        title: 'Les codes de secours',
        body: 'Sans email, ils sont votre seul moyen de récupérer le compte. Gardez-les hors ligne.',
        prefer: ['bottom', 'top'],
      },
      {
        id: 'sessions',
        target: 'account.sessions',
        title: 'Les sessions actives',
        body: 'Déconnectez à distance un téléphone perdu ou un ordinateur partagé.',
        prefer: ['top', 'bottom', 'left'],
      },
      {
        id: 'tokens',
        target: ['account.tokens', '[data-testid^="account.tokens."]'],
        title: 'Les jetons d’accès',
        body: 'Pour un outil qui lit les données en votre nom, comme le serveur MCP de l’aide IA : lecture seule, un jeton par usage, révocable à tout moment.',
        prefer: ['top', 'bottom'],
      },
      {
        id: 'card',
        route: '/compte',
        screen: 'account.screen',
        target: ['account.card', 'account.card.status'],
        title: 'La carte d’adhérent',
        body: 'Un administrateur la vérifie avant de valider le compte : c’est elle qui ouvre l’accès aux données réservées aux membres.',
        prefer: ['top', 'bottom', 'left'],
      },
      {
        id: 'trash',
        route: '/corbeille',
        screen: 'trash.screen',
        target: ['trash.screen'],
        title: 'La corbeille',
        body: 'Ce que vous supprimez y reste 90 jours, restaurable, puis s’efface définitivement.',
        prefer: ['bottom', 'right'],
        when: (env) => env.viewer.approved,
      },
    ],
  },
  {
    ...meta('admin'),
    summary: 'Validations et visionneuse de carte, modération, actualisation des données.',
    icon: UserCheckIcon,
    steps: [
      {
        id: 'home',
        route: '/admin',
        screen: 'admin.home.screen',
        target: ['admin.summary.pending', 'admin.home.screen'],
        title: 'L’accueil de l’administration',
        body: 'Comptes en attente, cartes à vérifier, signalements : tout ce qui attend une décision.',
        prefer: ['bottom', 'right'],
      },
      {
        id: 'approvals',
        route: '/admin/validations',
        screen: 'admin.approvals.screen',
        target: ['[data-testid^="admin.approvals.row."]', 'admin.approvals.empty'],
        title: 'Les validations',
        body: 'a valide, r refuse. Vérifiez d’abord la carte d’adhérent : un compte validé voit les nids.',
        prefer: ['bottom'],
      },
      {
        id: 'viewer',
        target: '[data-testid^="admin.approvals.view_card."]',
        title: 'La visionneuse de carte',
        body: 'c l’ouvre ; + − 0 et t zooment, ajustent et pivotent l’image.',
        prefer: ['left', 'bottom'],
      },
      {
        id: 'reports',
        route: '/admin/signalements',
        screen: 'admin.reports.screen',
        target: ['admin.reports.list', 'admin.reports.empty', 'admin.reports.screen'],
        title: 'La modération',
        body: 'd classe sans suite, t met le contenu à la corbeille, s suspend l’auteur.',
        prefer: ['right', 'bottom'],
      },
      {
        id: 'refresh',
        route: '/admin/etat',
        screen: 'admin.health.screen',
        target: 'admin.health.refresh',
        title: 'Les données d’analyse',
        body: 'Actualisez-les après une correction importante ; la palette le propose aussi.',
        prefer: ['bottom', 'left'],
      },
    ],
  },
];

export function chapterDef(id: ChapterId): ChapterDef {
  return CHAPTERS.find((c) => c.id === id)!;
}

export function stepsFor(chapter: ChapterDef, env: Env): StepDef[] {
  return chapter.steps.filter((s) => !s.when || s.when(env));
}

export function routeAt(steps: StepDef[], index: number): string | null {
  for (let i = Math.min(index, steps.length - 1); i >= 0; i--) {
    const step = steps[i];
    const where = step?.at ?? step?.route;
    if (where) return where;
  }
  return null;
}
