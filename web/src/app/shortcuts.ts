export interface ShortcutRow {
  keys: string;
  label: string;
}

export const SHORTCUTS: { group: string; rows: ShortcutRow[] }[] = [
  {
    group: 'Partout',
    rows: [
      { keys: 'Mod+K', label: 'Palette de commandes' },
      { keys: '?', label: 'Aide des raccourcis' },
      { keys: 'h', label: 'Aide et tutoriels' },
      { keys: '[', label: 'Replier ou déplier la barre latérale' },
      { keys: 'g c', label: 'Aller à la carte' },
      { keys: 'g o', label: 'Aller aux observations' },
      { keys: 'g n', label: 'Aller aux nids' },
      { keys: 'g m', label: 'Aller à la photothèque' },
      { keys: 'g a', label: 'Aller à l’analyse' },
      { keys: 'g s', label: 'Aller à l’atelier SQL' },
      { keys: 'g i', label: 'Aller à l’aide IA pour le SQL' },
      { keys: 'g d', label: 'Aller aux jeux de données' },
      { keys: 'g v', label: 'Aller aux validations (admin)' },
      { keys: 'g r', label: 'Aller aux signalements (admin)' },
      { keys: 'Escape', label: 'Fermer le panneau ou le dialogue, puis vider la sélection' },
    ],
  },
  {
    group: 'Listes et carte',
    rows: [
      { keys: '/', label: 'Filtre texte de la vue' },
      { keys: 'n', label: 'Nouvelle observation ou nouveau nid' },
      { keys: 'f', label: 'Cadrer la carte sur la sélection' },
      { keys: 'm', label: 'Carte seule (second appui : vue partagée)' },
      { keys: 't', label: 'Tableau seul (second appui : vue partagée)' },
    ],
  },
  {
    group: 'Tableaux',
    rows: [
      { keys: 'j', label: 'Ligne suivante' },
      { keys: 'k', label: 'Ligne précédente' },
      { keys: 'Enter', label: 'Ouvrir la ligne dans le panneau' },
      { keys: 'Shift+Enter', label: 'Ouvrir la fiche pleine page' },
      { keys: 'x', label: 'Cocher la ligne' },
      { keys: 'Shift+ArrowDown', label: 'Étendre la sélection' },
      { keys: 'Mod+A', label: 'Tout sélectionner (lignes filtrées)' },
    ],
  },
  {
    group: 'Panneau, fiche et formulaires',
    rows: [
      { keys: ',', label: 'Élément précédent' },
      { keys: '.', label: 'Élément suivant' },
      { keys: 'e', label: 'Modifier' },
      { keys: 'Delete', label: 'Mettre à la corbeille' },
      { keys: 'Mod+Z', label: 'Annuler la dernière modification' },
      { keys: 'Mod+Enter', label: 'Enregistrer, ou exécuter la requête SQL' },
      { keys: 'Mod+Shift+Enter', label: 'Enregistrer et nouvelle, ou exécuter la sélection' },
    ],
  },
  {
    group: 'Administration',
    rows: [
      { keys: 'a', label: 'Valider le compte' },
      { keys: 'r', label: 'Refuser le compte' },
      { keys: 'c', label: 'Voir la carte d’adhérent du compte' },
      { keys: '+ - 0 t', label: 'Carte : zoom avant, arrière, ajuster, pivoter' },
      { keys: 'd', label: 'Classer le signalement sans suite' },
      { keys: 't', label: 'Mettre le contenu signalé à la corbeille' },
      { keys: 's', label: 'Suspendre l’auteur' },
      { keys: 'b', label: 'Mettre à la corbeille et suspendre l’auteur' },
    ],
  },
];
