import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/connexion',
    load: () => import('./LoginPage.svelte'),
    title: 'Connexion',
    crumbs: [{ label: 'Connexion' }],
    access: 'public',
    layout: 'bare',
    narrowOk: true,
  },
  {
    path: '/inscription',
    load: () => import('./RegisterPage.svelte'),
    title: 'Créer un compte',
    crumbs: [{ label: 'Créer un compte' }],
    access: 'public',
    layout: 'bare',
    narrowOk: true,
  },
  {
    path: '/mot-de-passe-oublie',
    load: () => import('./RecoverPage.svelte'),
    title: 'Mot de passe oublié',
    crumbs: [{ label: 'Mot de passe oublié' }],
    access: 'public',
    layout: 'bare',
    narrowOk: true,
  },
];
