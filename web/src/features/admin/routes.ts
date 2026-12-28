import HardDriveIcon from '@lucide/svelte/icons/hard-drive';
import HexagonIcon from '@lucide/svelte/icons/hexagon';
import MapIcon from '@lucide/svelte/icons/map';
import HouseIcon from '@lucide/svelte/icons/house';
import HistoryIcon from '@lucide/svelte/icons/history';
import MegaphoneIcon from '@lucide/svelte/icons/megaphone';
import ScrollTextIcon from '@lucide/svelte/icons/scroll-text';
import ServerIcon from '@lucide/svelte/icons/server';
import Trash2Icon from '@lucide/svelte/icons/trash-2';
import UserCheckIcon from '@lucide/svelte/icons/user-check';
import UserXIcon from '@lucide/svelte/icons/user-x';
import UsersIcon from '@lucide/svelte/icons/users';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/admin',
    load: () => import('./HomePage.svelte'),
    title: 'Administration',
    crumbs: [{ label: 'Administration' }],
    access: 'admin',
    narrowOk: true,
    nav: { group: 'admin', icon: HouseIcon, order: 10, label: "Vue d’ensemble", testid: TID.nav.home },
  },
  {
    path: '/admin/validations',
    load: () => import('./ApprovalsPage.svelte'),
    title: 'Validations',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Validations' }],
    access: 'admin',
    narrowOk: true,
    nav: { group: 'admin', icon: UserCheckIcon, order: 20, label: 'Validations', testid: TID.nav.approvals, count: 'approvals', goKey: 'v' },
  },
  {
    path: '/admin/utilisateurs',
    load: () => import('./UsersPage.svelte'),
    title: 'Utilisateurs',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Utilisateurs' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: UsersIcon, order: 40, label: 'Utilisateurs', testid: TID.nav.users },
  },
  {
    path: '/admin/inactifs',
    load: () => import('./DeadPage.svelte'),
    title: 'Comptes inactifs',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Inactifs' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: UserXIcon, order: 50, label: 'Inactifs', testid: TID.nav.dead },
  },
  {
    path: '/admin/secteurs',
    load: () => import('./SectorsPage.svelte'),
    title: 'Secteurs',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Secteurs' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: HexagonIcon, order: 60, label: 'Secteurs', testid: TID.nav.sectors },
  },
  {
    path: '/admin/territoire',
    load: () => import('./TerritoryPage.svelte'),
    title: 'Territoire suivi',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Territoire suivi' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: MapIcon, order: 65, label: 'Territoire suivi', testid: TID.nav.territory },
  },
  {
    path: '/admin/messages',
    load: () => import('./MessagesPage.svelte'),
    title: 'Messages aux membres',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Messages' }],
    access: 'admin',
    narrowOk: true,
    nav: { group: 'admin', icon: MegaphoneIcon, order: 75, label: 'Messages', testid: TID.nav.messages },
  },
  {
    path: '/admin/stockage',
    load: () => import('./StoragePage.svelte'),
    title: 'Stockage',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Stockage' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: HardDriveIcon, order: 70, label: 'Stockage', testid: TID.nav.storage },
  },
  {
    path: '/admin/etat',
    load: () => import('./HealthPage.svelte'),
    title: 'État du serveur',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'État' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: ServerIcon, order: 80, label: 'État', testid: TID.nav.health },
  },
  {
    path: '/admin/corbeille',
    load: () => import('./TrashPage.svelte'),
    title: 'Corbeille de tous',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Corbeille' }],
    access: 'admin',
    grade: 'data_manager',
    narrowOk: false,
    nav: { group: 'admin', icon: Trash2Icon, order: 90, label: "Corbeille de l’association", testid: TID.nav.trash },
  },
  {
    path: '/admin/journal',
    load: () => import('./AuditPage.svelte'),
    title: 'Journal',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Journal' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: ScrollTextIcon, order: 100, label: 'Journal', testid: TID.nav.audit },
  },
  {
    path: '/admin/modifications',
    load: () => import('./VersionsPage.svelte'),
    title: 'Dernières modifications',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Dernières modifications' }],
    access: 'admin',
    narrowOk: false,
    nav: { group: 'admin', icon: HistoryIcon, order: 96, label: 'Dernières modifications', testid: TID.nav.versions },
  },
  {
    path: '/admin/utilisateurs/:id',
    load: () => import('./UsersPage.svelte'),
    title: 'Utilisateur',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Utilisateurs', path: '/admin/utilisateurs' }, { label: 'Fiche' }],
    access: 'admin',
  },
  { path: '/admin/approvals', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/validations' },
  { path: '/admin/users', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/utilisateurs' },
  { path: '/admin/dead', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/inactifs' },
  { path: '/admin/sectors', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/secteurs' },
  { path: '/admin/storage', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/stockage' },
  { path: '/admin/health', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/etat' },
  { path: '/admin/trash', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/corbeille' },
  { path: '/admin/reports', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/signalements' },
  { path: '/admin/versions', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/modifications' },
  { path: '/admin/audit', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'admin', redirect: '/admin/journal' },
  { path: '/admin/login', load: () => import('./HomePage.svelte'), title: '', crumbs: [], access: 'public', redirect: '/connexion?suite=%2Fadmin' },
];
