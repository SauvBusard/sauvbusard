export const SPECIES_NAMES: Record<string, string> = {
  pygargus: 'Busard cendré',
  cyaneus: 'Busard Saint-Martin',
  aeruginosus: 'Busard des roseaux',
  macrourus: 'Busard pâle',
  maillardi: 'Busard de Maillard',
  unknown: 'Indéterminé',
};

export const SPECIES_ABBR: Record<string, string> = {
  pygargus: 'BC',
  cyaneus: 'BSM',
  aeruginosus: 'BDR',
  macrourus: 'BP',
  maillardi: 'BM',
  unknown: 'B?',
};

export const NEST_STATUS_NAMES: Record<string, string> = {
  suspected: 'Nid supposé',
  located: 'Nid localisé',
  marked: 'Jalonné',
  protected: 'Protégé',
  fledged: 'Jeunes à l’envol',
  fledged_cleared: 'Envol, enclos retiré',
  failed_protected: 'Protégé en échec',
  failed: 'Nid en échec',
};
