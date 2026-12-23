import * as z from 'zod/v4';

export const CODES = {
  species: { pygargus: 'Busard cendré', cyaneus: 'Busard Saint-Martin', aeruginosus: 'Busard des roseaux', macrourus: 'Busard pâle', maillardi: 'Busard de Maillard', unknown: 'Busard indéterminé' },
  sex: { male: 'Mâle', female: 'Femelle', pair: 'Couple', immature: 'Immature', female_type: 'Type femelle', unknown: 'Indéterminé' },
  breeding_index: {
    '0': 'Hors reproduction',
    '1': 'Observation pendant la période de reproduction dans un milieu favorable',
    '2': 'Comportement territorial (parade)',
    '3': "Cris d'alarme ou autre comportement agité suggérant la présence d'un nid",
    '4': 'Transport de matériel, construction de nid',
    '5': 'Passage de proie',
    '6': 'Adulte gagnant un nid',
    '7': 'Nid avec œuf(s)',
    '8': 'Nid avec poussin(s)',
    '9': 'Juvénile volant (pour nid non visité)',
  },
  tag_status: { no: 'Non marqué', unread: 'Marque non lue', read: 'Marque lue', undefined: 'Non défini' },
  location_source: { gps: 'Position GPS', map: 'Point placé sur la carte' },
  status: {
    suspected: 'Nid supposé',
    located: 'Nid localisé (drone ou à pied)',
    marked: 'Nid localisé et jalonné',
    protected: 'Nid jalonné et protégé par un enclos',
    fledged: "Jeunes à l'envol",
    fledged_cleared: "Jeunes à l'envol, enclos retiré",
    failed_protected: 'Nid protégé en échec',
    failed: 'Nid en échec',
  },
  sheet_type: { NID: 'NID (œufs ou jeunes présents)', CPL: 'CPL (couple sans œufs ni jeunes)' },
  nest_type: { birth: 'Naissance', host: 'Accueil', care_center: 'Centre de soins (CDS)', hack: 'Taquet', release_site: 'Site de lâcher' },
  date_precision: { exact: 'Date exacte', before: 'Avant cette date', after: 'Après cette date' },
  laying_code: { OBS: 'Ponte observée', DED: 'Ponte déduite' },
  habitat: {
    AVO: 'Avoine', BAB: 'Bande-abri', BLE: 'Blé (non barbu)', BLB: 'Blé barbu', CIV: 'CIVE', COL: 'Colza', CF: 'Coupe forestière', DAC: 'Dactyle', FET: 'Fétuque', FRI: 'Friche', PRA: 'Graminées diverses (prairie)', JAC: 'Jachère', LAH: 'Lande humide (bruyères, molinie, bourdaine)', LAS: 'Lande sèche (genêts, ajoncs, bruyère)', LUZ: 'Luzerne', MAR: 'Marais', ORP: 'Orge de printemps', ORH: "Orge d'hiver", PIN: "Pinède d'âge indéterminé", POI: 'Pois', RAY: 'Ray-grass', FEU: 'Régénération de feuillus', RON: 'Roncier, soude, clématite (buisson)', ROS: 'Roselière', AUT: 'Autre (préciser dans les remarques)',
  },
  protection_method: {
    NON: "Pas d'intervention", CGT: 'Cage-traîneau', CAG: 'Cage sans fond / carré grillagé avant moisson', SA: 'Système anti-verse', DEG: 'Déplacement + grillage', DEP: 'Déplacement', JAL: 'Jalons', BOT: 'Bottes de paille', CEL: 'Clôture électrique', INJ: 'Injection dans un autre nid', NTM: 'Nid trouvé à la moisson', CDS: 'Centre de soins', CANM: 'Carré non moissonné', AUT: 'Autre',
  },
  adult_identity: { ringed: 'Bagué', not_ringed: 'Non bagué', tagged_read: 'Marque alaire lue', tagged_unread: 'Marque alaire non lue', not_tagged: 'Sans marque', unknown: 'Inconnu' },
  farmer_agreement: { yes: 'Oui', no: 'Non', pending: 'En attente' },
  chick_sex: { '?': 'Indéterminé', female: 'Femelle', female_probable: 'Femelle probable', male: 'Mâle', male_probable: 'Mâle probable' },
} as const;

type CodeList = keyof typeof CODES;

const legend = (list: CodeList) =>
  Object.entries(CODES[list])
    .map(([code, label]) => `${code} = ${label}`)
    .join(' ; ');

const codes = <L extends CodeList>(list: L) => Object.keys(CODES[list]) as [string, ...string[]];
const coded = (list: CodeList, label: string) => z.enum(codes(list)).describe(`${label}. Codes : ${legend(list)}`);
const day = (label: string) => z.string().regex(/^\d{4}-\d{2}-\d{2}$/).nullable().describe(`${label} (AAAA-MM-JJ, null pour effacer)`);
const count = (label: string) => z.number().int().min(0).nullable().describe(`${label} (entier ≥ 0, null si inconnu)`);
const text = (max: number, label: string) => z.string().max(max).nullable().describe(`${label} (${max} caractères au plus, null pour effacer)`);
const uuid = (label: string) => z.string().uuid().describe(label);
const instant = (label: string) => z.string().describe(`${label} (date et heure ISO 8601 avec fuseau, par exemple 2026-05-14T09:30:00+02:00)`);

export const OBSERVATION_FIELDS = {
  observed_at: instant("Date et heure de l'observation, pas plus de 5 minutes dans le futur"),
  lat: z.number().min(-90).max(90).describe('Latitude WGS 84 en degrés décimaux (5 décimales gardées)'),
  lon: z.number().min(-180).max(180).describe('Longitude WGS 84 en degrés décimaux (5 décimales gardées)'),
  location_source: coded('location_source', 'Origine de la position'),
  gps_accuracy_m: z.number().min(0).nullable().describe('Précision GPS en mètres, null si inconnue'),
  species: coded('species', 'Espèce'),
  sex: coded('sex', 'Sexe ou âge'),
  breeding_index: z.number().int().min(0).max(9).describe(`Indice de reproduction (comportement observé). Codes : ${legend('breeding_index')}`),
  tag_status: coded('tag_status', 'Marquage alaire'),
  wing_tag_code: text(16, 'Code de la marque alaire, gardé seulement si tag_status = read'),
  ring_number: text(32, 'Numéro de bague, gardé seulement si tag_status = read'),
  melanistic: z.boolean().describe('Individu mélanique (plumage sombre)'),
  count: z.number().int().min(1).max(999).describe("Effectif observé (1 à 999)"),
  notes: z.string().max(2000).describe('Notes libres (2000 caractères au plus)'),
  nest_id: uuid('Identifiant du nid rattaché').nullable(),
};

export const NEST_FIELDS = {
  species: coded('species', 'Espèce'),
  season_year: z.number().int().min(1990).max(2100).describe('Saison (année)'),
  sheet_type: coded('sheet_type', 'Type de fiche'),
  nest_type: coded('nest_type', 'Type de nid'),
  status: coded('status', "Statut du nid (cycle de vie ; un observateur suit l'ordre du cycle, un coordinateur du secteur peut tout changer)"),
  local_code: text(32, 'Code local libre du responsable de secteur'),
  lat: z.number().min(-90).max(90).describe('Latitude WGS 84 en degrés décimaux'),
  lon: z.number().min(-180).max(180).describe('Longitude WGS 84 en degrés décimaux'),
  commune_insee: z.string().regex(/^[0-9][0-9AB][0-9]{3}$/).nullable().describe('Code INSEE de la commune (5 caractères, null pour effacer)'),
  lieu_dit: text(128, 'Lieu-dit'),
  pair_found_on: day('Date où le couple a été localisé'),
  nest_found_on: day('Date où le nid a été localisé'),
  first_visit_on: day('Date de première visite'),
  laying_estimated_on: day('Date de ponte estimée'),
  fledging_on: day("Date d'envol"),
  harvest_on: day('Date de moisson'),
  harvest_precision: coded('date_precision', 'Précision de la date de moisson'),
  brood_stage_first_visit: text(128, 'Stade de la nichée à la première visite, par exemple « 2 œufs et 3 jeunes de 10 à 15 j »'),
  drone_used: z.boolean().describe('Drone utilisé'),
  drone_flights: z.number().int().min(0).describe('Nombre de survols de drone'),
  eggs_count: count("Nombre d'œufs"),
  laying_code: coded('laying_code', 'Code de ponte').nullable(),
  eggs_unhatched: count('Œufs non éclos'),
  chicks_max: count('Nombre maximal de poussins'),
  chicks_dead_in_nest: count('Poussins morts au nid'),
  chicks_missing: count('Poussins disparus'),
  chicks_ringed: count('Poussins bagués'),
  fledged_before_harvest: count("Jeunes à l'envol avant moisson"),
  fledged_after_harvest: count("Jeunes à l'envol après moisson"),
  fledged_ringed: count("Jeunes bagués à l'envol"),
  dead_after_fledging: count("Jeunes morts après l'envol"),
  failure_cause: text(256, "Cause d'échec"),
  habitat: coded('habitat', "Milieu de nidification / culture d'accueil").nullable(),
  protection_method: coded('protection_method', 'Méthode de protection'),
  stakes: z.boolean().describe('Jalons posés'),
  protection_installed_on: day('Date de pose de la protection'),
  protection_removed_on: day('Date de dépose de la protection'),
  protection_moves: z.array(z.number().int().min(0)).max(6).describe('Distance en mètres de chaque déplacement successif du nid (6 au plus)'),
  male_identity: coded('adult_identity', 'Identité du mâle'),
  male_tag_code: text(16, 'Code de marque du mâle (aile gauche d’abord)'),
  male_ring: text(32, 'Numéro de bague du mâle'),
  male_melanistic: z.boolean().describe('Mâle mélanique'),
  female_identity: coded('adult_identity', 'Identité de la femelle'),
  female_tag_code: text(16, 'Code de marque de la femelle'),
  female_ring: text(32, 'Numéro de bague de la femelle'),
  female_melanistic: z.boolean().describe('Femelle mélanique'),
  farmer_agreement: coded('farmer_agreement', "Accord de l'agriculteur"),
  farmer_contacted_on: day("Date de contact de l'agriculteur"),
  farmer_contact: text(512, "Coordonnées de l'agriculteur (donnée personnelle : ne la saisissez que si nécessaire, jamais exportée)"),
  remarks: text(2000, 'Remarques'),
};

export const VISIT_FIELDS = {
  visited_at: instant('Date et heure de la visite'),
  eggs_seen: count("Œufs vus"),
  chicks_seen: count('Poussins vus'),
  notes: text(2000, 'Notes de visite'),
};

export const CHICK_FIELDS = {
  ring_number: text(32, 'Numéro de bague du poussin'),
  weight_g: z.number().int().min(1).nullable().describe('Poids en grammes, null si non mesuré'),
  sex: coded('chick_sex', 'Sexe du poussin'),
  wing_mm: z.number().int().min(1).nullable().describe("Aile pliée en millimètres (sert au calcul de l'âge), null si non mesurée"),
  ringed_on: day('Date de baguage'),
};

export const LABELS: Record<string, string> = {
  observed_at: "Date de l'observation",
  lat: 'Latitude',
  lon: 'Longitude',
  location_source: 'Origine de la position',
  gps_accuracy_m: 'Précision GPS (m)',
  species: 'Espèce',
  sex: 'Sexe / âge',
  breeding_index: 'Indice de reproduction',
  tag_status: 'Marquage',
  wing_tag_code: 'Marque alaire',
  ring_number: 'Bague',
  melanistic: 'Mélanique',
  count: 'Effectif',
  notes: 'Notes',
  nest_id: 'Nid rattaché',
  season_year: 'Saison',
  sheet_type: 'Type de fiche',
  nest_type: 'Type de nid',
  status: 'Statut',
  local_code: 'Code local',
  commune_insee: 'Commune (INSEE)',
  lieu_dit: 'Lieu-dit',
  pair_found_on: 'Couple localisé le',
  nest_found_on: 'Nid localisé le',
  first_visit_on: 'Première visite',
  laying_estimated_on: 'Ponte estimée',
  fledging_on: 'Envol',
  harvest_on: 'Moisson',
  harvest_precision: 'Précision de la moisson',
  brood_stage_first_visit: 'Stade à la première visite',
  drone_used: 'Drone',
  drone_flights: 'Survols de drone',
  eggs_count: 'Œufs',
  laying_code: 'Code de ponte',
  eggs_unhatched: 'Œufs non éclos',
  chicks_max: 'Poussins (max)',
  chicks_dead_in_nest: 'Morts au nid',
  chicks_missing: 'Disparus',
  chicks_ringed: 'Poussins bagués',
  fledged_before_harvest: 'Envol avant moisson',
  fledged_after_harvest: 'Envol après moisson',
  fledged_ringed: "Bagués à l'envol",
  dead_after_fledging: "Morts après l'envol",
  failure_cause: "Cause d'échec",
  habitat: 'Milieu',
  protection_method: 'Protection',
  stakes: 'Jalons',
  protection_installed_on: 'Protection posée le',
  protection_removed_on: 'Protection déposée le',
  protection_moves: 'Déplacements (m)',
  male_identity: 'Identité du mâle',
  male_tag_code: 'Marque du mâle',
  male_ring: 'Bague du mâle',
  male_melanistic: 'Mâle mélanique',
  female_identity: 'Identité de la femelle',
  female_tag_code: 'Marque de la femelle',
  female_ring: 'Bague de la femelle',
  female_melanistic: 'Femelle mélanique',
  farmer_agreement: "Accord de l'agriculteur",
  farmer_contacted_on: 'Agriculteur contacté le',
  farmer_contact: "Contact de l'agriculteur",
  remarks: 'Remarques',
  visited_at: 'Date de la visite',
  eggs_seen: 'Œufs vus',
  chicks_seen: 'Poussins vus',
  weight_g: 'Poids (g)',
  wing_mm: 'Aile pliée (mm)',
  ringed_on: 'Bagué le',
};

const CODED: Record<string, CodeList> = {
  species: 'species',
  sex: 'sex',
  breeding_index: 'breeding_index',
  tag_status: 'tag_status',
  location_source: 'location_source',
  status: 'status',
  sheet_type: 'sheet_type',
  nest_type: 'nest_type',
  harvest_precision: 'date_precision',
  laying_code: 'laying_code',
  habitat: 'habitat',
  protection_method: 'protection_method',
  male_identity: 'adult_identity',
  female_identity: 'adult_identity',
  farmer_agreement: 'farmer_agreement',
};

export function display(field: string, value: unknown, chick = false): string {
  if (value === null || value === undefined || value === '') return '(vide)';
  if (typeof value === 'boolean') return value ? 'oui' : 'non';
  if (Array.isArray(value)) return value.length === 0 ? '(aucun)' : value.join(', ');
  const list = chick && field === 'sex' ? 'chick_sex' : CODED[field];
  if (list) {
    const label = (CODES[list] as Record<string, string>)[String(value)];
    if (label) return `${String(value)} (${label})`;
  }
  return typeof value === 'object' ? JSON.stringify(value) : String(value);
}

export interface Change {
  field: string;
  label: string;
  before: unknown;
  after: unknown;
}

const same = (a: unknown, b: unknown) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);

export function diff(before: Record<string, unknown>, after: Record<string, unknown>, fields: string[]): Change[] {
  return fields.filter((f) => f in after && !same(before[f], after[f])).map((f) => ({ field: f, label: LABELS[f] ?? f, before: before[f] ?? null, after: after[f] ?? null }));
}

export function renderDiff(changes: Change[], chick = false): string {
  if (changes.length === 0) return 'Aucun changement : les valeurs demandées sont déjà enregistrées.';
  return changes.map((c) => `- ${c.label} : ${display(c.field, c.before, chick)} → ${display(c.field, c.after, chick)}`).join('\n');
}

export function renderRecord(record: Record<string, unknown>, fields: string[], chick = false): string {
  return fields
    .filter((f) => f in record)
    .map((f) => `- ${LABELS[f] ?? f} : ${display(f, record[f], chick)}`)
    .join('\n');
}
