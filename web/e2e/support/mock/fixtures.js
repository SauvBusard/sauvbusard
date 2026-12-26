import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export const TABLES = JSON.parse(readFileSync(join(__dirname, 'reference-tables.json'), 'utf8'));

export const PASSWORD = 'motdepasse-fictif';
export const TOTP = '123456';
export const BASE_NOW = Date.UTC(2026, 11, 21, 10, 0, 0);

export const uid = (kind, n) => `019b${kind.toString(16).padStart(4, '0')}-0000-7000-8000-${n.toString(16).padStart(12, '0')}`;
const K = { user: 1, obs: 2, nest: 3, visit: 4, chick: 5, photo: 6, report: 7, event: 8, sector: 9, view: 10 };

export function rng(seed) {
  let s = seed;
  return () => ((s = (s * 1664525 + 1013904223) % 4294967296) / 4294967296);
}

const iso = (ms) => new Date(ms).toISOString();
const day = (ms) => iso(ms).slice(0, 10);
const DAY = 86400000;

export const DEPARTEMENTS = [
  { code: '08', name: "Ardennes", region_code: '44', region_name: 'Grand Est' },
  { code: '10', name: "Aube", region_code: '44', region_name: 'Grand Est' },
  { code: '51', name: "Marne", region_code: '44', region_name: 'Grand Est' },
  { code: '52', name: "Haute-Marne", region_code: '44', region_name: 'Grand Est' },
  { code: '54', name: "Meurthe-et-Moselle", region_code: '44', region_name: 'Grand Est' },
  { code: '55', name: "Meuse", region_code: '44', region_name: 'Grand Est' },
  { code: '57', name: "Moselle", region_code: '44', region_name: 'Grand Est' },
  { code: '67', name: "Bas-Rhin", region_code: '44', region_name: 'Grand Est' },
  { code: '68', name: "Haut-Rhin", region_code: '44', region_name: 'Grand Est' },
  { code: '88', name: "Vosges", region_code: '44', region_name: 'Grand Est' },
  { code: '21', name: "Côte-d'Or", region_code: '27', region_name: 'Bourgogne-Franche-Comté' },
  { code: '25', name: "Doubs", region_code: '27', region_name: 'Bourgogne-Franche-Comté' },
  { code: '70', name: "Haute-Saône", region_code: '27', region_name: 'Bourgogne-Franche-Comté' },
  { code: '75', name: "Paris", region_code: '11', region_name: 'Île-de-France' },
  { code: '77', name: "Seine-et-Marne", region_code: '11', region_name: 'Île-de-France' },
  { code: '69', name: "Rhône", region_code: '84', region_name: 'Auvergne-Rhône-Alpes' },
];

export const SECTOR_NORD = uid(K.sector, 1);
export const SECTOR_CENTRE = uid(K.sector, 2);
export const SECTOR_SUD = uid(K.sector, 3);

const poly = (w, s, e, n) => ({
  type: 'Polygon',
  coordinates: [[[w, s], [(w + e) / 2 + 0.05, s - 0.03], [e, s], [e + 0.04, (s + n) / 2], [e, n], [w, n], [w - 0.03, (s + n) / 2], [w, s]]],
});

export const SECTORS = [
  { id: SECTOR_NORD, name: 'Woëvre', box: [5.2, 48.96, 5.95, 49.3], geometry: poly(5.2, 48.96, 5.95, 49.3) },
  { id: SECTOR_CENTRE, name: 'Toulois et Lorraine centrale', box: [5.1, 48.45, 6.6, 48.95], geometry: poly(5.1, 48.45, 6.6, 48.95) },
  { id: SECTOR_SUD, name: 'Vôge et plaine des Vosges', box: [5.5, 47.9, 6.8, 48.4], geometry: poly(5.5, 47.9, 6.8, 48.4) },
];

export const sectorOf = (lat, lon) =>
  SECTORS.find((s) => lon >= s.box[0] && lon <= s.box[2] && lat >= s.box[1] && lat <= s.box[3])?.id ?? null;

export const PLACES = [
  ['Verdun', '55545', '55', 49.16, 5.384],
  ['Étain', '55189', '55', 49.213, 5.636],
  ['Fresnes-en-Woëvre', '55197', '55', 49.118, 5.598],
  ['Commercy', '55122', '55', 48.762, 5.593],
  ['Saint-Mihiel', '55463', '55', 48.893, 5.545],
  ['Bar-le-Duc', '55029', '55', 48.772, 5.161],
  ['Toul', '54528', '54', 48.675, 5.892],
  ['Nancy', '54395', '54', 48.692, 6.184],
  ['Lunéville', '54329', '54', 48.592, 6.497],
  ['Pont-à-Mousson', '54431', '54', 48.905, 6.054],
  ['Épinal', '88160', '88', 48.172, 6.449],
  ['Neufchâteau', '88321', '88', 48.355, 5.695],
  ['Mirecourt', '88293', '88', 48.302, 6.13],
  ['Vittel', '88516', '88', 48.2, 5.948],
];

export const depOf = (lat, lon) => {
  let best = PLACES[0];
  let d = Infinity;
  for (const p of PLACES) {
    const x = (p[3] - lat) ** 2 + ((p[4] - lon) * Math.cos((lat * Math.PI) / 180)) ** 2;
    if (x < d) {
      d = x;
      best = p;
    }
  }
  return best[2];
};

export const LIEUX_DITS = ['Le Grand Chêne', 'Les Hautes Vignes', 'La Croix Blanche', 'Bois de Frémy', 'Plaine d’Aulnois', 'Les Fonds de Vaux', 'Champ du Prêtre', 'La Haie Verte', 'Les Hauts Prés', 'Le Pâtis', 'La Côte Rouge', 'Les Longs Champs'];

export const FAKE_FARMER_CONTACTS = [
  'M. Exemple 06 00 00 00 00',
  'Mme Modèle 03 00 00 00 01',
  'GAEC Test 03 00 00 00 02',
  'M. Fictif 06 00 00 00 03',
  'EARL Exemple 03 00 00 00 04 (gaec.test@example.test)',
  'Mme Factice 06 00 00 00 05',
  'M. Imaginaire 03 00 00 00 06',
  'SCEA Modèle 06 00 00 00 07',
  'M. Maquette 03 00 00 00 08',
  'Mme Bidon 06 00 00 00 09 (bidon@example.test)',
  'GAEC Fictif 03 00 00 00 10',
  'M. Prototype 06 00 00 00 11',
  'EARL Factice 03 00 00 00 12',
  'Mme Exemple 06 00 00 00 13',
];

const USER_DEFS = [
  ['alice', 'obs_alice', 'Alice Fictive', 'confirmed_observer', 'active', []],
  ['bruno', 'obs_bruno', 'Bruno Fictif', 'confirmed_observer', 'active', []],
  ['chloe', 'coord_chloe', 'Chloé Fictive', 'confirmed_observer', 'active', [SECTOR_NORD]],
  ['dan', 'admin_dan', 'Dan Fictif', 'admin', 'active', []],
  ['novice', 'obs_novice', null, 'confirmed_observer', 'active', []],
  ['louise', 'obs_louise', 'Louise Factice', 'confirmed_observer', 'active', []],
  ['marc', 'coord_marc', 'Marc Modèle', 'confirmed_observer', 'active', [SECTOR_SUD]],
  ['attente', 'obs_attente', 'Nina Exemple', 'observer', 'pending', []],
  ['attente2', 'obs_attente2', 'Yanis Imaginaire', 'observer', 'pending', []],
  ['attente_vieux', 'obs_attente_vieux', null, 'observer', 'pending', []],
  ['suspendu', 'obs_suspendu', 'Sam Suspendu', 'observer', 'suspended', []],
  ['inactif', 'obs_inactif', 'Ines Inactive', 'confirmed_observer', 'active', []],
  ['terrain', 'obs_terrain', 'Tess Terrain', 'observer', 'active', []],
  ['emma', 'gest_emma', 'Emma Fictive', 'data_manager', 'active', []],
];

const IDENTITY = {
  attente: ['Nina', 'Exemple', 'nina.exemple@example.test'],
  attente2: ['Yanis', 'Imaginaire', 'yanis.imaginaire@example.test'],
};

const PENDING_AGE = { attente: 2, attente2: 5, attente_vieux: 40 };

const NOTES = {
  attente: 'Bénévole de la LPO, je souhaite saisir mes observations de la plaine de Woëvre.',
  attente2: 'Ornithologue amateur, secteur de Toul. Recommandé par obs_alice.',
};

export function buildUsers() {
  const users = USER_DEFS.map(([key, pseudonym, display_name, role, status, sectors], i) => ({
    key,
    id: uid(K.user, i + 1),
    pseudonym,
    display_name,
    role,
    status,
    status_reason: status === 'suspended' ? 'Propos déplacés dans un commentaire' : null,
    registration_note: NOTES[key] ?? null,
    first_name: IDENTITY[key]?.[0] ?? null,
    last_name: IDENTITY[key]?.[1] ?? null,
    email: IDENTITY[key]?.[2] ?? null,
    resubmitted_at: null,
    locale: 'fr',
    created_at: iso(PENDING_AGE[key] ? BASE_NOW - PENDING_AGE[key] * DAY : Date.UTC(2026, 0, 10 + i, 9, 0)),
    status_changed_at: status === 'active' || status === 'suspended' ? iso(Date.UTC(2026, 0, 12 + i, 9, 0)) : null,
    last_seen_at: iso(key === 'inactif' ? Date.UTC(2025, 5, 2, 9, 0) : PENDING_AGE[key] ? BASE_NOW - PENDING_AGE[key] * DAY : BASE_NOW - (i + 1) * 3600000 * 5),
    last_sync_at: ['attente', 'attente2', 'attente_vieux', 'inactif'].includes(key) ? null : iso(BASE_NOW - (i + 2) * 3600000 * 9),
    totp_enabled: role === 'admin' || role === 'data_manager',
    recovery_codes_remaining: role === 'admin' || role === 'data_manager' ? 8 : 0,
    coordinator_sector_ids: sectors,
    deletion_due_at: null,
    accepted_privacy_policy_version: '2026-12-01',
    accepted_terms_version: '2026-12-21',
    password: PASSWORD,
    blocked: [],
    endorsements: [],
  }));
  return users;
}

const SPECIES_WEIGHTS = [['pygargus', 55], ['cyaneus', 25], ['aeruginosus', 12], ['macrourus', 3], ['unknown', 5]];
const pickWeighted = (r, list) => {
  const total = list.reduce((s, [, w]) => s + w, 0);
  let x = r() * total;
  for (const [v, w] of list) if ((x -= w) < 0) return v;
  return list[0][0];
};
const pick = (r, a) => a[Math.floor(r() * a.length)];

const SEXES = ['male', 'female', 'pair', 'female', 'male', 'immature', 'unknown'];
const STATUS_CYCLE = ['protected', 'located', 'suspected', 'fledged', 'protected', 'marked', 'failed_protected', 'protected', 'fledged_cleared', 'located', 'failed', 'protected', 'marked', 'fledged', 'suspected', 'protected'];
const PATHS = {
  suspected: ['suspected'],
  located: ['suspected', 'located'],
  marked: ['suspected', 'located', 'marked'],
  protected: ['suspected', 'located', 'marked', 'protected'],
  fledged: ['suspected', 'located', 'marked', 'protected', 'fledged'],
  fledged_cleared: ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared'],
  failed_protected: ['suspected', 'located', 'marked', 'protected', 'failed_protected'],
  failed: ['suspected', 'failed'],
};

export function chickAgeDays(species, wing) {
  const col = { pygargus: 'pygargus', cyaneus: 'cyaneus', aeruginosus: 'aeruginosus' }[species];
  if (!col || wing == null) return null;
  let best = null;
  for (const row of TABLES.wing_age_table) {
    const d = Math.abs(row[col] - wing);
    if (!best || d < best[0]) best = [d, row.age_days];
  }
  return best && best[0] <= 10 ? best[1] : null;
}

export const nationalCode = (nest) => {
  const meta = TABLES.species.find((s) => s.code === nest.species);
  if (!meta?.national_code || !nest.commune_insee) return null;
  return `${String(nest.season_year).slice(2)}${meta.national_code}${nest.commune_insee}${String.fromCharCode(65 + (nest._n % 6))}`;
};

export function buildData(users, opts = {}) {
  const r = rng(20260621);
  const byKey = Object.fromEntries(users.map((u) => [u.key, u]));
  const observers = ['alice', 'alice', 'bruno', 'bruno', 'chloe', 'novice', 'louise', 'louise', 'marc', 'dan'].map((k) => byKey[k]);
  const placeAt = (place) => {
    const lat = place[3] + (r() - 0.5) * 0.14;
    const lon = place[4] + (r() - 0.5) * 0.2;
    return [Number(lat.toFixed(5)), Number(lon.toFixed(5))];
  };
  const photos = [];
  let photoN = 0;
  const makePhoto = (parent, author, createdAt) => {
    photoN += 1;
    const [w, h] = r() < 0.2 ? [1536, 2048] : [2048, 1365];
    const p = {
      id: uid(K.photo, photoN),
      observation_id: parent.type === 'observation' ? parent.id : null,
      nest_id: parent.type === 'nest' ? parent.id : null,
      author_id: author.id,
      width: w,
      height: h,
      bytes: 380000 + Math.floor(r() * 900000),
      created_at: createdAt,
      under_review: false,
      deleted_at: null,
      _hue: Math.floor(r() * 360),
    };
    photos.push(p);
    return p;
  };

  const observations = [];
  if (!opts.empty) {
    const N = 150;
    for (let i = 0; i < N; i++) {
      const year = i < 108 ? 2026 : 2025;
      const author = i === 0 ? byKey.alice : i === 1 ? byKey.bruno : pick(r, observers);
      const place = i === 1 ? PLACES[1] : i === 0 ? PLACES[0] : pick(r, PLACES);
      let [lat, lon] = placeAt(place);
      if (i === 1) [lat, lon] = [49.2, 5.61];
      if (i > 1 && r() < 0.12) [lat, lon] = [48.2 + r() * 1.05, 5.3 + r() * 1.3];
      const species = i < 2 ? 'pygargus' : pickWeighted(r, SPECIES_WEIGHTS);
      const bi = i === 0 ? 1 : i === 1 ? 6 : pick(r, [0, 0, 1, 1, 2, 3, 4, 5, 6, 7]);
      const dayOfYear = i === 0 ? Date.UTC(year, 5, 14, 9, 32) : Date.UTC(year, 2, 25) + Math.floor(r() * 150) * DAY + Math.floor(5 + r() * 15) * 3600000;
      const sector = sectorOf(lat, lon);
      const dep = depOf(lat, lon);
      const tagRead = r() < 0.12;
      const o = {
        id: i === 0 ? uid(K.obs, 1001) : i === 1 ? uid(K.obs, 1002) : uid(K.obs, 2000 + i),
        created_at: iso(dayOfYear + 1800000),
        updated_at: iso(dayOfYear + 1800000 + Math.floor(r() * 3) * 3600000),
        deleted_at: null,
        observed_at: iso(dayOfYear),
        lat,
        lon,
        location_source: r() < 0.6 ? 'gps' : 'map',
        gps_accuracy_m: r() < 0.6 ? Math.round(3 + r() * 20) : null,
        species,
        sex: pick(r, SEXES),
        breeding_index: bi,
        tag_status: tagRead ? 'read' : r() < 0.1 ? 'unread' : 'no',
        wing_tag_code: tagRead ? `R${10 + Math.floor(r() * 30)}` : null,
        ring_number: null,
        melanistic: species === 'pygargus' && r() < 0.06,
        count: 1 + Math.floor(r() * (r() < 0.8 ? 2 : 5)),
        notes: ['', '', 'Chasse au-dessus d’un champ de blé.', `Observé près de ${place[0]}, vol bas sur la plaine.`, 'Mâle porte une proie, direction du nid probable au nord.', 'Femelle posée sur un piquet pendant 10 minutes.'][Math.floor(r() * 6)],
        nest_id: null,
        author_id: author.id,
        under_review: false,
        sensitive: bi >= 5,
        region_code: '44',
        departement_code: dep,
        sector_id: sector,
        votes_up: Math.floor(r() * 6),
        votes_down: r() < 0.15 ? 1 : 0,
        score: Number((0.2 + r() * 0.7).toFixed(2)),
        possible_duplicate_ids: [],
        _commune: place[0],
      };
      if (i === 0) o.notes = 'Mâle chassant au-dessus d’une parcelle de blé près de Verdun.';
      observations.push(o);
      const nPhotos = i === 0 ? 2 : r() < 0.3 ? 1 + Math.floor(r() * 3) : 0;
      for (let k = 0; k < nPhotos; k++) makePhoto({ type: 'observation', id: o.id }, author, o.created_at);
    }
  }

  const nests = [];
  const visits = [];
  const chicks = [];
  const events = [];
  let visitN = 0;
  let chickN = 0;
  if (!opts.empty) {
    const NN = 40;
    for (let i = 0; i < NN; i++) {
      const year = i < 33 ? 2026 : 2025;
      const status = i === 0 || i === 1 ? 'protected' : i >= 33 ? pick(r, ['fledged_cleared', 'failed', 'fledged_cleared', 'failed_protected']) : STATUS_CYCLE[(i - 2) % STATUS_CYCLE.length];
      const author = i === 0 ? byKey.bruno : i === 1 ? byKey.chloe : pick(r, [byKey.alice, byKey.bruno, byKey.chloe, byKey.marc, byKey.louise, byKey.chloe]);
      const place = i === 0 ? PLACES[1] : i === 1 ? PLACES[0] : pick(r, PLACES);
      let [lat, lon] = placeAt(place);
      if (i === 0) [lat, lon] = [49.2, 5.61];
      if (i === 1) [lat, lon] = [49.14, 5.45];
      const species = i < 2 ? 'pygargus' : pickWeighted(r, [['pygargus', 70], ['cyaneus', 25], ['aeruginosus', 5]]);
      const found = Date.UTC(year, 4, 5) + Math.floor(r() * 50) * DAY;
      const stepDays = 4 + Math.floor(r() * 4);
      const path = PATHS[status];
      const after = ['protected', 'fledged', 'fledged_cleared', 'failed_protected'].includes(status);
      const fledgedStatus = status === 'fledged' || status === 'fledged_cleared';
      const hasContact = i < 14;
      const eggs = path.length > 1 ? 3 + Math.floor(r() * 4) : null;
      const chicksMax = after ? Math.max(1, eggs - Math.floor(r() * 2)) : null;
      const fb = fledgedStatus ? Math.max(1, chicksMax - Math.floor(r() * 2)) : null;
      const fa = fledgedStatus && r() < 0.4 ? 1 : null;
      const n = {
        _n: i,
        id: i === 0 ? uid(K.nest, 1) : i === 1 ? uid(K.nest, 2) : uid(K.nest, 100 + i),
        created_at: iso(found + 3600000 * 10),
        updated_at: iso(found + stepDays * path.length * DAY),
        deleted_at: null,
        species,
        season_year: year,
        sheet_type: path.length > 1 ? 'NID' : 'CPL',
        nest_type: 'birth',
        status,
        local_code: i % 3 === 0 ? `L${year - 2000}-${String(i + 1).padStart(2, '0')}` : null,
        lat,
        lon,
        commune_insee: place[1],
        lieu_dit: pick(r, LIEUX_DITS),
        pair_found_on: day(found - 4 * DAY),
        nest_found_on: day(found),
        first_visit_on: day(found),
        laying_estimated_on: path.length > 1 ? day(found - 14 * DAY) : null,
        fledging_on: fledgedStatus ? day(found + 34 * DAY) : null,
        harvest_on: after ? day(Date.UTC(year, 6, 6 + Math.floor(r() * 6))) : null,
        harvest_precision: 'exact',
        brood_stage_first_visit: path.length > 1 ? pick(r, ['oeufs', 'poussins duveteux', 'poussins plumés']) : null,
        drone_used: r() < 0.25,
        drone_flights: 0,
        eggs_count: eggs,
        laying_code: eggs ? pick(r, ['OBS', 'DED']) : null,
        eggs_unhatched: after ? Math.floor(r() * 2) : null,
        chicks_max: chicksMax,
        chicks_dead_in_nest: after && r() < 0.25 ? 1 : null,
        chicks_missing: null,
        chicks_ringed: fledgedStatus ? fb : null,
        fledged_before_harvest: fb,
        fledged_after_harvest: fa,
        fledged_ringed: fledgedStatus ? fb : null,
        dead_after_fledging: null,
        failure_cause: status === 'failed' || status === 'failed_protected' ? pick(r, ['Prédation (renard)', 'Moisson avant l’intervention', 'Abandon après dérangement']) : null,
        habitat: pick(r, ['BLE', 'ORH', 'COL', 'LUZ', 'ORP', 'JAC']),
        protection_method: after ? pick(r, ['CGT', 'CAG', 'JAL', 'CEL', 'DEG']) : 'NON',
        stakes: after || status === 'marked',
        protection_installed_on: after ? day(found + 7 * DAY) : null,
        protection_removed_on: status === 'fledged_cleared' ? day(found + 40 * DAY) : null,
        protection_moves: [],
        male_identity: pick(r, ['unknown', 'tagged_read', 'not_tagged', 'ringed']),
        male_tag_code: null,
        male_ring: null,
        male_melanistic: false,
        female_identity: pick(r, ['unknown', 'tagged_read', 'not_ringed']),
        female_tag_code: null,
        female_ring: null,
        female_melanistic: false,
        farmer_agreement: hasContact ? pick(r, ['yes', 'yes', 'pending']) : pick(r, ['no', 'pending', 'yes']),
        farmer_contacted_on: hasContact ? day(found + DAY) : null,
        farmer_contact: hasContact ? FAKE_FARMER_CONTACTS[i % FAKE_FARMER_CONTACTS.length] : null,
        remarks: r() < 0.4 ? 'Parcelle en bordure de chemin, accès par le sud.' : null,
        author_id: author.id,
        under_review: false,
        region_code: '44',
        departement_code: depOf(lat, lon),
        sector_id: sectorOf(lat, lon),
        protection_moves_total_m: 0,
        _place: place[0],
      };
      n.national_code = nationalCode(n);
      n.fledged_total = fledgedStatus ? (fb ?? 0) + (fa ?? 0) : null;
      nests.push(n);

      n._history = path.map((to, k) => ({
        id: uid(K.event, 5000 + i * 10 + k),
        from_status: k === 0 ? null : path[k - 1],
        to_status: to,
        changed_at: iso(k === 0 ? found - 4 * DAY : found + (k - 1) * stepDays * DAY),
        actor_pseudonym: author.pseudonym,
        note: k === 0 ? null : to === 'failed' ? 'Constat de l’échec lors de la visite' : null,
      }));

      const nVisits = path.length > 1 ? 2 + Math.floor(r() * 4) : 1;
      for (let v = 0; v < nVisits; v++) {
        visitN += 1;
        const at = found + v * 6 * DAY + 3600000 * 11;
        visits.push({
          id: uid(K.visit, visitN),
          nest_id: n.id,
          created_at: iso(at),
          updated_at: iso(at),
          deleted_at: null,
          visited_at: iso(at),
          eggs_seen: v < 3 ? eggs : null,
          chicks_seen: v >= 2 ? Math.min(chicksMax ?? 0, v) : 0,
          notes: v === 0 ? 'Première visite, nid découvert au guidage de la femelle.' : null,
          author_id: author.id,
        });
      }
      if (after && status !== 'failed_protected') {
        const nChicks = Math.min(chicksMax ?? 2, 4);
        for (let c = 0; c < nChicks; c++) {
          chickN += 1;
          const wing = 84 + Math.floor(r() * 40);
          const ringed = found + 24 * DAY;
          chicks.push({
            id: uid(K.chick, chickN),
            nest_id: n.id,
            created_at: iso(ringed),
            updated_at: iso(ringed),
            deleted_at: null,
            ring_number: `FRP-${String(100 + chickN).padStart(4, '0')}`,
            weight_g: 260 + Math.floor(r() * 120),
            sex: pick(r, ['?', 'male_probable', 'female_probable', 'male', 'female']),
            wing_mm: wing,
            ringed_on: day(ringed),
            author_id: author.id,
          });
        }
      }
      if (r() < 0.4 || i < 2) {
        const np = i < 2 ? 2 : 1 + Math.floor(r() * 2);
        for (let k = 0; k < np; k++) makePhoto({ type: 'nest', id: n.id }, author, n.created_at);
      }
    }
    for (const o of observations) {
      if (o.breeding_index >= 6 && r() < 0.35) {
        const near = nests.find((n) => n.season_year === Number(o.observed_at.slice(0, 4)) && Math.abs(n.lat - o.lat) < 0.15);
        if (near) o.nest_id = near.id;
      }
    }
  }

  const sectors = SECTORS.map((s) => ({ ...s }));
  const sensiblePhotoCount = photos.length;

  const trash = [];
  if (!opts.empty) {
    const mark = (rec, ms, type) => {
      rec.deleted_at = iso(ms);
      trash.push({ type, rec });
    };
    const alice = byKey.alice;
    const aliceObs = observations.filter((o) => o.author_id === alice.id && o.id !== uid(K.obs, 1001)).slice(0, 3);
    aliceObs.forEach((o, i) => mark(o, BASE_NOW - (i + 1) * 5 * DAY, 'observation'));
    const bruno = observations.filter((o) => o.author_id === byKey.bruno.id && o.id !== uid(K.obs, 1002)).slice(0, 2);
    bruno.forEach((o, i) => mark(o, BASE_NOW - (i + 3) * 9 * DAY, 'observation'));
    mark(nests[nests.length - 1], BASE_NOW - 12 * DAY, 'nest');
    mark(visits[visits.length - 1], BASE_NOW - 2 * DAY, 'nest_visit');
    mark(photos[photos.length - 1], BASE_NOW - 30 * DAY, 'photo');
    mark(photos[photos.length - 2], BASE_NOW - 70 * DAY, 'photo');
  }

  return { observations, nests, visits, chicks, photos, sectors, trash, byKey, sensiblePhotoCount, K };
}

export function buildReports(users, data) {
  const byKey = Object.fromEntries(users.map((u) => [u.key, u]));
  if (!data.observations.length) return [];
  const obs = data.observations.filter((o) => o.author_id === byKey.louise.id).slice(0, 2);
  const photo = data.photos.find((p) => p.observation_id);
  const out = [];
  let n = 0;
  const add = (target_type, target_id, reporter, reason, comment, ago, status = 'open') => {
    n += 1;
    out.push({ id: uid(K.report, n), target_type, target_id, reporter_id: reporter.id, reason, comment, status, created_at: iso(BASE_NOW - ago * 3600000), resolved_at: status === 'open' ? null : iso(BASE_NOW - 3600000), resolve: null });
  };
  if (obs[0]) {
    add('observation', obs[0].id, byKey.alice, 'false_data', 'L’espèce annoncée est incohérente avec la photo.', 30);
    add('observation', obs[0].id, byKey.bruno, 'false_data', null, 12);
  }
  if (obs[1]) add('observation', obs[1].id, byKey.alice, 'personal_data', 'Une plaque d’immatriculation est visible sur la photo.', 6);
  if (photo) add('photo', photo.id, byKey.novice, 'inappropriate', 'Image sans rapport avec les busards.', 70);
  add('user', byKey.suspendu.id, byKey.chloe, 'harassment', 'Commentaires insultants envers un autre observateur.', 200, 'actioned');
  return out;
}

export function buildViews(users) {
  const alice = users.find((u) => u.key === 'alice');
  const chloe = users.find((u) => u.key === 'chloe');
  const mk = (n, user, kind, name, state, pinned) => ({ id: uid(K.view, n), user_id: user.id, kind, name, state, pinned, created_at: iso(BASE_NOW - 30 * DAY), updated_at: iso(BASE_NOW - 30 * DAY) });
  return [
    mk(1, alice, 'observations', 'Mes marques', 'marquage=read&tri=-observed_at&mes=1', true),
    mk(2, alice, 'nests', 'Nids protégés de la saison', 'statut=protected&annee=2026', false),
    mk(3, alice, 'map', 'Carte Woëvre', 'esp=pygargus', false),
    mk(4, chloe, 'nests', 'Secteur Woëvre à protéger', 'statut=located%2Cmarked', true),
  ];
}

export function buildEvents(users, data) {
  const byKey = Object.fromEntries(users.map((u) => [u.key, u]));
  const dan = byKey.dan;
  const out = [];
  let n = 0;
  const add = (action, target_type, target_id, detail, hoursAgo, actor = dan) => {
    n += 1;
    out.push({ id: uid(K.event, n), actor_id: actor.id, actor_pseudonym: actor.pseudonym, action, target_type, target_id, detail, at: iso(BASE_NOW - hoursAgo * 3600000) });
  };
  add('user_approved', 'user', byKey.alice.id, { reason: null, pseudonym: 'obs_alice' }, 24 * 60);
  add('user_approved', 'user', byKey.bruno.id, { reason: null, pseudonym: 'obs_bruno' }, 24 * 59);
  add('role_changed', 'user', byKey.chloe.id, { role: 'confirmed_observer', previous_role: 'observer', sector_ids: [SECTOR_NORD], pseudonym: 'coord_chloe' }, 24 * 50);
  add('role_changed', 'user', byKey.marc.id, { role: 'confirmed_observer', previous_role: 'observer', sector_ids: [SECTOR_SUD], pseudonym: 'coord_marc' }, 24 * 49);
  add('sector_created', 'sector', SECTOR_NORD, { name: 'Woëvre' }, 24 * 70);
  add('sector_updated', 'sector', SECTOR_CENTRE, { name: 'Toulois et Lorraine centrale' }, 24 * 40);
  add('user_suspended', 'user', byKey.suspendu.id, { reason: 'Propos déplacés dans un commentaire', pseudonym: 'obs_suspendu' }, 24 * 20);
  add('reset_code_issued', 'user', byKey.louise.id, {}, 24 * 15);
  add('report_actioned', 'user', byKey.suspendu.id, { decision: 'suspend', reason: 'harassment' }, 24 * 20, dan);
  add('report_dismissed', 'observation', data.observations[5]?.id ?? uid(K.obs, 1), { decision: 'dismiss', reason: 'false_data' }, 24 * 9);
  data.trash.slice(0, 6).forEach((t, i) => add('content_deleted', t.type, t.rec.id, { author_id: t.rec.author_id }, 24 * (3 + i)));
  add('content_restored', 'observation', data.observations[3]?.id ?? uid(K.obs, 3), { author_id: data.observations[3]?.author_id ?? null }, 30);
  add('content_purged', 'photo', uid(K.photo, 900), { author_id: byKey.novice.id }, 24 * 11);
  add('mfa_reset', 'user', byKey.attente.id, {}, 24 * 8);
  add('user_deleted', 'user', uid(K.user, 800), { mode: 'anonymise', pseudonym: 'obs_ancien' }, 24 * 33);
  add('user_rejected', 'user', uid(K.user, 801), { reason: 'Doublon', pseudonym: 'obs_doublon' }, 24 * 25);
  add('user_reactivated', 'user', byKey.inactif.id, { reason: 'Retour de congé', pseudonym: 'obs_inactif' }, 24 * 17);
  return out;
}

export function buildAudit(users, data) {
  const byKey = Object.fromEntries(users.map((u) => [u.key, u]));
  const out = [];
  const add = (actor, entity_type, entity_id, d) => out.push({ actor_id: actor.id, actor_pseudonym: actor.pseudonym, entity_type, entity_id, day: day(BASE_NOW - d * DAY), first_at: iso(BASE_NOW - d * DAY + 3600000 * 8) });
  add(byKey.chloe, 'export', 'nests.csv:2026:SECTOR_NORD', 3);
  add(byKey.dan, 'export', 'observations.csv:2026', 5);
  add(byKey.alice, 'export', 'snapshot:observations.csv', 2);
  add(byKey.alice, 'export', 'snapshot:nests.csv', 2);
  return out;
}
