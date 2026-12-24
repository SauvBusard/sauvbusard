import type { Role } from './types';

export const GRADE_DESCRIPTION: Record<Role, string> = {
  observer: 'Application mobile uniquement : saisie terrain, carte communautaire, ses données.',
  confirmed_observer: 'Application + site web de base : carte, observations, nids, photothèque, tableau de bord, ses exports.',
  data_manager:
    'Application + site complet : analyses, qualité, atelier SQL, aide IA, jeux de données, exports nationaux ; corrige le contenu de tous les membres (avec la 2FA).',
  admin: 'Tout, y compris comptes, validations, modération, secteurs et réglages (2FA obligatoire).',
};

export const GRADE_REQUIRED_TITLE: Record<Role, string> = {
  observer: 'Réservé aux observateurs',
  confirmed_observer: 'Réservé aux observateurs confirmés',
  data_manager: 'Réservé aux manageurs de données',
  admin: 'Réservé aux administrateurs',
};
