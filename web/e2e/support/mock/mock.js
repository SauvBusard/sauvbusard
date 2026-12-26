import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import zlib from 'node:zlib';
import {
  BASE_NOW, DEPARTEMENTS, FAKE_FARMER_CONTACTS, PASSWORD, PLACES, SECTORS, TABLES, TOTP,
  depOf, buildAudit, buildData, buildEvents, buildReports, buildUsers, buildViews, chickAgeDays, nationalCode, sectorOf, uid,
} from './fixtures.js';
import { accessTokenOf, isSnapshotUrl, snapshotHandler, tokenRoutes } from './snapshot.js';
import { adminCard, approvalError, cardFilter, cardsBytes, cardsToReview, membershipCardRoutes, meCard, onApproved, referenceCard, registeredCard, seedMembershipCards } from './membershipCard.js';

export { PASSWORD, TOTP, FAKE_FARMER_CONTACTS };

const ROLE_USER = { admin: 'dan', data_manager: 'emma', confirmed_observer: 'alice', observer: 'terrain' };
const GRADES = ['observer', 'confirmed_observer', 'data_manager', 'admin'];

export function buildState(opts = {}) {
  const users = buildUsers();
  seedMembershipCards(users);
  const data = buildData(users, opts);
  const state = {
    users,
    ...data,
    reports: buildReports(users, data),
    views: opts.empty ? [] : buildViews(users),
    events: opts.empty ? [] : buildEvents(users, data),
    audit: opts.empty ? [] : buildAudit(users, data),
    votes: {},
    uploads: {},
    videos: [],
    consents: [],
    securityEvents: {},
    clock: 0,
    seq: 100000,
    territory: ['54', '55', '88'],
    adminNotifications: [],
    notificationCooldown: false,
  };
  return state;
}

const idsOf = (state) => ({
  obsPublic: uid(2, 1001),
  obsSensible: uid(2, 1002),
  nestBruno: uid(3, 1),
  nestNord2: uid(3, 2),
  sectors: Object.fromEntries(SECTORS.map((s, i) => [['nord', 'centre', 'sud'][i], s.id])),
  users: Object.fromEntries(state.users.map((u) => [u.key, u.id])),
});

const fixtureState = buildState();
export const fixtures = {
  ids: idsOf(fixtureState),
  users: fixtureState.users,
  observations: fixtureState.observations,
  nests: fixtureState.nests,
  photos: fixtureState.photos,
  sectors: SECTORS,
  farmerContacts: [...new Set(fixtureState.nests.map((n) => n.farmer_contact).filter(Boolean))],
  password: PASSWORD,
  totp: TOTP,
  sensitiveObservationIds: fixtureState.observations.filter((o) => o.sensitive).map((o) => o.id),
  reference: TABLES,
};

const problemTitle = {
  notification_duplicate: 'Message déjà envoyé', rate_limited: 'Trop de requêtes',
  outside_territory: 'Hors du territoire suivi', unauthorized: 'Authentification requise', field_day_exists: 'Journée déjà saisie', forbidden: 'Accès refusé', not_found: 'Introuvable', stale: 'Version périmée', validation: 'Données invalides',
  invalid_credentials: 'Identifiants invalides', refresh_invalid: 'Session expirée', mfa_invalid: 'Code invalide', internal: 'Erreur interne',
  account_suspended: 'Compte suspendu', account_rejected: 'Compte refusé', account_pending: 'Compte en attente', account_suspended: 'Compte suspendu', token_limit_reached: 'Limite de jetons atteinte', pseudonym_taken: 'Pseudonyme déjà pris', email_taken: 'Adresse e-mail déjà utilisée', invalid_transition: 'Transition interdite',
  media_limit_reached: 'Nombre maximal de médias atteint', photo_quota_exceeded: 'Quota de photos atteint', recovery_invalid: 'Code de récupération invalide',
};

const crcTable = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c;
  }
  return t;
})();
const crc32 = (buf) => {
  let c = -1;
  for (const b of buf) c = crcTable[(c ^ b) & 255] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
};
const chunk = (type, data) => {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
};

const hsl = (h, s, l) => {
  const a = s * Math.min(l, 1 - l);
  const f = (n) => {
    const k = (n + h / 30) % 12;
    return Math.round(255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1))));
  };
  return [f(0), f(8), f(4)];
};

const pngCache = new Map();
export function placeholderImage(hue, w, h) {
  const key = `${hue}:${w}x${h}`;
  if (pngCache.has(key)) return pngCache.get(key);
  const sky = hsl(hue, 0.35, 0.72);
  const field = hsl((hue + 40) % 360, 0.4, 0.38);
  const bird = hsl((hue + 200) % 360, 0.3, 0.18);
  const raw = Buffer.alloc((w * 3 + 1) * h);
  const bx = Math.floor(w * 0.58);
  const by = Math.floor(h * 0.32);
  for (let y = 0; y < h; y++) {
    const row = y * (w * 3 + 1);
    raw[row] = 0;
    for (let x = 0; x < w; x++) {
      const horizon = y > h * 0.62 + Math.sin(x / (w / 9)) * h * 0.03;
      const wing = Math.abs(y - by + Math.abs(x - bx) * 0.35) < h * 0.025 && Math.abs(x - bx) < w * 0.12;
      const c = wing ? bird : horizon ? field : sky;
      const fade = horizon ? 1 : 1 - (y / h) * 0.25;
      raw[row + 1 + x * 3] = Math.round(c[0] * fade);
      raw[row + 2 + x * 3] = Math.round(c[1] * fade);
      raw[row + 3 + x * 3] = Math.round(c[2] * fade);
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  const png = Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 6 })), chunk('IEND', Buffer.alloc(0))]);
  pngCache.set(key, png);
  return png;
}

function parseMultipart(buf, contentType) {
  const m = /boundary=(?:"([^"]+)"|([^;]+))/i.exec(contentType ?? '');
  const fields = {};
  const files = {};
  if (!m || !buf) return { fields, files };
  const boundary = Buffer.from(`--${m[1] ?? m[2]}`);
  let pos = buf.indexOf(boundary);
  while (pos !== -1) {
    const next = buf.indexOf(boundary, pos + boundary.length);
    if (next === -1) break;
    const part = buf.subarray(pos + boundary.length + 2, next - 2);
    const headEnd = part.indexOf('\r\n\r\n');
    if (headEnd !== -1) {
      const head = part.subarray(0, headEnd).toString('utf8');
      const body = part.subarray(headEnd + 4);
      const name = /name="([^"]+)"/.exec(head)?.[1];
      if (name) {
        if (/filename=/.test(head)) files[name] = body;
        else fields[name] = body.toString('utf8');
      }
    }
    pos = next;
  }
  return { fields, files };
}

function jpegSize(buf) {
  if (!buf || buf[0] !== 0xff || buf[1] !== 0xd8) return null;
  let i = 2;
  while (i + 9 < buf.length) {
    if (buf[i] !== 0xff) {
      i += 1;
      continue;
    }
    const marker = buf[i + 1];
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) return { height: buf.readUInt16BE(i + 5), width: buf.readUInt16BE(i + 7) };
    i += 2 + buf.readUInt16BE(i + 2);
  }
  return null;
}

const csvEscape = (v) => {
  if (v === null || v === undefined) return '';
  const t = String(v);
  return /[",\r\n]/.test(t) ? `"${t.replace(/"/g, '""')}"` : t;
};

const iso = (ms) => new Date(ms).toISOString();
const cmp = (a, b) => (a === b ? 0 : a === null || a === undefined ? 1 : b === null || b === undefined ? -1 : a < b ? -1 : 1);

export async function installMock(page, { role = 'admin', mfa = true, state, as, loggedIn = true, rules = [], empty = false, blockExternal = true, quiet = false } = {}) {
  state ??= buildState({ empty });
  const calls = [];
  const unhandled = new Set();
  const external = new Set();
  let current = loggedIn ? state.users.find((u) => (as ? u.pseudonym === as || u.key === as : u.key === ROLE_USER[role])) ?? null : null;

  const now = () => new Date(BASE_NOW + ++state.clock * 1000).toISOString();
  const newId = (kind) => uid(kind, ++state.seq);

  const byId = (id) => state.users.find((u) => u.id === id);
  const authorName = (v, authorId) => {
    const a = byId(authorId);
    if (!a) return { author_pseudonym: null, author_hidden: false };
    if (v && v.blocked.includes(a.id)) return { author_pseudonym: null, author_hidden: true };
    return { author_pseudonym: a.pseudonym, author_hidden: false };
  };
  const isAdmin = (v) => v?.role === 'admin';
  const gradeOk = (v, g) => !!v && GRADES.indexOf(v.role) >= GRADES.indexOf(g);
  const isManager = (v) => isAdmin(v) || (v?.role === 'data_manager' && v.totp_enabled && v.mfaSession !== false);
  const coordinates = (v, rec) => !!v && v.role !== 'observer' && rec.sector_id && v.coordinator_sector_ids.includes(rec.sector_id);
  const canEdit = (v, rec) => !!v && (isManager(v) || rec.author_id === v.id || coordinates(v, rec));
  const canSeeContact = canEdit;
  const photosOf = (type, id) => state.photos.filter((p) => !p.deleted_at && (type === 'observation' ? p.observation_id === id : p.nest_id === id));
  const photoJson = (p) => ({
    id: p.id, observation_id: p.observation_id, nest_id: p.nest_id, author_id: p.author_id, width: p.width, height: p.height, bytes: p.bytes, created_at: p.created_at,
    url_thumb: `/api/v1/photos/${p.id}?size=thumb`, url_full: `/api/v1/photos/${p.id}`, under_review: p.under_review,
  });
  const videosOf = (type, id) => state.videos.filter((v) => !v.deleted_at && v.status === 'ready' && (type === 'observation' ? v.observation_id === id : v.nest_id === id));
  const videoJson = (v) => ({
    id: v.id, observation_id: v.observation_id, nest_id: v.nest_id, author_id: v.author_id, status: v.status, bytes: v.bytes, received_bytes: v.received_bytes,
    width: v.width, height: v.height, rotation: v.rotation, duration_ms: v.duration_ms, frame_rate: v.frame_rate, codec: v.codec, poster_width: v.poster_width,
    poster_height: v.poster_height, created_at: v.created_at, ready_at: v.ready_at, url_poster_thumb: `/api/v1/videos/${v.id}/poster?size=thumb`, url_poster: `/api/v1/videos/${v.id}/poster`,
    content_url: v.status === 'ready' ? `/api/v1/videos/${v.id}/content?exp=4102444800&u=${current?.id}&sig=qa` : null,
    content_url_expires_at: v.status === 'ready' ? '2100-01-01T00:00:00.000Z' : null, under_review: false,
  });
  const probeVideo = (buf) => {
    const dir = mkdtempSync(join(tmpdir(), 'sb-mock-video-'));
    try {
      const file = join(dir, 'clip.mp4');
      writeFileSync(file, buf);
      const info = JSON.parse(execFileSync('ffprobe', ['-v', 'error', '-print_format', 'json', '-show_streams', '-show_format', file], { encoding: 'utf8' }));
      const avcC = buf.indexOf('avcC');
      const codec = avcC === -1 ? null : `avc1.${[...buf.subarray(avcC + 5, avcC + 8)].map((b) => b.toString(16).padStart(2, '0')).join('')}`;
      const video = info.streams.find((x) => x.codec_type === 'video');
      const [n, d] = (video?.avg_frame_rate ?? '0/1').split('/').map(Number);
      return { streams: info.streams.map((x) => x.codec_type), codec, width: video?.width ?? null, height: video?.height ?? null, duration_ms: Math.round(Number(info.format.duration) * 1000), frame_rate: d ? n / d : 0 };
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  };
  const strip = (rec) => Object.fromEntries(Object.entries(rec).filter(([k]) => !k.startsWith('_') && k !== 'deleted_at_internal'));

  const meOf = (u) => {
    const admin = u.role === 'admin';
    return {
      id: u.id, pseudonym: u.pseudonym, display_name: u.display_name, first_name: u.first_name ?? null, last_name: u.last_name ?? null, email: u.email ?? null,
      role: u.role, status: u.status, status_reason: u.status_reason, locale: u.locale, created_at: u.created_at,
      coordinator_sector_ids: u.coordinator_sector_ids, accepted_privacy_policy_version: u.accepted_privacy_policy_version, consent_required: u.accepted_privacy_policy_version !== '2026-12-01',
      totp_enabled: u.totp_enabled, mfa_session: u.totp_enabled && u.mfaSession !== false, recovery_codes_remaining: u.recovery_codes_remaining, deletion_due_at: u.deletion_due_at,
      pending_approvals: admin ? state.users.filter((x) => x.status === 'pending').length : null,
      open_reports: admin ? openReportGroups().length : null,
      accepted_terms_version: u.accepted_terms_version, terms_required: u.accepted_terms_version !== '2026-12-21', membership_card: meCard(u), national_volunteer_id: u.national_volunteer_id ?? null, video_bytes_used: u.video_bytes_used ?? 0, photo_bytes_used: u.photo_bytes_used ?? 0,
      staff: u.staff === true, home_commune: u.home_commune ?? null,
    };
  };

  if (!mfa) state.users.find((u) => u.role === 'admin').totp_enabled = false;

  const obsProject = (o, view = 'full') => {
    const photos = photosOf('observation', o.id);
    const base = {
      id: o.id, observed_at: o.observed_at, species: o.species, sex: o.sex, breeding_index: o.breeding_index, tag_status: o.tag_status, wing_tag_code: o.wing_tag_code,
      ring_number: o.ring_number, melanistic: o.melanistic, count: o.count, lat: o.lat, lon: o.lon, location_precision: 'exact', sensitive: o.sensitive,
      departement_code: o.departement_code, sector_id: o.sector_id, nest_id: o.nest_id, author_id: o.author_id, ...authorName(current, o.author_id), under_review: o.under_review,
      votes_up: o.votes_up, votes_down: o.votes_down, score: o.score, updated_at: o.updated_at,
    };
    if (view === 'summary') return { ...base, photo_count: photos.length, video_count: videosOf('observation', o.id).length };
    return {
      ...base, created_at: o.created_at, deleted_at: null, location_source: o.location_source, gps_accuracy_m: o.gps_accuracy_m, notes: o.notes,
      region_code: o.region_code, photos: photos.map(photoJson), videos: videosOf('observation', o.id).map(videoJson), my_vote: current ? (state.votes[`${current.id}:${o.id}`] ?? null) : null,
      possible_duplicate_ids: o.possible_duplicate_ids ?? [],
    };
  };

  const nestProject = (n, view = 'full') => {
    const photos = photosOf('nest', n.id);
    const visitList = state.visits.filter((v) => v.nest_id === n.id && !v.deleted_at);
    const hide = (v) => (canSeeContact(current, n) ? v : null);
    if (view === 'summary') {
      return {
        id: n.id, species: n.species, season_year: n.season_year, sheet_type: n.sheet_type, nest_type: n.nest_type, status: n.status, lat: n.lat, lon: n.lon,
        location_precision: 'exact', national_code: n.national_code, local_code: n.local_code, commune_insee: n.commune_insee, lieu_dit: n.lieu_dit,
        departement_code: n.departement_code, sector_id: n.sector_id, habitat: n.habitat, protection_method: n.protection_method, farmer_agreement: n.farmer_agreement,
        eggs_count: n.eggs_count, chicks_max: n.chicks_max, fledged_total: n.fledged_total, nest_found_on: n.nest_found_on, fledging_on: n.fledging_on, harvest_on: n.harvest_on,
        visit_count: visitList.length, last_visit_at: visitList.map((v) => v.visited_at).sort().at(-1) ?? null, author_id: n.author_id,
        ...authorName(current, n.author_id), under_review: n.under_review, photo_count: photos.length, video_count: videosOf('nest', n.id).length, updated_at: n.updated_at,
      };
    }
    const rec = strip(n);
    delete rec.deleted_at;
    return {
      ...rec, deleted_at: null, location_precision: 'exact', ...authorName(current, n.author_id),
      farmer_contact: hide(n.farmer_contact), farmer_contacted_on: hide(n.farmer_contacted_on),
    };
  };

  const visitJson = (v) => strip(v);
  const chickJson = (c) => {
    const nest = state.nests.find((n) => n.id === c.nest_id);
    const age = chickAgeDays(nest?.species, c.wing_mm);
    const birth = age != null && c.ringed_on ? new Date(Date.parse(c.ringed_on) - age * 86400000).toISOString().slice(0, 10) : null;
    return { ...strip(c), age_days: age, birth_on: birth };
  };
  const nestDetail = (n) => {
    return {
      ...nestProject(n),
      status_history: n._history,
      visits: state.visits.filter((v) => v.nest_id === n.id && !v.deleted_at).map(visitJson),
      chicks: state.chicks.filter((c) => c.nest_id === n.id && !c.deleted_at).map(chickJson),
      photos: photosOf('nest', n.id).map(photoJson),
      videos: videosOf('nest', n.id).map(videoJson),
    };
  };

  const adminUser = (u) => ({
    id: u.id, pseudonym: u.pseudonym, display_name: u.display_name, first_name: u.first_name ?? null, last_name: u.last_name ?? null, email: u.email ?? null,
    resubmitted_at: u.resubmitted_at ?? null, role: u.role, status: u.status, status_reason: u.status_reason, registration_note: u.registration_note,
    created_at: u.created_at, status_changed_at: u.status_changed_at, last_seen_at: u.last_seen_at, last_sync_at: u.last_sync_at,
    observation_count: state.observations.filter((o) => o.author_id === u.id && !o.deleted_at).length, nest_count: state.nests.filter((n) => n.author_id === u.id && !n.deleted_at).length,
    media_bytes: state.photos.filter((p) => p.author_id === u.id && !p.deleted_at).reduce((s, p) => s + p.bytes, 0), totp_enabled: u.totp_enabled,
    coordinator_sector_ids: u.coordinator_sector_ids, deletion_due_at: u.deletion_due_at, membership_card: adminCard(state, u),
    national_volunteer_id: u.national_volunteer_id ?? null, staff: u.staff === true,
  });
  const publicUser = (u) => {
    const obsN = state.observations.filter((o) => o.author_id === u.id && !o.deleted_at);
    const up = obsN.reduce((s, o) => s + o.votes_up, 0);
    const down = obsN.reduce((s, o) => s + o.votes_down, 0);
    const endorsements = state.users.filter((x) => x.endorsements.includes(u.id)).length + 2;
    return {
      id: u.id, pseudonym: u.pseudonym, display_name: u.display_name, role: u.role, member_since: u.created_at.slice(0, 7), observation_count: obsN.length,
      nest_count: state.nests.filter((n) => n.author_id === u.id && !n.deleted_at).length, votes_up_received: up, votes_down_received: down, endorsement_count: endorsements,
      reputation: Math.min(95, 20 + up * 2 + endorsements * 4), reputation_level: up > 30 ? 'gold' : up > 15 ? 'silver' : up > 5 ? 'bronze' : 'new',
      endorsed_by_me: !!current?.endorsements.includes(u.id), blocked_by_me: !!current?.blocked.includes(u.id),
    };
  };

  const event = (action, target_type, target_id, detail = {}, actor = current) => {
    state.events.unshift({ id: newId(8), actor_id: actor.id, actor_pseudonym: actor.pseudonym, action, target_type, target_id, detail, at: now() });
  };

  const openReportGroups = () => {
    const groups = new Map();
    for (const r of state.reports) {
      const k = `${r.target_type}:${r.target_id}`;
      if (!groups.has(k)) groups.set(k, []);
      groups.get(k).push(r);
    }
    return [...groups.entries()].filter(([, rs]) => rs.some((r) => r.status === 'open')).map(([, rs]) => rs);
  };
  const targetInfo = (type, id) => {
    if (type === 'observation') {
      const o = state.observations.find((x) => x.id === id);
      return { author: o?.author_id ?? null, label: o ? `Observation du ${o.observed_at.slice(0, 10)} (${TABLES.species.find((s) => s.code === o.species)?.label_fr ?? o.species})` : 'Observation supprimée', thumb: null };
    }
    if (type === 'photo') {
      const p = state.photos.find((x) => x.id === id);
      return { author: p?.author_id ?? null, label: 'Photo', thumb: p ? `/api/v1/photos/${p.id}?size=thumb` : null };
    }
    if (type === 'user') {
      const u = byId(id);
      return { author: u?.id ?? null, label: u ? `Compte ${u.pseudonym}` : 'Compte supprimé', thumb: null };
    }
    const n = state.nests.find((x) => x.id === id);
    return { author: n?.author_id ?? null, label: n ? `Nid ${n.national_code ?? ''}` : 'Nid', thumb: null };
  };
  const groupJson = (rs) => {
    const first = rs[0];
    const info = targetInfo(first.target_type, first.target_id);
    const open = rs.filter((r) => r.status === 'open').length;
    return {
      target_type: first.target_type, target_id: first.target_id, target_author_id: info.author, target_author_pseudonym: byId(info.author)?.pseudonym ?? null, target_label: info.label,
      target_url_thumb: info.thumb, under_review: open > 0, status: open ? 'open' : rs[0].status, open_count: open, first_reported_at: rs.map((r) => r.created_at).sort()[0],
      decision: open ? null : rs.map((r) => r.resolution).filter(Boolean).at(-1) ?? null, resolved_at: open ? null : rs.map((r) => r.resolved_at).filter(Boolean).sort().at(-1) ?? null,
      reports: rs.map((r) => ({ id: r.id, reporter_id: r.reporter_id, reporter_pseudonym: byId(r.reporter_id)?.pseudonym ?? null, reason: r.reason, comment: r.comment, created_at: r.created_at })),
    };
  };

  const fieldDays = () => (state.fieldDays ??= []);
  const trashItems = () => {
    const out = [];
    const add = (type, rec, label, extra = {}) => {
      if (!rec.deleted_at) return;
      out.push({
        type, id: rec.id, author_id: rec.author_id ?? null, author_pseudonym: byId(rec.author_id)?.pseudonym ?? null, label, deleted_at: rec.deleted_at,
        purge_at: new Date(Date.parse(rec.deleted_at) + 90 * 86400000).toISOString(), parent_type: null, parent_id: null, children_count: 0, ...extra,
      });
    };
    for (const o of state.observations) add('observation', o, `Observation du ${o.observed_at.slice(0, 10)} (${TABLES.species.find((s) => s.code === o.species)?.label_fr})`);
    for (const n of state.nests) add('nest', n, `Nid ${n.national_code ?? n.id.slice(0, 8)}`, { children_count: state.visits.filter((v) => v.nest_id === n.id).length + state.chicks.filter((c) => c.nest_id === n.id).length });
    for (const v of state.visits) add('nest_visit', v, `Visite du ${v.visited_at.slice(0, 10)}`, { parent_type: 'nest', parent_id: v.nest_id });
    for (const c of state.chicks) add('nest_chick', c, `Poussin ${c.ring_number ?? ''}`, { parent_type: 'nest', parent_id: c.nest_id });
    for (const d of fieldDays()) add('field_day', d, `Journée de terrain du ${d.day.slice(8)}/${d.day.slice(5, 7)}/${d.day.slice(0, 4)}`);
    for (const p of state.photos) add('photo', p, 'Photo', { bytes: p.bytes, url_thumb: `/api/v1/photos/${p.id}?size=thumb`, parent_type: p.observation_id ? 'observation' : 'nest', parent_id: p.observation_id ?? p.nest_id });
    return out.sort((a, b) => (a.deleted_at < b.deleted_at ? 1 : -1));
  };
  const trashRecord = (type, id) => {
    const list = { observation: state.observations, nest: state.nests, nest_visit: state.visits, nest_chick: state.chicks, photo: state.photos, field_day: fieldDays() }[type];
    return list?.find((x) => x.id === id) ?? null;
  };

  const apply = (path, rule) => (typeof rule.match === 'string' ? path === rule.match || path.startsWith(`${rule.match}?`) : rule.match.test(path));

  async function handle(route) {
    try {
      await handleRoute(route);
    } catch (e) {
      console.error(`[mock] handler error ${route.request().method()} ${route.request().url()}: ${e.stack?.split('\n').slice(0, 3).join(' | ')}`);
      await route.fulfill({ status: 500, contentType: 'application/json', body: JSON.stringify({ type: 'about:blank', title: 'Erreur de la doublure', status: 500, code: 'internal', detail: String(e.message) }) }).catch(() => {});
    }
  }

  const holds = [];

  async function handleRoute(route) {
    const req = route.request();
    const url = new URL(req.url());
    const p = url.pathname.replace(/^.*\/api\/v1/, '');
    const q = url.searchParams;
    const method = req.method();
    const headers = req.headers();
    const key = `${method} ${p}`;
    const entry = { method, path: p, query: Object.fromEntries(q), headers, body: null, status: 0 };
    calls.push(entry);
    let responded = false;
    const send = (status, body, extra = {}, contentType = 'application/json') => {
      responded = true;
      entry.status = status;
      return route.fulfill({
        status, contentType, headers: { 'cache-control': 'no-store', ...extra },
        body: body === undefined ? '' : Buffer.isBuffer(body) || typeof body === 'string' ? body : JSON.stringify(body),
      });
    };
    const json = (status, body, extra) => send(status, body, extra);
    const problem = (status, code, detail, more = {}) => json(status, { type: 'about:blank', title: problemTitle[code] ?? code, status, code, ...(detail ? { detail } : {}), ...more });
    const noContent = () => send(204, undefined);

    for (const rule of rules) {
      if (rule.times === 0) continue;
      const ok = rule.match instanceof RegExp ? rule.match.test(key) : key === rule.match || p === rule.match || key.startsWith(rule.match);
      if (!ok) continue;
      if (rule.times) rule.times -= 1;
      if (rule.delay) await new Promise((r) => setTimeout(r, rule.delay));
      if (rule.status) return problem(rule.status, rule.code ?? 'internal', rule.detail);
    }

    for (const hold of holds) if (hold.match.test(key)) await hold.released;

    let body = null;
    const ct = headers['content-type'] ?? '';
    if (['POST', 'PUT', 'PATCH', 'DELETE'].includes(method) && req.postDataBuffer()) {
      if (ct.includes('json')) {
        try {
          body = JSON.parse(req.postData() ?? 'null');
        } catch {
          body = null;
        }
        entry.body = body;
      } else if (ct.includes('multipart')) entry.body = { multipart: true };
    }
    const auth = () => {
      if (!current) {
        problem(401, 'unauthorized');
        return false;
      }
      if (current.role === 'observer' && current.status === 'active') {
        problem(403, 'grade_insufficient', undefined, { required_grade: 'confirmed_observer' });
        return false;
      }
      return true;
    };
    const needGrade = (g) => {
      if (!auth()) return false;
      if (gradeOk(current, g)) return true;
      problem(403, 'grade_insufficient', undefined, { required_grade: g });
      return false;
    };
    const webRefused = (u) => {
      if (u.role !== 'observer' || u.status !== 'active') return false;
      problem(403, 'grade_insufficient', undefined, { required_grade: 'confirmed_observer' });
      return true;
    };
    const admin = () => {
      if (!auth()) return false;
      if (!isAdmin(current)) {
        problem(403, 'forbidden');
        return false;
      }
      return true;
    };
    const page = (items, defaultLimit = 50) => {
      const limit = Number(q.get('limit') ?? defaultLimit);
      const off = Number(q.get('cursor') ?? 0);
      const out = { items: items.slice(off, off + limit), next_cursor: off + limit < items.length ? String(off + limit) : null };
      if (q.get('include_total') === 'true') out.total = items.length;
      return out;
    };
    const sortBy = (items, def) => {
      const parts = (q.get('sort') ?? def).split(',').filter(Boolean);
      return [...items].sort((a, b) => {
        for (const part of parts) {
          const desc = part.startsWith('-');
          const k = part.replace(/^-/, '');
          const r = cmp(a[k], b[k]);
          if (r) return desc ? -r : r;
        }
        return 0;
      });
    };
    const csv = (name, header, rows) =>
      send(200, `${[header, ...rows].map((r) => r.map(csvEscape).join(',')).join('\r\n')}\r\n`, { 'content-disposition': `attachment; filename="${name}"` }, 'text/csv; charset=utf-8');

    let m;

    await membershipCardRoutes({ p, method, state, current, req, headers, body, json, problem, send, auth, admin, event, now, byId, parseMultipart, jpegSize, adminUser });
    if (responded) return;

    if (p === '/health') return json(200, { status: 'ok', version: '0.9.0-qa', db: 'ok' });
    if (p === '/reference') return json(200, referenceBody());
    if (p === '/sectors' && method === 'GET') return send(200, sectorCollection(current?.role === 'admin'), {}, 'application/geo+json');

    if (p === '/auth/login' && method === 'POST') {
      const u = state.users.find((x) => x.pseudonym === body?.login);
      if (!u || body?.password !== u.password) return problem(401, 'invalid_credentials');
      if (u.status === 'suspended') return problem(403, 'account_suspended', u.status_reason ?? undefined);
      if (body?.session === 'web' && webRefused(u)) return;
      if (u.totp_enabled) return json(200, { mfa_required: true, mfa_token: `mfa-${u.id}`, expires_in: 300 });
      current = u;
      u.mfaSession = false;
      return json(200, tokenPair());
    }
    if (p === '/auth/login/mfa' && method === 'POST') {
      const u = byId(String(body?.mfa_token ?? '').replace('mfa-', ''));
      if (!u) return problem(401, 'mfa_invalid');
      if (String(body?.code).replace(/\s/g, '') !== TOTP) return problem(401, 'mfa_invalid');
      if (webRefused(u)) return;
      current = u;
      u.mfaSession = true;
      return json(200, tokenPair());
    }
    if (p === '/auth/register' && method === 'POST') {
      const identityErrors = identityProblems(body);
      if (identityErrors.length) return problem(422, 'validation', undefined, { errors: identityErrors });
      if (state.users.some((x) => x.pseudonym === body?.pseudonym)) return problem(409, 'pseudonym_taken');
      if (emailTaken(body.email, null)) return problem(409, 'email_taken');
      const u = { ...state.users[0], key: body.pseudonym, id: newId(1), pseudonym: body.pseudonym, display_name: body.display_name ?? null, first_name: body.first_name.trim(), last_name: body.last_name.trim(), email: body.email.trim(), resubmitted_at: null, role: 'observer', status: 'pending', registration_note: body.registration_note ?? null, created_at: now(), status_changed_at: null, last_seen_at: now(), last_sync_at: null, totp_enabled: false, coordinator_sector_ids: [], card: registeredCard(state), password: body.password, blocked: [], endorsements: [], accepted_privacy_policy_version: body.accepted_privacy_policy_version, accepted_terms_version: body.accepted_terms_version, status_reason: null, recovery_codes_remaining: 10, deletion_due_at: null };
      state.users.push(u);
      current = u;
      return json(201, { ...tokenPair(), recovery_codes: recoveryCodes() });
    }
    if (p === '/auth/recover' && method === 'POST') {
      const u = state.users.find((x) => x.pseudonym === body?.login);
      if (!u || !/^[A-Z0-9]{5}-[A-Z0-9]{5}$/i.test(String(body?.code ?? ''))) return problem(401, 'recovery_invalid');
      u.password = body.new_password;
      if (body?.session === 'web' && webRefused(u)) return;
      current = u;
      return json(200, tokenPair());
    }
    if (p === '/auth/refresh' && method === 'POST') {
      if (headers['x-requested-with'] !== 'sauvbusard') return problem(403, 'forbidden');
      if (!current) return problem(401, 'refresh_invalid');
      if (webRefused(current)) return;
      return json(200, tokenPair());
    }
    if (p === '/auth/logout' && method === 'POST') {
      current = null;
      return noContent();
    }

    if (p === '/me' && method === 'GET') return auth() ? json(200, meOf(current)) : undefined;
    if (p === '/me/registration' && method === 'POST') {
      if (!auth()) return;
      if (current.status !== 'rejected') return problem(422, 'invalid_transition');
      const identityErrors = identityProblems(body);
      if (identityErrors.length) return problem(422, 'validation', undefined, { errors: identityErrors });
      if (body.pseudonym && body.pseudonym !== current.pseudonym && state.users.some((x) => x.pseudonym === body.pseudonym)) return problem(409, 'pseudonym_taken');
      if (emailTaken(body.email, current.id)) return problem(409, 'email_taken');
      Object.assign(current, {
        first_name: body.first_name.trim(), last_name: body.last_name.trim(), email: body.email.trim(), pseudonym: body.pseudonym ?? current.pseudonym,
        display_name: body.display_name ?? null, registration_note: body.registration_note ?? null, status: 'pending', status_reason: null, status_changed_at: now(), resubmitted_at: now(),
      });
      return json(200, meOf(current));
    }
    if (p === '/me' && method === 'PATCH') {
      if (!auth()) return;
      if (body?.pseudonym && body.pseudonym !== current.pseudonym && state.users.some((x) => x.pseudonym === body.pseudonym)) return problem(409, 'pseudonym_taken');
      if (body && 'national_volunteer_id' in body && body.national_volunteer_id !== null && !/^[0-9]{1,10}$/.test(String(body.national_volunteer_id))) {
        return problem(422, 'validation', undefined, { errors: [{ field: 'national_volunteer_id', message: 'must be 1 to 10 digits' }] });
      }
      const identityErrors = identityProblems(body, true);
      if (identityErrors.length) return problem(422, 'validation', undefined, { errors: identityErrors });
      if (body?.email && emailTaken(body.email, current.id)) return problem(409, 'email_taken');
      for (const k of ['pseudonym', 'display_name', 'locale', 'home_commune', 'national_volunteer_id']) if (body && k in body) current[k] = body[k];
      for (const k of ['first_name', 'last_name', 'email']) if (body && k in body) current[k] = String(body[k]).trim();
      return json(200, meOf(current));
    }
    if (p === '/me' && method === 'DELETE') {
      if (!auth()) return;
      current.deletion_due_at = new Date(BASE_NOW + 28 * 86400000).toISOString();
      return json(202, { deletion_due_at: current.deletion_due_at, mode: body?.observations ?? 'anonymise' });
    }
    if (p === '/me/password' && method === 'POST') {
      if (!auth()) return;
      if (body?.current_password !== current.password) return problem(401, 'invalid_credentials');
      current.password = body.new_password;
      return json(200, tokenPair());
    }
    if (p === '/me/consents') {
      if (!auth()) return;
      if (method === 'POST') {
        current.accepted_privacy_policy_version = body.privacy_policy_version;
        return json(201, { privacy_policy_version: body.privacy_policy_version, accepted_at: now() });
      }
      return json(200, [{ privacy_policy_version: '2026-12-01', accepted_at: current.created_at }]);
    }
    if (p === '/me/terms' && method === 'POST') {
      if (!auth()) return;
      current.accepted_terms_version = body.accepted_terms_version;
      return noContent();
    }
    if (p === '/me/export') {
      if (!auth()) return;
      return json(200, {
        generated_at: now(), user: meOf(current), membership_card_url: current.card?.file ? '/api/v1/me/membership-card' : null, consents: [{ privacy_policy_version: '2026-12-01', accepted_at: current.created_at }],
        observations: state.observations.filter((o) => o.author_id === current.id && !o.deleted_at).map((o) => obsProject(o)), nests: state.nests.filter((n) => n.author_id === current.id && !n.deleted_at).map((n) => nestProject(n)),
        nest_visits: [], nest_chicks: [], votes: [], endorsements_given: [], endorsements_received_count: 2,
      });
    }
    if (p === '/me/deletion/cancel' && method === 'POST') {
      if (!auth()) return;
      current.deletion_due_at = null;
      return json(200, meOf(current));
    }
    if (p === '/me/deletion/confirm' && method === 'POST') return auth() ? noContent() : undefined;
    if (tokenRoutes({ p, method, body, state, current, auth, json, problem, noContent, now, byId })) return;
    if (p === '/me/recovery-codes' && method === 'POST') return auth() ? json(200, { recovery_codes: recoveryCodes() }) : undefined;
    if (p === '/me/sessions' && method === 'GET') {
      if (!auth()) return;
      state.sessions ??= {};
      state.sessions[current.id] ??= [
        { id: `s-${current.id}-1`, current: true, device: 'Chrome sur Linux', web: true, created_at: iso(BASE_NOW - 2 * 3600000), last_used_at: now() },
        { id: `s-${current.id}-2`, current: false, device: 'Firefox sur Windows', web: true, created_at: iso(BASE_NOW - 3 * 86400000), last_used_at: iso(BASE_NOW - 86400000) },
        { id: `s-${current.id}-3`, current: false, device: 'Application mobile', web: false, created_at: iso(BASE_NOW - 9 * 86400000), last_used_at: iso(BASE_NOW - 5 * 86400000) },
      ];
      return json(200, state.sessions[current.id]);
    }
    if ((m = /^\/me\/sessions\/([^/]+)$/.exec(p)) && method === 'DELETE') {
      if (!auth()) return;
      const list = state.sessions?.[current.id] ?? [];
      const target = list.find((x) => x.id === m[1]);
      if (!target) return problem(404, 'not_found');
      state.sessions[current.id] = list.filter((x) => x.id !== m[1]);
      if (target.current) current = null;
      return noContent();
    }
    if (p === '/me/2fa/setup' && method === 'POST') return auth() ? json(200, { secret: 'JBSWY3DPEHPK3PXP', otpauth_uri: `otpauth://totp/SauvBusard:${current.pseudonym}?secret=JBSWY3DPEHPK3PXP&issuer=SauvBusard&algorithm=SHA1&digits=6&period=30` }) : undefined;
    if (p === '/me/2fa/enable' && method === 'POST') {
      if (!auth()) return;
      if (String(body?.code) !== TOTP) return problem(401, 'mfa_invalid');
      current.totp_enabled = true;
      current.mfaSession = true;
      current.recovery_codes_remaining = 10;
      return json(200, { recovery_codes: recoveryCodes() });
    }
    if (p === '/me/2fa/disable' && method === 'POST') {
      if (!auth()) return;
      current.totp_enabled = false;
      return noContent();
    }
    if (p === '/me/security-events') {
      if (!auth()) return;
      return json(200, [
        { kind: 'password_changed', at: iso(BASE_NOW - 40 * 86400000), by_admin: false },
        { kind: 'mfa_enabled', at: iso(BASE_NOW - 39 * 86400000), by_admin: false },
        { kind: 'approved', at: current.created_at, by_admin: true, role: current.role },
        { kind: 'registered', at: current.created_at, by_admin: false },
      ]);
    }
    if (p === '/me/trash') {
      if (!auth()) return;
      if (method === 'DELETE') {
        for (const t of trashItems().filter((x) => x.author_id === current.id)) removeRecord(t.type, t.id);
        return noContent();
      }
      return json(200, page(trashItems().filter((x) => x.author_id === current.id)));
    }
    if (p === '/me/reports') return auth() ? json(200, page(state.reports.filter((r) => r.reporter_id === current.id).map(({ reporter_id, resolve, ...r }) => r))) : undefined;
    if (p === '/me/blocks' && method === 'GET') return auth() ? json(200, current.blocked.map((id) => ({ user_id: id, pseudonym: byId(id)?.pseudonym ?? null, created_at: current.created_at }))) : undefined;
    if ((m = /^\/me\/blocks\/([^/]+)$/.exec(p))) {
      if (!auth()) return;
      if (method === 'PUT') {
        if (!current.blocked.includes(m[1])) current.blocked.push(m[1]);
        return json(200, { user_id: m[1], pseudonym: byId(m[1])?.pseudonym ?? null, created_at: now() });
      }
      current.blocked = current.blocked.filter((x) => x !== m[1]);
      return noContent();
    }
    if (p === '/me/views') {
      if (!needGrade('confirmed_observer')) return;
      if (method === 'POST') {
        const v = { id: body.id ?? newId(10), user_id: current.id, kind: body.kind, name: body.name, state: body.state, pinned: !!body.pinned, created_at: now(), updated_at: now() };
        state.views.push(v);
        return json(201, viewJson(v));
      }
      return json(200, state.views.filter((v) => v.user_id === current.id && (!q.get('kind') || v.kind === q.get('kind'))).map(viewJson));
    }
    if ((m = /^\/me\/views\/([^/]+)$/.exec(p))) {
      if (!needGrade('confirmed_observer')) return;
      const v = state.views.find((x) => x.id === m[1] && x.user_id === current.id);
      if (!v) return problem(404, 'not_found');
      if (method === 'DELETE') {
        state.views = state.views.filter((x) => x !== v);
        return noContent();
      }
      Object.assign(v, { kind: body.kind, name: body.name, state: body.state, pinned: !!body.pinned, updated_at: now() });
      return json(200, viewJson(v));
    }

    if (p === '/search' && method === 'GET') {
      if (!needGrade('confirmed_observer')) return;
      const term = (q.get('q') ?? '').trim().toLowerCase();
      if (!term) return json(200, { items: [] });
      const limit = Number(q.get('limit') ?? 8);
      const items = [];
      for (const n of state.nests.filter((x) => !x.deleted_at)) {
        const hay = `${n.national_code} ${n.local_code} ${n.lieu_dit} ${n._place}`.toLowerCase();
        if (hay.includes(term)) items.push({ kind: 'nest', id: n.id, label: n.national_code ?? 'Nid', sublabel: `${n._place} · ${n.lieu_dit}`, location_precision: 'exact' });
      }
      for (const o of state.observations.filter((x) => !x.deleted_at)) {
        const label = TABLES.species.find((s) => s.code === o.species).label_fr;
        const hay = `${label} ${o.wing_tag_code ?? ''} ${o._commune}`.toLowerCase();
        if (hay.includes(term)) items.push({ kind: 'observation', id: o.id, label: `${label}${o.wing_tag_code ? ` · ${o.wing_tag_code}` : ''}`, sublabel: `${o.observed_at.slice(0, 10)} · ${o._commune}`, location_precision: 'exact' });
      }
      for (const u of state.users.filter((x) => x.status === 'active')) if (u.pseudonym.includes(term)) items.push({ kind: 'user', id: u.id, label: u.pseudonym, sublabel: { observer: 'Observateur', confirmed_observer: 'Observateur confirmé', data_manager: 'Manageur de données', admin: 'Administrateur' }[u.role] });
      for (const s of SECTORS) if (s.name.toLowerCase().includes(term)) items.push({ kind: 'sector', id: s.id, label: s.name, sublabel: 'Secteur' });
      return json(200, { items: items.slice(0, limit) });
    }

    if (p === '/observations' && method === 'GET') {
      if (!auth()) return;
      return json(200, page(sortBy(filterObs().map((o) => obsProject(o, q.get('view') === 'summary' ? 'summary' : 'full')), '-observed_at'), 50));
    }
    if (p === '/observations' && method === 'POST') {
      if (!auth()) return;
      const bad = validateObs(body);
      if (bad) return bad(problem);
      const existing = state.observations.find((o) => o.id === body.id);
      if (existing) return json(200, obsProject(existing));
      const refused = guardTerritory(body.lat, body.lon);
      if (refused) return problem(refused.status, refused.code, refused.detail);
      const o = createObs(body);
      return json(201, obsProject(o), { ETag: `"${o.updated_at}"` });
    }
    if ((m = /^\/observations\/([^/]+)$/.exec(p))) {
      const o = state.observations.find((x) => x.id === m[1] && !x.deleted_at);
      if (!auth()) return;
      if (!o) return problem(404, 'not_found');
      if (method === 'GET') return json(200, obsProject(o), { ETag: `"${o.updated_at}"` });
      if (!canEdit(current, o)) return problem(403, 'forbidden');
      if (method === 'DELETE') {
        o.deleted_at = now();
        return noContent();
      }
      if (method === 'PUT') {
        const inm = unquote(headers['if-match']);
        if (inm && inm !== o.updated_at) return problem(412, 'stale', 'Cette fiche a été modifiée ailleurs.', { server_record: obsProject(o), updated_at: o.updated_at, updated_by_pseudonym: byId(o.updated_by_id)?.pseudonym ?? null });
        const bad = validateObs({ ...o, ...body });
        if (bad) return bad(problem);
        const refused = guardTerritory(body.lat ?? o.lat, body.lon ?? o.lon, o.departement_code);
        if (refused) return problem(refused.status, refused.code, refused.detail);
        patchObs(o, body);
        o.updated_by_id = current.id;
        return json(200, obsProject(o), { ETag: `"${o.updated_at}"` });
      }
    }
    if ((m = /^\/observations\/([^/]+)\/vote$/.exec(p))) {
      if (!auth()) return;
      const o = state.observations.find((x) => x.id === m[1] && !x.deleted_at);
      if (!o) return problem(404, 'not_found');
      if (o.author_id === current.id) return problem(403, 'own_observation');
      const k = `${current.id}:${o.id}`;
      if (method === 'PUT') state.votes[k] = body.value;
      else delete state.votes[k];
      const mine = state.votes[k] ?? null;
      return json(200, { observation_id: o.id, votes_up: o.votes_up + (mine === 1 ? 1 : 0), votes_down: o.votes_down + (mine === -1 ? 1 : 0), score: o.score, my_vote: mine, counted: true });
    }

    if (p === '/nests' && method === 'GET') {
      if (!auth()) return;
      return json(200, page(sortBy(filterNests().map((n) => nestProject(n, q.get('view') === 'summary' ? 'summary' : 'full')), '-updated_at'), 50));
    }
    if (p === '/nests' && method === 'POST') {
      if (!auth()) return;
      if (body.lat == null || body.lon == null) return problem(422, 'validation', undefined, { errors: [{ field: 'lat', message: 'Position obligatoire' }] });
      const existing = state.nests.find((n) => n.id === body.id);
      if (existing) return json(200, nestProject(existing));
      const refused = guardTerritory(body.lat, body.lon);
      if (refused) return problem(refused.status, refused.code, refused.detail);
      const n = createNest(body);
      return json(201, nestProject(n), { ETag: `"${n.updated_at}"` });
    }
    if ((m = /^\/nests\/([^/]+)$/.exec(p))) {
      if (!auth()) return;
      const n = state.nests.find((x) => x.id === m[1] && !x.deleted_at);
      if (!n) return problem(404, 'not_found');
      if (method === 'GET') return json(200, nestDetail(n), { ETag: `"${n.updated_at}"` });
      if (!canEdit(current, n)) return problem(403, 'forbidden');
      if (method === 'DELETE') {
        n.deleted_at = now();
        return noContent();
      }
      if (method === 'PUT') {
        const inm = unquote(headers['if-match']);
        if (inm && inm !== n.updated_at) return problem(412, 'stale', undefined, { server_record: nestProject(n), updated_at: n.updated_at, updated_by_pseudonym: byId(n.updated_by_id)?.pseudonym ?? null });
        const refused = guardTerritory(body.lat ?? n.lat, body.lon ?? n.lon, n.departement_code);
        if (refused) return problem(refused.status, refused.code, refused.detail);
        const err = patchNest(n, body);
        if (err) return problem(err.status, err.code, err.detail);
        return json(200, nestProject(n), { ETag: `"${n.updated_at}"` });
      }
    }
    if ((m = /^\/nests\/([^/]+)\/status$/.exec(p)) && method === 'POST') {
      if (!auth()) return;
      const n = state.nests.find((x) => x.id === m[1] && !x.deleted_at);
      if (!n) return problem(404, 'not_found');
      const r = transition(n, body.to_status, body.note);
      if (r) return problem(r.status, r.code, r.detail);
      return json(200, nestProject(n), { ETag: `"${n.updated_at}"` });
    }
    if ((m = /^\/nests\/([^/]+)\/(visits|chicks)$/.exec(p))) {
      if (!auth()) return;
      const n = state.nests.find((x) => x.id === m[1] && !x.deleted_at);
      if (!n) return problem(404, 'not_found');
      const isVisit = m[2] === 'visits';
      if (method === 'GET') return json(200, isVisit ? state.visits.filter((v) => v.nest_id === n.id && !v.deleted_at).map(visitJson) : state.chicks.filter((c) => c.nest_id === n.id && !c.deleted_at).map(chickJson));
      if (!canEdit(current, n)) return problem(403, 'forbidden');
      const rec = createChild(isVisit ? 'nest_visit' : 'nest_chick', { ...body, nest_id: n.id });
      return json(201, isVisit ? visitJson(rec) : chickJson(rec), { ETag: `"${rec.updated_at}"` });
    }
    if ((m = /^\/nest-(visits|chicks)\/([^/]+)$/.exec(p))) {
      if (!auth()) return;
      const isVisit = m[1] === 'visits';
      const list = isVisit ? state.visits : state.chicks;
      const rec = list.find((x) => x.id === m[2] && !x.deleted_at);
      if (!rec) return problem(404, 'not_found');
      const nest = state.nests.find((n) => n.id === rec.nest_id);
      if (!nest || !canEdit(current, nest)) return problem(403, 'forbidden');
      if (method === 'DELETE') {
        rec.deleted_at = now();
        return noContent();
      }
      const inm = unquote(headers['if-match']);
      if (inm && inm !== rec.updated_at) return problem(412, 'stale', undefined, { server_record: isVisit ? visitJson(rec) : chickJson(rec) });
      Object.assign(rec, body, { id: rec.id, nest_id: rec.nest_id, updated_at: now() });
      return json(200, isVisit ? visitJson(rec) : chickJson(rec), { ETag: `"${rec.updated_at}"` });
    }

    if (p === '/batch' && method === 'POST') {
      if (!needGrade('confirmed_observer')) return;
      const ops = body?.operations ?? [];
      const results = ops.map((op, index) => runOp(op, index));
      return json(200, { results });
    }

    if (p === '/photos' && method === 'POST') {
      if (!auth()) return;
      const { fields, files } = parseMultipart(req.postDataBuffer(), ct);
      const parentObs = fields.observation_id ? state.observations.find((o) => o.id === fields.observation_id && !o.deleted_at) : null;
      const parentNest = fields.nest_id ? state.nests.find((n) => n.id === fields.nest_id && !n.deleted_at) : null;
      const parent = parentObs ?? parentNest;
      if (!parent) return problem(404, 'not_found', 'Parent introuvable');
      if (!canEdit(current, parent)) return problem(403, 'forbidden');
      const existing = state.photos.find((x) => x.id === fields.id);
      if (existing) return json(200, photoJson(existing));
      const quota = state.photoQuota ?? 52428800;
      if (state.photos.filter((x) => x.author_id === current.id).reduce((t, x) => t + x.bytes, 0) + (files.file?.length ?? 0) > quota) return problem(409, 'photo_quota_exceeded');
      const max = parentObs ? 6 : 12;
      if (photosOf(parentObs ? 'observation' : 'nest', parent.id).length >= max) return problem(422, 'media_limit_reached');
      const dims = jpegSize(files.file) ?? { width: 2048, height: 1365 };
      const photo = {
        id: fields.id ?? newId(6), observation_id: parentObs?.id ?? null, nest_id: parentNest?.id ?? null, author_id: current.id, width: dims.width, height: dims.height,
        bytes: files.file?.length ?? 0, created_at: now(), under_review: false, deleted_at: null, _hue: 30, _full: files.file ?? null, _thumb: files.thumb ?? null,
      };
      state.photos.push(photo);
      parent.updated_at = parent.updated_at;
      return json(201, photoJson(photo));
    }
    if ((m = /^\/photos\/([^/]+)$/.exec(p))) {
      const photo = state.photos.find((x) => x.id === m[1]);
      if (!photo) return problem(404, 'not_found');
      if (method === 'DELETE') {
        if (!auth()) return;
        if (photo.author_id !== current.id && !isManager(current)) return problem(403, 'forbidden');
        photo.deleted_at = now();
        return noContent();
      }
      const thumb = q.get('size') === 'thumb';
      const stored = thumb ? photo._thumb : photo._full;
      if (stored) return send(200, stored, { 'cache-control': 'max-age=60' }, 'image/jpeg');
      const [w, h] = thumb ? [160, 107] : [640, 427];
      return send(200, placeholderImage(photo._hue, photo.height > photo.width ? h : w, photo.height > photo.width ? w : h), { 'cache-control': 'max-age=60' }, 'image/png');
    }
    if (p === '/videos' && method === 'POST') {
      if (!auth()) return;
      const { fields, files } = parseMultipart(req.postDataBuffer(), ct);
      const parentObs = fields.observation_id ? state.observations.find((o) => o.id === fields.observation_id && !o.deleted_at) : null;
      const parentNest = fields.nest_id ? state.nests.find((n) => n.id === fields.nest_id && !n.deleted_at) : null;
      const parent = parentObs ?? parentNest;
      if (!parent) return problem(404, 'not_found', 'Parent introuvable');
      if (!canEdit(current, parent)) return problem(403, 'forbidden');
      const existing = state.videos.find((x) => x.id === fields.id);
      if (existing) return json(200, videoJson(existing));
      const bytes = Number(fields.bytes);
      if (!(bytes >= 1) || bytes > 16777216) return problem(413, 'too_large');
      if (!/^[0-9a-f]{64}$/.test(fields.sha256 ?? '')) return problem(422, 'validation');
      const max = parentObs ? 1 : 2;
      if (state.videos.filter((x) => !x.deleted_at && (parentObs ? x.observation_id === parent.id : x.nest_id === parent.id)).length >= max) return problem(422, 'media_limit_reached');
      const dims = jpegSize(files.poster) ?? { width: 1280, height: 720 };
      const video = {
        id: fields.id ?? newId(7), observation_id: parentObs?.id ?? null, nest_id: parentNest?.id ?? null, author_id: current.id, status: 'uploading', bytes, received_bytes: 0,
        width: null, height: null, rotation: null, duration_ms: null, frame_rate: null, codec: null, poster_width: dims.width, poster_height: dims.height, created_at: now(), ready_at: null,
        deleted_at: null, _sha256: fields.sha256, _chunks: [], _poster: files.poster ?? null, _thumb: files.poster_thumb ?? null, _file: null, _probe: null,
      };
      state.videos.push(video);
      return json(201, videoJson(video));
    }
    if ((m = /^\/videos\/([^/]+)\/content$/.exec(p))) {
      const video = state.videos.find((x) => x.id === m[1]);
      if (!video || video.deleted_at) return problem(404, 'not_found');
      if (method === 'GET') {
        if (video.status !== 'ready') return problem(404, 'not_found');
        const size = video._file.length;
        const range = /^bytes=(\d*)-(\d*)$/.exec(headers.range ?? '');
        const common = { 'accept-ranges': 'bytes', 'cache-control': 'private, max-age=3600' };
        if (!range) return send(200, video._file, common, 'video/mp4');
        const start = range[1] === '' ? Math.max(0, size - Number(range[2])) : Number(range[1]);
        const end = range[1] === '' || range[2] === '' ? size - 1 : Math.min(Number(range[2]), size - 1);
        if (start > end || start >= size) return send(416, undefined, { 'content-range': `bytes */${size}` });
        return send(206, video._file.subarray(start, end + 1), { ...common, 'content-range': `bytes ${start}-${end}/${size}` }, 'video/mp4');
      }
      if (method !== 'PUT') return problem(404, 'not_found');
      if (!auth()) return;
      if (video.author_id !== current.id) return problem(403, 'forbidden');
      const range = /^bytes (\d+)-(\d+)\/(\d+)$/.exec(headers['content-range'] ?? '');
      if (!range) return problem(422, 'validation', 'Content-Range requis');
      const [start, end, total] = range.slice(1).map(Number);
      if (video.status === 'ready' || end < video.received_bytes) return json(200, videoJson(video));
      if (total !== video.bytes || start !== video.received_bytes) return json(409, { type: 'about:blank', title: 'Décalage d’envoi', status: 409, code: 'upload_offset_mismatch' }, { 'upload-offset': String(video.received_bytes) });
      const chunk = req.postDataBuffer() ?? Buffer.alloc(0);
      if (chunk.length !== end - start + 1) return problem(422, 'validation', 'Morceau incomplet');
      video._chunks.push(chunk);
      video.received_bytes += chunk.length;
      if (video.received_bytes < video.bytes) return json(200, videoJson(video));
      const file = Buffer.concat(video._chunks);
      video._chunks = [];
      const fail = (code, detail) => {
        state.videos.splice(state.videos.indexOf(video), 1);
        return problem(422, code, detail);
      };
      if (createHash('sha256').update(file).digest('hex') !== video._sha256) return fail('video_checksum', 'Somme de contrôle différente');
      const probe = probeVideo(file);
      if (probe.streams.length !== 1 || probe.streams[0] !== 'video') return fail('video_invalid', 'Une seule piste vidéo est attendue');
      if (!probe.codec?.startsWith('avc1.')) return fail('video_invalid', 'Codec H.264 attendu');
      if (probe.duration_ms < 1000 || probe.duration_ms > 30500) return fail('video_invalid', 'Durée hors limites');
      if (Math.max(probe.width, probe.height) > 1920 || Math.min(probe.width, probe.height) > 1080) return fail('video_invalid', 'Dimensions hors limites');
      Object.assign(video, { status: 'ready', ready_at: now(), _file: file, _probe: probe, bytes: file.length, width: probe.width, height: probe.height, rotation: 0, duration_ms: probe.duration_ms, frame_rate: probe.frame_rate, codec: probe.codec });
      return json(200, videoJson(video));
    }
    if ((m = /^\/videos\/([^/]+)\/poster$/.exec(p))) {
      const video = state.videos.find((x) => x.id === m[1]);
      if (!video || video.deleted_at) return problem(404, 'not_found');
      const stored = q.get('size') === 'thumb' ? video._thumb : video._poster;
      return stored ? send(200, stored, { 'cache-control': 'max-age=60' }, 'image/jpeg') : problem(404, 'not_found');
    }
    if ((m = /^\/videos\/([^/]+)$/.exec(p))) {
      const video = state.videos.find((x) => x.id === m[1]);
      if (!video || video.deleted_at) return problem(404, 'not_found');
      if (!auth()) return;
      if (method === 'DELETE') {
        if (video.author_id !== current.id && !isManager(current)) return problem(403, 'forbidden');
        video.deleted_at = now();
        return noContent();
      }
      return json(200, videoJson(video));
    }
    if (p === '/media' && method === 'GET') {
      if (!needGrade('confirmed_observer')) return;
      const species = (q.get('species') ?? '').split(',').filter(Boolean);
      const items = [];
      for (const ph of state.photos.filter((x) => !x.deleted_at)) {
        const parent = ph.observation_id ? state.observations.find((o) => o.id === ph.observation_id && !o.deleted_at) : state.nests.find((n) => n.id === ph.nest_id && !n.deleted_at);
        if (!parent) continue;
        const date = (parent.observed_at ?? parent.nest_found_on).slice(0, 10);
        if (species.length && !species.includes(parent.species)) continue;
        if (q.get('from') && date < q.get('from')) continue;
        if (q.get('to') && date > q.get('to')) continue;
        if (q.get('type') === 'video') continue;
        if (q.get('mine') === 'true' && ph.author_id !== current.id) continue;
        if (q.get('author_id') && ph.author_id !== q.get('author_id')) continue;
        const label = TABLES.species.find((s) => s.code === parent.species).label_fr;
        items.push({
          kind: 'photo', photo: photoJson(ph), video: null, parent_type: ph.observation_id ? 'observation' : 'nest', parent_id: parent.id,
          parent_label: ph.observation_id ? `${label} · ${date}` : `Nid ${parent.national_code ?? ''}`, species: parent.species, date,
          ...authorName(current, ph.author_id),
        });
      }
      items.sort((a, b) => (a.date < b.date ? 1 : a.date > b.date ? -1 : a.photo.id < b.photo.id ? 1 : -1));
      return json(200, page(items, 60));
    }

    if ((m = /^\/users\/([^/]+)$/.exec(p)) && method === 'GET') {
      if (!auth()) return;
      const u = byId(m[1]);
      return u ? json(200, publicUser(u)) : problem(404, 'not_found');
    }
    if ((m = /^\/users\/([^/]+)\/endorsement$/.exec(p))) {
      if (!auth()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      if (u.id === current.id) return problem(403, 'self_endorsement');
      current.endorsements = current.endorsements.filter((x) => x !== u.id);
      if (method === 'PUT') current.endorsements.push(u.id);
      return json(200, publicUser(u));
    }

    if (p === '/reports' && method === 'POST') {
      if (!auth()) return;
      const dup = state.reports.find((r) => r.target_type === body.target_type && r.target_id === body.target_id && r.reporter_id === current.id && r.status === 'open');
      if (dup) return json(200, reportJson(dup));
      const r = { id: body.id ?? newId(7), target_type: body.target_type, target_id: body.target_id, reporter_id: current.id, reason: body.reason, comment: body.comment ?? null, status: 'open', created_at: now(), resolved_at: null };
      state.reports.push(r);
      return json(201, reportJson(r));
    }
    if (p === '/admin/reports' && method === 'GET') {
      if (!admin()) return;
      const status = q.get('status') ?? 'open';
      const groups = [...new Map(state.reports.map((r) => [`${r.target_type}:${r.target_id}`, r.target_type])).keys()].map((k) => state.reports.filter((r) => `${r.target_type}:${r.target_id}` === k));
      const wanted = status === 'all' ? groups : groups.filter((g) => (status === 'open' ? g.some((r) => r.status === 'open') : g.every((r) => r.status === status)));
      return json(200, page(wanted.map(groupJson).sort((a, b) => (a.first_reported_at < b.first_reported_at ? -1 : 1))));
    }
    if (p === '/admin/reports/resolve' && method === 'POST') {
      if (!admin()) return;
      const open = state.reports.filter((r) => r.target_type === body.target_type && r.target_id === body.target_id && r.status === 'open');
      if (!open.length) return problem(404, 'not_found');
      const dismissed = body.decision === 'dismiss';
      for (const r of open) {
        r.status = dismissed ? 'dismissed' : 'actioned';
        r.resolved_at = now();
        r.resolution = body.decision;
      }
      if (body.decision.includes('trash')) {
        const rec = trashRecord(body.target_type, body.target_id);
        if (rec) rec.deleted_at = now();
      }
      if (body.decision.includes('suspend')) {
        const info = targetInfo(body.target_type, body.target_id);
        const u = byId(info.author);
        if (u) Object.assign(u, { status: 'suspended', status_reason: body.note ?? 'Modération', status_changed_at: now() });
      }
      event(dismissed ? 'report_dismissed' : 'report_actioned', body.target_type, body.target_id, { decision: body.decision, reason: body.reason });
      return json(200, groupJson(state.reports.filter((r) => r.target_type === body.target_type && r.target_id === body.target_id)));
    }

    if (p === '/admin/summary' && method === 'GET') {
      if (!admin()) return;
      const byStatus = {};
      for (const u of state.users) byStatus[u.status] = (byStatus[u.status] ?? 0) + 1;
      const dead = { inactive: state.users.filter(isInactive).length, pending_stale: state.users.filter(isPendingStale).length, never_synced: state.users.filter(isNeverSynced).length };
      return json(200, {
        users_by_status: byStatus, pending_count: state.users.filter((u) => u.status === 'pending').length, oldest_pending_at: state.users.filter((u) => u.status === 'pending').map((u) => u.created_at).sort()[0] ?? null, open_reports: openReportGroups().length,
        deletion_pending_count: state.users.filter((u) => u.deletion_due_at).length, dead_counts: dead, trash_items: trashItems().length,
        media_bytes: state.photos.filter((x) => !x.deleted_at).reduce((s, x) => s + x.bytes, 0) + 612_000_000, media_cap_bytes: 20 * 1024 ** 3, database_bytes: 38_400_000, membership_cards_to_review: cardsToReview(state),
      });
    }
    if (p === '/admin/users' && method === 'GET') {
      if (!admin()) return;
      let list = state.users.filter((u) => !u._erased);
      if (q.get('status')) list = list.filter((u) => q.get('status').split(',').includes(u.status));
      if (q.get('role')) list = list.filter((u) => q.get('role').split(',').includes(u.role));
      const dead = q.get('dead');
      if (dead) list = list.filter(dead === 'inactive' ? isInactive : dead === 'pending_stale' ? isPendingStale : isNeverSynced);
      list = cardFilter(list, q.get('membership_card'));
      if (q.get('q')) list = list.filter((u) => `${u.pseudonym} ${u.display_name ?? ''} ${u.first_name ?? ''} ${u.last_name ?? ''} ${u.email ?? ''}`.toLowerCase().includes(q.get('q').toLowerCase()));
      const sort = (q.get('sort') ?? 'created_at').replace(/^-/, '');
      const desc = (q.get('sort') ?? '').startsWith('-') || sort === 'media_bytes';
      const view = list.map(adminUser).sort((a, b) => (desc ? -1 : 1) * cmp(a[sort], b[sort]));
      return json(200, page(view, 50));
    }
    if (p === '/admin/users/bulk' && method === 'POST') {
      if (!admin()) return;
      if (body.action === 'reject' && !String(body.reason ?? '').trim()) return problem(422, 'validation', undefined, { errors: [{ field: 'reason', message: 'a reason is required to reject an account' }] });
      const map = { approve: 'active', reject: 'rejected', suspend: 'suspended', reactivate: 'active' };
      const results = body.user_ids.map((id) => {
        const u = byId(id);
        if (!u) return { user_id: id, ok: false, error: { type: 'about:blank', title: 'Introuvable', status: 404, code: 'not_found' } };
        if (body.action === 'approve') {
          const refusal = approvalError(state, u);
          if (refusal) return { user_id: id, ok: false, error: { type: 'about:blank', title: problemTitle[refusal.code] ?? refusal.code, status: refusal.status, code: refusal.code } };
        }
        if (map[body.action]) setStatus(u, map[body.action], body.reason, body.action === 'approve' ? body.role : undefined);
        else eraseUser(u, body.action === 'delete' ? 'delete' : 'anonymise');
        return { user_id: id, ok: true };
      });
      return json(200, { results });
    }
    if ((m = /^\/admin\/users\/([^/]+)$/.exec(p))) {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      if (method === 'GET') return json(200, adminUser(u));
      if (method === 'DELETE') {
        eraseUser(u, q.get('mode') ?? 'anonymise');
        return noContent();
      }
    }
    if ((m = /^\/admin\/users\/([^/]+)\/status$/.exec(p)) && method === 'PUT') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      if (body.status === 'active') {
        const refusal = approvalError(state, u);
        if (refusal) return problem(refusal.status, refusal.code);
      }
      if (body.status === 'rejected' && !String(body.reason ?? '').trim()) return problem(422, 'validation', undefined, { errors: [{ field: 'reason', message: 'a reason is required to reject an account' }] });
      if (body.role && !(body.status === 'active' && ['pending', 'rejected'].includes(u.status))) return problem(422, 'validation');
      if (body.role && !GRADES.includes(body.role)) return problem(422, 'validation');
      setStatus(u, body.status, body.reason, body.role);
      return json(200, adminUser(u));
    }
    if ((m = /^\/admin\/users\/([^/]+)\/role$/.exec(p)) && method === 'PUT') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      if (!GRADES.includes(body.role)) return problem(422, 'validation');
      if (body.role === 'observer' && (body.sector_ids ?? []).length) return problem(422, 'validation');
      const previous = u.role;
      u.role = body.role;
      u.coordinator_sector_ids = body.role === 'observer' ? [] : (body.sector_ids ?? u.coordinator_sector_ids);
      event('role_changed', 'user', u.id, { role: body.role, previous_role: previous, sector_ids: u.coordinator_sector_ids, pseudonym: u.pseudonym });
      return json(200, publicUser(u));
    }
    if ((m = /^\/admin\/users\/([^/]+)\/national-volunteer-id$/.exec(p)) && method === 'PUT') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      const v = body?.national_volunteer_id ?? null;
      if (v !== null && !/^[0-9]{1,10}$/.test(String(v))) return problem(422, 'validation', undefined, { errors: [{ field: 'national_volunteer_id', message: 'must be 1 to 10 digits' }] });
      u.national_volunteer_id = v;
      return json(200, adminUser(u));
    }
    if ((m = /^\/admin\/users\/([^/]+)\/reset-code$/.exec(p)) && method === 'POST') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      event('reset_code_issued', 'user', u.id, {});
      return json(201, { code: 'K7M2Q-9XPLD', expires_at: new Date(BASE_NOW + 86400000).toISOString() });
    }
    if ((m = /^\/admin\/users\/([^/]+)\/2fa$/.exec(p)) && method === 'DELETE') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      u.totp_enabled = false;
      event('mfa_reset', 'user', u.id, {});
      return noContent();
    }
    if (p === '/admin/storage' && method === 'GET') {
      if (!admin()) return;
      const live = state.photos.filter((x) => !x.deleted_at);
      const photosBytes = live.reduce((s, x) => s + x.bytes, 0);
      const users = state.users
        .map((u) => ({ user_id: u.id, pseudonym: u.pseudonym, photos_bytes: live.filter((x) => x.author_id === u.id).reduce((s, x) => s + x.bytes, 0), videos_bytes: u.key === 'bruno' ? 48_000_000 : 0, trash_bytes: state.photos.filter((x) => x.deleted_at && x.author_id === u.id).reduce((s, x) => s + x.bytes, 0) }))
        .filter((u) => u.photos_bytes + u.videos_bytes + u.trash_bytes > 0)
        .sort((a, b) => b.photos_bytes + b.videos_bytes - (a.photos_bytes + a.videos_bytes));
      return json(200, { photos_bytes: photosBytes + 540_000_000, videos_bytes: 48_000_000, posters_bytes: 3_200_000, membership_cards_bytes: cardsBytes(state), trash_bytes: state.photos.filter((x) => x.deleted_at).reduce((s, x) => s + x.bytes, 0), uploads_in_progress_bytes: 0, media_cap_bytes: 20 * 1024 ** 3, database_bytes: 38_400_000, wal_bytes: 4_100_000, video_quota_bytes_per_user: 268_435_456, users, next_cursor: null });
    }
    if (p === '/admin/health' && method === 'GET') {
      if (!admin()) return;
      return json(200, { version: '0.9.0-qa', started_at: new Date(BASE_NOW - 3 * 86400000).toISOString(), database_ok: true, store_ok: true, store_kind: 'fs', last_purge_at: new Date(BASE_NOW - 6 * 3600000).toISOString(), last_snapshot_at: new Date(BASE_NOW - 20 * 3600000).toISOString(), backup: { source: 'unknown', last_replicated_at: null } });
    }
    if (p === '/admin/trash' && method === 'GET') {
      if (!auth()) return;
      if (!isAdmin(current)) {
        if (!gradeOk(current, 'data_manager')) return problem(403, 'grade_insufficient', undefined, { required_grade: 'data_manager' });
        if (!isManager(current)) return problem(403, 'mfa_enrolment_required');
      }
      let items = trashItems();
      if (q.get('type')) items = items.filter((x) => x.type === q.get('type'));
      if (q.get('author_id')) items = items.filter((x) => x.author_id === q.get('author_id'));
      return json(200, page(items, 50));
    }
    if (p === '/admin/events' && method === 'GET') {
      if (!admin()) return;
      let items = state.events;
      if (q.get('actor_id')) items = items.filter((e) => e.actor_id === q.get('actor_id'));
      if (q.get('target_id')) items = items.filter((e) => e.target_id === q.get('target_id'));
      if (q.get('from')) items = items.filter((e) => e.at.slice(0, 10) >= q.get('from'));
      if (q.get('to')) items = items.filter((e) => e.at.slice(0, 10) <= q.get('to'));
      return json(200, page(items, 50));
    }
    if (p === '/admin/audit' && method === 'GET') {
      if (!admin()) return;
      let items = state.audit;
      if (q.get('actor_id')) items = items.filter((e) => e.actor_id === q.get('actor_id'));
      if (q.get('from')) items = items.filter((e) => e.day >= q.get('from'));
      if (q.get('to')) items = items.filter((e) => e.day <= q.get('to'));
      if (q.get('entity_type') && q.get('entity_type') !== 'export') return problem(422, 'validation');
      items = items.filter((e) => e.entity_type === 'export');
      return json(200, page(items, 50));
    }
    if (p === '/admin/push/status' && method === 'GET') {
      if (!admin()) return;
      const delivery = (kind, outcome, status, reason, at) => ({ at: new Date(BASE_NOW - at * 60000).toISOString(), kind, outcome, http_status: status, reason });
      return json(200, {
        since: new Date(BASE_NOW - 3 * 86400000).toISOString(),
        accounts_with_devices: 2,
        apns: { configured: false, disabled_reason: 'APNS_KEY_PATH absent', devices: 1, last: null, last_failure: null, environment: 'production', topic: 'org.sauvbusard.app' },
        fcm: { configured: true, disabled_reason: null, devices: 2, last: delivery('admin_message', 'delivered', 200, null, 5), last_failure: delivery('test', 'gone', 404, 'UNREGISTERED', 90), project_id: 'sauvbusard-qa' },
      });
    }
    const audienceError = () => {
      const grades = body?.grades ?? [];
      if (body?.audience === 'all' && grades.length) return 'grades';
      if (body?.audience === 'grades' && (!grades.length || grades.length > 4 || new Set(grades).size !== grades.length || !grades.every((g) => GRADES.includes(g)))) return 'grades';
      if (body?.audience !== 'all' && body?.audience !== 'grades') return 'audience';
      return null;
    };
    const audienceAccounts = () => state.users.filter((u) => u.status === 'active' && !u.deletion_due_at && (body.audience === 'all' || body.grades.includes(u.role)));
    if (p === '/admin/notifications/preview' && method === 'POST') {
      if (!admin()) return;
      const bad = audienceError();
      if (bad) return problem(422, 'validation', undefined, { errors: [{ field: bad, message: 'invalid' }] });
      const accounts = audienceAccounts().length;
      return json(200, { targeted_accounts: accounts, devices_targeted: accounts });
    }
    if (p === '/admin/notifications' && method === 'GET') {
      if (!admin()) return;
      for (const n of state.adminNotifications) {
        if (n.status !== 'sending') continue;
        if (!n.listed) {
          n.listed = true;
          continue;
        }
        n.status = 'sent';
        n.devices_delivered = n.devices_targeted - 1;
        n.devices_failed = 1;
        n.completed_at = now();
      }
      return json(200, page(state.adminNotifications.map(({ listed, ...n }) => n), 50));
    }
    if (p === '/admin/notifications' && method === 'POST') {
      if (!admin()) return;
      const stored = state.adminNotifications.find((n) => n.id === body?.id);
      if (stored) return json(200, stored);
      const title = String(body?.title ?? '').trim();
      const text = String(body?.body ?? '').trim();
      const errors = [];
      if (!/^[0-9a-f-]{36}$/i.test(String(body?.id ?? ''))) errors.push({ field: 'id', message: 'must be a UUID' });
      if (!title || title.length > 60 || /[\u0000-\u001f\u007f]/.test(title)) errors.push({ field: 'title', message: 'invalid' });
      if (!text || text.length > 300 || /[\u0000-\u0009\u000b-\u001f\u007f]/.test(text)) errors.push({ field: 'body', message: 'invalid' });
      if (audienceError()) errors.push({ field: 'audience', message: 'invalid' });
      if (errors.length) return problem(422, 'validation', undefined, { errors });
      const sameGrades = (a) => JSON.stringify([...(a ?? [])].sort());
      if (state.adminNotifications.some((n) => n.status !== 'interrupted' && n.title === title && n.body === text && n.audience === body.audience && sameGrades(n.grades) === sameGrades(body.grades))) return problem(409, 'notification_duplicate');
      if (state.notificationCooldown) return send(429, { type: 'about:blank', title: problemTitle.rate_limited, status: 429, code: 'rate_limited' }, { 'retry-after': '60' });
      const accounts = audienceAccounts().length;
      const created = { id: body.id, title, body: text, audience: body.audience, grades: body.audience === 'all' ? [] : body.grades, author_id: current.id, author_pseudonym: current.pseudonym, created_at: now(), status: 'sending', targeted_accounts: accounts, devices_targeted: accounts, devices_delivered: 0, devices_failed: 0, completed_at: null };
      state.adminNotifications.unshift(created);
      state.notificationCooldown = true;
      return json(202, created);
    }
    if (p === '/admin/territory' && (method === 'GET' || method === 'PUT')) {
      if (!admin()) return;
      const known = (c) => DEPARTEMENTS.some((d) => d.code === c);
      const codes = method === 'GET' ? (q.get('departements') ? q.get('departements').split(',').filter(Boolean) : [...state.territory]) : (body?.departements ?? []);
      if (!codes.length || !codes.every(known)) return problem(422, 'validation', undefined, { errors: [{ field: 'departements', message: codes.length ? 'unknown département' : 'at least one département is required' }] });
      if (method === 'GET') return json(200, territoryBody(codes));
      const before = [...state.territory];
      state.territory = territorySorted([...new Set(codes)]);
      const outside = outsideCounts(state.territory);
      event('territory_updated', 'territory', 'territory', { from: before, to: state.territory, outside_nests: outside.nests, outside_observations: outside.observations });
      return json(200, territoryBody(state.territory));
    }
    if (p === '/admin/snapshot/refresh' && method === 'POST') return admin() ? json(202, { status: 'queued' }) : undefined;

    if ((m = /^\/trash\/([^/]+)\/([^/]+)(\/restore)?$/.exec(p))) {
      if (!auth()) return;
      const rec = trashRecord(m[1], m[2]);
      if (!rec || !rec.deleted_at) return problem(404, 'not_found');
      if (!isManager(current) && rec.author_id !== current.id) return problem(403, current.role === 'data_manager' ? 'mfa_enrolment_required' : 'forbidden');
      if (method === 'DELETE' && current.role === 'data_manager' && rec.author_id !== current.id) return problem(403, 'grade_insufficient', undefined, { required_grade: 'admin' });
      if (m[3] && method === 'POST') {
        rec.deleted_at = null;
        if (isManager(current) && rec.author_id !== current.id) event('content_restored', m[1], rec.id, { author_id: rec.author_id });
        return noContent();
      }
      if (method === 'DELETE') {
        removeRecord(m[1], m[2]);
        if (isManager(current) && rec.author_id !== current.id) event('content_purged', m[1], rec.id, { author_id: rec.author_id });
        return noContent();
      }
    }

    const fieldDayJson = (d) => ({ ...d, author_pseudonym: byId(d.author_id)?.pseudonym ?? null, counted_km: d.mode === 'carpool_passenger' ? 0 : d.km });
    const fieldDaySeen = (d) => !d.deleted_at && (isManager(current) || d.author_id === current.id || coordinates(current, d));
    const fieldDayEditable = (d) => isManager(current) || d.author_id === current.id || coordinates(current, d);
    const totalsOf = (list) => ({ days: list.length, km: list.reduce((s, d) => s + (d.mode === 'carpool_passenger' ? 0 : d.km), 0), minutes: list.reduce((s, d) => s + (d.duration_min ?? 0), 0) });
    const fieldDayList = () => {
      let list = fieldDays().filter(fieldDaySeen);
      if (q.get('mine') === 'true') list = list.filter((d) => d.author_id === current.id);
      if (q.get('year')) list = list.filter((d) => d.day.startsWith(q.get('year')));
      if (q.get('sector_id')) list = list.filter((d) => d.sector_id === q.get('sector_id'));
      if (q.get('author_id')) list = list.filter((d) => d.author_id === q.get('author_id'));
      return list.sort((a, b) => (a.day < b.day ? 1 : -1));
    };
    if (p === '/field-days/points' && method === 'GET') {
      if (!auth()) return;
      const pts = state.observations.filter((o) => o.author_id === current.id && !o.deleted_at && o.observed_at.slice(0, 10) === q.get('day')).map((o) => ({ kind: 'observation', id: o.id, at: o.observed_at, lat: o.lat, lon: o.lon }));
      return json(200, pts.sort((a, b) => (a.at < b.at ? -1 : 1)));
    }
    if (p === '/field-days' && method === 'GET') {
      if (!auth()) return;
      const list = fieldDayList();
      const years = [...new Set(list.map((d) => Number(d.day.slice(0, 4))))].sort((a, b) => b - a);
      return json(200, { items: list.map(fieldDayJson), totals: totalsOf(list), seasons: years.map((year) => ({ year, ...totalsOf(list.filter((d) => d.day.startsWith(String(year)))) })) });
    }
    if (p === '/field-days' && method === 'POST') {
      if (!auth()) return;
      if (fieldDays().some((d) => d.author_id === current.id && d.day === body.day && !d.deleted_at)) return problem(409, 'field_day_exists');
      const t = now();
      const d = { id: body.id, day: body.day, km: body.km, duration_min: body.duration_min ?? null, mode: body.mode, sector_id: body.sector_id ?? null, notes: body.notes ?? '', author_id: current.id, staff: current.staff === true, updated_by: current.id, created_at: t, updated_at: t, deleted_at: null };
      fieldDays().push(d);
      return json(201, fieldDayJson(d), { ETag: `"${d.updated_at}"` });
    }
    if ((m = /^\/field-days\/([^/]+)$/.exec(p))) {
      if (!auth()) return;
      const d = fieldDays().find((x) => x.id === m[1] && !x.deleted_at);
      if (!d || !fieldDaySeen(d)) return problem(404, 'not_found');
      if (method === 'GET') return json(200, fieldDayJson(d), { ETag: `"${d.updated_at}"` });
      if (!fieldDayEditable(d)) return problem(403, 'forbidden');
      if (method === 'DELETE') {
        d.deleted_at = now();
        return noContent();
      }
      if (method === 'PUT') {
        const inm = unquote(headers['if-match']);
        if (inm && inm !== d.updated_at) return problem(412, 'stale', undefined, { server_record: fieldDayJson(d), updated_at: d.updated_at, updated_by_pseudonym: byId(d.updated_by)?.pseudonym ?? null });
        if (fieldDays().some((x) => x !== d && x.author_id === d.author_id && x.day === body.day && !x.deleted_at)) return problem(409, 'field_day_exists');
        Object.assign(d, { day: body.day, km: body.km, duration_min: body.duration_min ?? null, mode: body.mode, sector_id: body.sector_id ?? null, notes: body.notes ?? '', updated_by: current.id, updated_at: now() });
        return json(200, fieldDayJson(d), { ETag: `"${d.updated_at}"` });
      }
    }
    if (p === '/stats/field-days' && method === 'GET') {
      if (!auth()) return;
      if (!gradeOk(current, 'data_manager') && !(current.role !== 'observer' && current.coordinator_sector_ids.length > 0)) return problem(403, 'forbidden');
      const list = fieldDayList();
      const row = (year, sectorId, rows) => {
        const hours = Math.round((rows.reduce((s, d) => s + (d.duration_min ?? 0), 0) / 60) * 10) / 10;
        const authors = (staff) => new Set(rows.filter((d) => d.staff === staff).map((d) => d.author_id)).size;
        return { year, sector_id: sectorId, sector_name: sectorId ? (state.sectors.find((s) => s.id === sectorId)?.name ?? null) : null, days: rows.length, km: totalsOf(rows).km, hours, volunteers: authors(false), employees: authors(true), volunteer_days: rows.filter((d) => !d.staff).length, employee_days: rows.filter((d) => d.staff).length, days_8h: Math.round((hours / 8) * 10) / 10 };
      };
      const keys = [...new Set(list.map((d) => `${d.day.slice(0, 4)}|${d.sector_id ?? ''}`))].sort().reverse();
      return json(200, { rows: keys.map((k) => { const [y, sid] = k.split('|'); return row(Number(y), sid || null, list.filter((d) => d.day.startsWith(y) && (d.sector_id ?? '') === sid)); }), totals: row(null, null, list) });
    }
    if (p === '/exports/field-days.csv' && method === 'GET') {
      if (!auth()) return;
      const list = fieldDayList().reverse();
      return csv('journees-terrain.csv', ['day', 'pseudonym', 'status', 'sector', 'mode', 'km', 'counted_km', 'hours', 'notes'], list.map((d) => [d.day, byId(d.author_id)?.pseudonym ?? '', d.staff ? 'salarie' : 'benevole', d.sector_id ?? '', d.mode, d.km, fieldDayJson(d).counted_km, ((d.duration_min ?? 0) / 60).toFixed(2), d.notes]));
    }
    if ((m = /^\/admin\/users\/([^/]+)\/staff$/.exec(p)) && method === 'PUT') {
      if (!admin()) return;
      const u = byId(m[1]);
      if (!u) return problem(404, 'not_found');
      u.staff = body.staff === true;
      event('user_staff_changed', 'user', u.id, { staff: u.staff });
      return json(200, adminUser(u));
    }

    if (p === '/sectors/departements' && method === 'GET') {
      if (!admin()) return;
      return json(200, { items: DEPARTEMENTS.filter((d) => state.territory.includes(d.code)).map((d) => ({ code: d.code, name: d.name, region_name: d.region_name })) });
    }
    if (p === '/sectors/communes' && method === 'GET') {
      if (!admin()) return;
      if (state.geoDown) return problem(503, 'geo_unavailable');
      const term = norm(q.get('q') ?? '');
      const hits = PLACES.filter((pl) => state.territory.includes(pl[2])).filter((pl) => (/^\d{5}$/.test(term) ? `${pl[2]}000` === term : term.length >= 2 && norm(pl[0]).includes(term)));
      return json(200, { items: hits.map((pl) => ({ code: pl[1], name: pl[0], postal_codes: [`${pl[2]}000`], departement_code: pl[2], departement_name: DEPARTEMENTS.find((d) => d.code === pl[2])?.name ?? null })) });
    }
    if (p === '/sectors/preview' && method === 'POST') {
      if (!admin()) return;
      const zone = resolveZone(body.source);
      if (zone.error) return problem(zone.error.status, zone.error.code, undefined, zone.error.more);
      return json(200, previewOf(zone, body.sector_id ?? null));
    }
    if (p === '/sectors' && method === 'POST') {
      if (!admin()) return;
      const zone = body.source ? resolveZone(body.source) : null;
      if (zone?.error) return problem(zone.error.status, zone.error.code, undefined, zone.error.more);
      const geometry = zone ? zone.geometry : body.geometry;
      const s = { id: newId(9), name: body.name, geometry, box: bboxOf(geometry), source: zone ? { ...zone.source, label: zone.label } : null };
      SECTORS_STATE.push(s);
      event('sector_created', 'sector', s.id, { name: s.name, ...(zone ? { zone: zone.label } : {}) });
      return send(201, sectorFeature(s, true), {}, 'application/geo+json');
    }
    if ((m = /^\/sectors\/([^/]+)$/.exec(p))) {
      if (!admin()) return;
      const s = SECTORS_STATE.find((x) => x.id === m[1]);
      if (!s) return problem(404, 'not_found');
      if (method === 'DELETE') {
        SECTORS_STATE.splice(SECTORS_STATE.indexOf(s), 1);
        event('sector_deleted', 'sector', s.id, { name: s.name });
        return noContent();
      }
      if (method === 'PUT') {
        if (!body.source && !body.geometry) {
          s.name = body.name;
          event('sector_updated', 'sector', s.id, { name: s.name, renamed: true });
          return send(200, sectorFeature(s, true), {}, 'application/geo+json');
        }
        const zone = body.source ? resolveZone(body.source) : null;
        if (zone?.error) return problem(zone.error.status, zone.error.code, undefined, zone.error.more);
        const geometry = zone ? zone.geometry : body.geometry;
        Object.assign(s, { name: body.name, geometry, box: bboxOf(geometry), source: zone ? { ...zone.source, label: zone.label } : null });
        event('sector_updated', 'sector', s.id, { name: s.name, ...(zone ? { zone: zone.label } : {}) });
        return send(200, sectorFeature(s, true), {}, 'application/geo+json');
      }
    }

    if (p === '/exports/nests.csv') {
      if (!auth()) return;
      if (q.get('nest_id') && q.get('exact') === 'true') {
        const one = state.nests.find((n) => n.id === q.get('nest_id'));
        if (!one || one.deleted_at) return problem(404, 'not_found');
        const at = now();
        state.audit.push({ actor_id: current.id, actor_pseudonym: current.pseudonym, entity_type: 'export', entity_id: `nests.csv:nest_id=${one.id}`, day: at.slice(0, 10), first_at: at, last_at: at, count: 1 });
        return csv('nids.csv', ['id', 'code_national', 'espece', 'annee', 'statut', 'lat', 'lon', 'commune_insee', 'lieu_dit', 'oeufs', 'poussins_max', 'envolés'], [[one.id, one.national_code, one.species, one.season_year, one.status, one.lat, one.lon, one.commune_insee, one.lieu_dit, one.eggs_count, one.chicks_max, one.fledged_total]]);
      }
      const sectorSheet = q.get('exact') === 'true' && q.get('sector_id') && coordinates(current, { sector_id: q.get('sector_id') });
      if (!sectorSheet && !needGrade('data_manager')) return;
      let items = state.nests.filter((n) => !n.deleted_at);
      if (q.get('year')) items = items.filter((n) => n.season_year === Number(q.get('year')));
      if (q.get('sector_id')) items = items.filter((n) => n.sector_id === q.get('sector_id'));
      return csv('nids.csv', ['id', 'code_national', 'espece', 'annee', 'statut', 'lat', 'lon', 'commune_insee', 'lieu_dit', 'oeufs', 'poussins_max', 'envolés'], items.map((n) => [n.id, n.national_code, n.species, n.season_year, n.status, n.lat, n.lon, n.commune_insee, n.lieu_dit, n.eggs_count, n.chicks_max, n.fledged_total]));
    }
    if (p === '/exports/nests.xlsx') {
      if (!auth()) return;
      if (!(current.role === 'data_manager' || (isAdmin(current) && current.totp_enabled && current.mfaSession !== false))) return problem(403, isAdmin(current) ? 'mfa_enrolment_required' : 'national_export_forbidden');
      const season = Number(q.get('season') ?? new Date(BASE_NOW).getUTCFullYear());
      const scope = q.get('scope') ?? 'all';
      if (!['sector', 'all'].includes(scope) || (scope === 'sector' && !q.get('sector_id'))) return problem(422, 'validation', undefined, { errors: [{ field: 'sector_id', message: 'required' }] });
      let items = state.nests.filter((n) => !n.deleted_at && n.season_year === season);
      if (scope === 'sector') items = items.filter((n) => n.sector_id === q.get('sector_id'));
      if (!items.length) return problem(404, 'national_export_empty');
      const at = now();
      state.audit.push({ actor_id: current.id, actor_pseudonym: current.pseudonym, entity_type: 'export', entity_id: `exports/nests.xlsx?${q.toString()}`, day: at.slice(0, 10), first_at: at, last_at: at, count: 1 });
      const zip = Buffer.concat([Buffer.from([0x50, 0x4b, 0x05, 0x06]), Buffer.alloc(18)]);
      const many = items.length > 30;
      const filename = `nids_${season}.${many ? 'zip' : 'xlsx'}`;
      return send(200, zip, { 'content-disposition': `attachment; filename="${filename}"` }, many ? 'application/zip' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    }
    if (p === '/exports/observations.csv') {
      if (!needGrade('data_manager')) return;
      let items = state.observations.filter((o) => !o.deleted_at);
      if (q.get('species')) items = items.filter((o) => q.get('species').split(',').includes(o.species));
      return csv('observations.csv', ['id', 'observed_at', 'species', 'sex', 'breeding_index', 'count', 'lat', 'lon', 'precision'], items.map((o) => [o.id, o.observed_at, o.species, o.sex, o.breeding_index, o.count, o.lat, o.lon, 'exact']));
    }

    unhandled.add(key);
    if (!quiet) console.error(`[mock] unhandled ${method} ${p}`);
    return problem(404, 'not_found', `Route non simulée : ${method} ${p}`);

    function tokenPair() {
      return { access_token: accessTokenOf(state, current), refresh_token: null, token_type: 'Bearer', expires_in: state.tokenTtl ?? 900, user: meOf(current) };
    }
    function filterObs() {
      let items = state.observations.filter((o) => !o.deleted_at);
      const list = (k) => (q.get(k) ?? '').split(',').filter(Boolean);
      if (list('species').length) items = items.filter((o) => list('species').includes(o.species));
      if (q.get('year')) items = items.filter((o) => o.observed_at.startsWith(q.get('year')));
      if (q.get('from')) items = items.filter((o) => o.observed_at.slice(0, 10) >= q.get('from'));
      if (q.get('to')) items = items.filter((o) => o.observed_at.slice(0, 10) <= q.get('to'));
      if (q.get('mine') === 'true') items = items.filter((o) => o.author_id === current.id);
      if (q.get('author_id')) items = items.filter((o) => o.author_id === q.get('author_id'));
      if (q.get('sector_id')) items = items.filter((o) => o.sector_id === q.get('sector_id'));
      if (q.get('region')) items = items.filter((o) => o.region_code === q.get('region'));
      if (list('departement').length) items = items.filter((o) => list('departement').includes(o.departement_code));
      if (q.get('territory')) items = items.filter((o) => isOutside(o) === (q.get('territory') === 'out'));
      if (list('sex').length) items = items.filter((o) => list('sex').includes(o.sex));
      if (list('tag_status').length) items = items.filter((o) => list('tag_status').includes(o.tag_status));
      if (q.get('tag')) items = items.filter((o) => `${o.wing_tag_code ?? ''} ${o.ring_number ?? ''}`.toLowerCase().includes(q.get('tag').toLowerCase()));
      if (q.get('has_media') === 'true') items = items.filter((o) => photosOf('observation', o.id).length > 0);
      if (q.get('nest_id')) items = items.filter((o) => o.nest_id === q.get('nest_id'));
      if (q.get('breeding_min')) items = items.filter((o) => o.breeding_index >= Number(q.get('breeding_min')));
      if (q.get('breeding_max')) items = items.filter((o) => o.breeding_index <= Number(q.get('breeding_max')));
      if (q.get('bbox')) {
        const [w, s, e, n] = q.get('bbox').split(',').map(Number);
        items = items.filter((o) => o.lon >= w && o.lon <= e && o.lat >= s && o.lat <= n);
      }
      return items;
    }
    function filterNests() {
      let items = state.nests.filter((n) => !n.deleted_at);
      const list = (k) => (q.get(k) ?? '').split(',').filter(Boolean);
      if (list('species').length) items = items.filter((n) => list('species').includes(n.species));
      if (list('status').length) items = items.filter((n) => list('status').includes(n.status));
      if (q.get('year')) items = items.filter((n) => n.season_year === Number(q.get('year')));
      if (q.get('mine') === 'true') items = items.filter((n) => n.author_id === current.id);
      if (q.get('author_id')) items = items.filter((n) => n.author_id === q.get('author_id'));
      if (q.get('sector_id')) items = items.filter((n) => n.sector_id === q.get('sector_id'));
      if (q.get('region')) items = items.filter((n) => n.region_code === q.get('region'));
      if (list('departement').length) items = items.filter((n) => list('departement').includes(n.departement_code));
      if (q.get('territory')) items = items.filter((n) => isOutside(n) === (q.get('territory') === 'out'));
      if (list('habitat').length) items = items.filter((n) => list('habitat').includes(n.habitat));
      if (list('protection_method').length) items = items.filter((n) => list('protection_method').includes(n.protection_method));
      if (list('farmer_agreement').length) items = items.filter((n) => list('farmer_agreement').includes(n.farmer_agreement));
      if (q.get('q')) items = items.filter((n) => `${n.national_code} ${n.local_code} ${n.lieu_dit}`.toLowerCase().includes(q.get('q').toLowerCase()));
      if (q.get('bbox')) {
        const [w, s, e, n2] = q.get('bbox').split(',').map(Number);
        items = items.filter((n) => n.lon >= w && n.lon <= e && n.lat >= s && n.lat <= n2);
      }
      return items;
    }
  }

  function unquote(v) {
    return v ? v.replace(/^W\//, '').replace(/^"(.*)"$/, '$1') : null;
  }
  function viewJson(v) {
    const { user_id, ...rest } = v;
    return rest;
  }
  function reportJson(r) {
    const { reporter_id, resolve, ...rest } = r;
    return rest;
  }
  function recoveryCodes() {
    return Array.from({ length: 10 }, (_, i) => `${['A7K2M', 'Q9XLD', 'R4T8W', 'B3N6P', 'Z5C1H', 'J8V2F', 'T6Y4G', 'M2D9S', 'L7E3U', 'W1X5K'][i]}-${['9PLD2', '4HFE7', 'K2M8Q', '6TRB3', 'X9CJ1', 'N5WZ4', 'D8GV6', 'P3YA2', 'S7UH9', 'F4EL5'][i]}`);
  }
  const territorySorted = (codes) => [...codes].sort();
  const territoryLabel = (codes) => territorySorted(codes).map((c) => DEPARTEMENTS.find((d) => d.code === c)?.name ?? c).join(', ');
  const territoryView = (codes) => ({ departements: territorySorted(codes), label_fr: territoryLabel(codes) });
  const isOutside = (rec, codes = state.territory) => !codes.includes(rec.departement_code);
  const outsideCounts = (codes) => ({
    nests: state.nests.filter((n) => !n.deleted_at && isOutside(n, codes)).length,
    observations: state.observations.filter((o) => !o.deleted_at && isOutside(o, codes)).length,
  });
  const territoryBody = (codes) => ({ ...territoryView(codes), outside: outsideCounts(codes), current: territoryView(state.territory) });
  function guardTerritory(lat, lon, previous) {
    const dep = nearestDep(lat, lon);
    if (previous !== undefined && previous === dep) return null;
    if (state.territory.includes(dep)) return null;
    return { status: 422, code: 'outside_territory', detail: `Hors du territoire suivi : ${territoryLabel(state.territory)}` };
  }
  function referenceBody() {
    return {
      privacy_policy_version: '2026-12-01', data_controller: 'Association fictive de démonstration', privacy_contact_email: 'privacy@example.test',
      media_limits: {
        photo_max_long_side: 2048, photo_min_short_side: 64, photo_max_bytes: 1572864, thumb_max_long_side: 400, thumb_max_bytes: 102400, photo_max_per_observation: 6, photo_max_per_nest: 12,
        video_max_long_side: 1920, video_max_short_side: 1080, video_max_fps: 30, video_min_duration_ms: 1000, video_max_duration_ms: 30000, video_target_bitrate_bps: 3000000,
        video_max_bitrate_bps: 4000000, video_max_bytes: 16777216, video_audio: false, video_max_per_observation: 1, video_max_per_nest: 2, video_chunk_bytes: 1048576,
        poster_max_long_side: 1280, poster_max_bytes: 307200, video_quota_bytes_per_user: 268435456, photo_quota_bytes_per_user: state.photoQuota ?? 52428800,
      },
      registration_open: true, membership_card: referenceCard(state), terms_version: '2026-12-21', support_contact: 'support@example.test', moderation_response_hours: 24, trash_days: 90, account_deletion_grace_days: 28,
      report_reasons: TABLES.report_reasons, species: TABLES.species, sexes: TABLES.sexes, breeding_indices: TABLES.breeding_indices, tag_statuses: TABLES.tag_statuses,
      nest_statuses: TABLES.nest_statuses, nest_status_transitions: TABLES.nest_status_transitions, sheet_types: TABLES.sheet_types, nest_types: TABLES.nest_types, habitats: TABLES.habitats,
      protection_methods: TABLES.protection_methods, adult_identities: TABLES.adult_identities, chick_sexes: TABLES.chick_sexes, farmer_agreements: TABLES.farmer_agreements,
      wing_age_table: TABLES.wing_age_table, departements: DEPARTEMENTS, territory: territoryView(state.territory),
    };
  }

  const SECTORS_STATE = state.sectors;
  function bboxOf(geometry) {
    const pts = (geometry.type === 'Polygon' ? geometry.coordinates : geometry.coordinates.flat()).flat();
    const xs = pts.map((c) => c[0]);
    const ys = pts.map((c) => c[1]);
    return [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)];
  }
  function sectorFeature(s, withSource) {
    const properties = { name: s.name, season_year: 2026, season_nest_count: state.nests.filter((n) => !n.deleted_at && n.sector_id === s.id && n.season_year === 2026).length, coordinator_pseudonyms: state.users.filter((u) => u.coordinator_sector_ids.includes(s.id)).map((u) => u.pseudonym), zone_label: s.source?.label ?? 'Zone importée (GeoJSON)' };
    if (withSource) {
      const { label, ...rest } = s.source ?? {};
      properties.source = s.source ? rest : null;
    }
    return { type: 'Feature', id: s.id, geometry: s.geometry, properties };
  }
  function sectorCollection(withSource) {
    return { type: 'FeatureCollection', features: SECTORS_STATE.map((s) => sectorFeature(s, withSource)) };
  }
  const norm = (t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase().trim();
  const DEP_BOX = { 54: [5.43, 48.37, 7.0, 49.55], 55: [4.88, 48.4, 5.9, 49.6], 88: [5.4, 47.8, 7.2, 48.6] };
  const rect = (b) => [[[b[0], b[1]], [b[2], b[1]], [b[2], b[3]], [b[0], b[3]], [b[0], b[1]]]];
  const polysOf = (g) => (g.type === 'Polygon' ? [g.coordinates] : g.coordinates);
  const geomOf = (polys) => (polys.length === 1 ? { type: 'Polygon', coordinates: polys[0] } : { type: 'MultiPolygon', coordinates: polys });
  const inRing = (ring, x, y) => {
    let inside = false;
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const [xi, yi] = ring[i];
      const [xj, yj] = ring[j];
      if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
    }
    return inside;
  };
  const inGeom = (g, x, y) => polysOf(g).some((poly) => inRing(poly[0], x, y) && !poly.slice(1).some((h) => inRing(h, x, y)));
  const areaKm2 = (g) =>
    polysOf(g).reduce((sum, poly) => {
      const ring = poly[0];
      const lat0 = ring.reduce((a, c) => a + c[1], 0) / ring.length;
      let a = 0;
      for (let i = 0; i < ring.length - 1; i++) a += ring[i][0] * 111.32 * Math.cos((lat0 * Math.PI) / 180) * ring[i + 1][1] * 110.57 - ring[i + 1][0] * 111.32 * Math.cos((lat0 * Math.PI) / 180) * ring[i][1] * 110.57;
      return sum + Math.abs(a) / 2;
    }, 0);
  const outsideZone = () => ({ status: 422, code: 'outside_territory', more: { detail: `Hors du territoire suivi : ${territoryLabel(state.territory)}` } });
  function resolveZone(source) {
    const invalid = (message) => ({ status: 422, code: 'validation', more: { errors: [{ field: 'source', message }] } });
    const polys = [];
    const drawn = source.drawn ?? [];
    for (const pts of drawn) {
      if (!Array.isArray(pts) || pts.length < 3) return { error: invalid('a shape needs 3 to 5000 points') };
      polys.push([[...pts, pts[0]]]);
    }
    const deps = [];
    for (const d of source.departements ?? []) {
      const ref = DEPARTEMENTS.find((x) => x.code === d.code);
      if (!ref || !DEP_BOX[d.code]) return { error: invalid(`unknown departement ${d.code}`) };
      if (!state.territory.includes(ref.code)) return { error: outsideZone() };
      deps.push({ code: ref.code, name: ref.name });
      polys.push(rect(DEP_BOX[d.code]));
    }
    const coms = [];
    if ((source.communes ?? []).length) {
      if (state.geoDown) return { error: { status: 503, code: 'geo_unavailable' } };
      for (const c of source.communes) {
        const pl = PLACES.find((x) => x[1] === c.code);
        if (!pl) return { error: invalid(`unknown commune ${c.code}`) };
        if (!state.territory.includes(pl[2])) return { error: outsideZone() };
        coms.push({ code: pl[1], name: pl[0] });
        polys.push(rect([pl[4] - 0.04, pl[3] - 0.03, pl[4] + 0.04, pl[3] + 0.03]));
      }
    }
    if (source.imported) polys.push(...polysOf(source.imported));
    if (!polys.length) return { error: invalid('the zone is empty') };
    const names = (list) => list.map((x) => x.name).join(', ');
    const parts = [];
    if (drawn.length) parts.push(drawn.length === 1 ? 'Zone dessinée' : `${drawn.length} zones dessinées`);
    if (deps.length) parts.push(deps.length <= 3 ? `${deps.length === 1 ? 'Département' : 'Départements'} : ${names(deps)}` : `${deps.length} départements`);
    if (coms.length) parts.push(coms.length <= 3 ? `${coms.length === 1 ? 'Commune' : 'Communes'} : ${names(coms)}` : `${coms.length} communes`);
    if (source.imported) parts.push('Zone importée (GeoJSON)');
    const geometry = geomOf(polys);
    return { geometry, label: parts.join(' + '), source: { drawn, departements: deps, communes: coms, imported: source.imported ?? null } };
  }
  function previewOf(zone, sectorId) {
    const own = sectorId ? SECTORS_STATE.findIndex((x) => x.id === sectorId) : -1;
    const box = bboxOf(zone.geometry);
    const points = [...state.nests.filter((n) => !n.deleted_at).map((n) => ({ nest: true, lat: n.lat, lon: n.lon })), ...state.observations.filter((o) => !o.deleted_at).map((o) => ({ nest: false, lat: o.lat, lon: o.lon }))].filter((pt) => inGeom(zone.geometry, pt.lon, pt.lat));
    const overlaps = [];
    const older = [];
    SECTORS_STATE.forEach((other, idx) => {
      if (idx === own) return;
      const x0 = Math.max(box[0], other.box[0]);
      const y0 = Math.max(box[1], other.box[1]);
      const x1 = Math.min(box[2], other.box[2]);
      const y1 = Math.min(box[3], other.box[3]);
      if (x0 >= x1 || y0 >= y1) return;
      const N = 60;
      let hit = 0;
      for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) {
        const x = x0 + ((i + 0.5) * (x1 - x0)) / N;
        const y = y0 + ((j + 0.5) * (y1 - y0)) / N;
        if (inGeom(zone.geometry, x, y) && inGeom(other.geometry, x, y)) hit++;
      }
      const wins = own < 0 || idx < own;
      if (wins) older.push(other);
      if (!hit) return;
      const common = ((x1 - x0) * 111.32 * Math.cos((y0 * Math.PI) / 180) * (y1 - y0) * 110.57 * hit) / (N * N);
      const inside = points.filter((pt) => inGeom(other.geometry, pt.lon, pt.lat));
      overlaps.push({ id: other.id, name: other.name, area_km2: Math.round(common * 1000) / 1000, other_wins: wins, nest_count: inside.filter((pt) => pt.nest).length, observation_count: inside.filter((pt) => !pt.nest).length });
    });
    const mine = points.filter((pt) => !older.some((o) => inGeom(o.geometry, pt.lon, pt.lat)));
    return { geometry: zone.geometry, source: zone.source, zone_label: zone.label, area_km2: Math.round(areaKm2(zone.geometry) * 100) / 100, nest_count: mine.filter((pt) => pt.nest).length, observation_count: mine.filter((pt) => !pt.nest).length, overlaps };
  }
  const daysSince = (iso) => (BASE_NOW - Date.parse(iso)) / 86400000;
  function isInactive(u) {
    return u.status === 'active' && daysSince(u.last_seen_at) > 180;
  }
  function identityProblems(b, partial = false) {
    const errors = [];
    const name = (v) => typeof v === 'string' && v.trim().length >= 1 && v.trim().length <= 64;
    const mail = (v) => typeof v === 'string' && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v.trim()) && !/\.\.|@\.|\.$/.test(v.trim()) && v.trim().length <= 254;
    for (const [field, ok, message] of [['first_name', name, '1 to 64 characters required'], ['last_name', name, '1 to 64 characters required'], ['email', mail, 'a valid email address of at most 254 characters is required']]) {
      if (partial && !(b && field in b)) continue;
      if (!ok(b?.[field])) errors.push({ field, message });
    }
    return errors;
  }
  function emailTaken(email, exceptId) {
    const e = String(email).trim().toLowerCase();
    return state.users.some((x) => x.id !== exceptId && (x.email ?? '').toLowerCase() === e);
  }
  function isPendingStale(u) {
    return u.status === 'pending' && daysSince(u.created_at) > 14;
  }
  function isNeverSynced(u) {
    return u.status === 'active' && !u.last_sync_at && daysSince(u.created_at) > 14;
  }
  function setStatus(u, status, reason, role) {
    const wasPending = u.status === 'pending';
    if (status === 'active') onApproved(state, u, current);
    if (status === 'active' && wasPending && role) u.role = role;
    u.status = status;
    u.status_reason = reason || null;
    u.status_changed_at = now();
    const action = status === 'rejected' ? 'user_rejected' : status === 'suspended' ? 'user_suspended' : wasPending ? 'user_approved' : 'user_reactivated';
    event(action, 'user', u.id, { reason: reason || null, pseudonym: u.pseudonym, ...(action === 'user_approved' ? { role: u.role } : {}) });
  }
  function eraseUser(u, mode) {
    for (const o of state.observations) if (o.author_id === u.id && mode === 'delete') o.deleted_at ??= now();
    u._erased = true;
    event('user_deleted', 'user', u.id, { mode, pseudonym: u.pseudonym });
  }
  function removeRecord(type, id) {
    const list = { observation: state.observations, nest: state.nests, nest_visit: state.visits, nest_chick: state.chicks, photo: state.photos, field_day: fieldDays() }[type];
    const i = list?.findIndex((x) => x.id === id) ?? -1;
    if (i >= 0) list.splice(i, 1);
  }
  function validateObs(b) {
    const errors = [];
    if (typeof b?.lat !== 'number' || typeof b?.lon !== 'number') errors.push({ field: 'lat', message: 'Position obligatoire' });
    if (!TABLES.species.some((s) => s.code === b?.species)) errors.push({ field: 'species', message: 'Espèce inconnue' });
    if (!b?.observed_at) errors.push({ field: 'observed_at', message: 'Date obligatoire' });
    return errors.length ? (problem) => problem(422, 'validation', undefined, { errors }) : null;
  }
  const OBS_FIELDS = ['observed_at', 'lat', 'lon', 'location_source', 'gps_accuracy_m', 'species', 'sex', 'breeding_index', 'tag_status', 'wing_tag_code', 'ring_number', 'melanistic', 'count', 'notes', 'nest_id'];
  function derive(o) {
    o.sector_id = sectorOf(o.lat, o.lon);
    o.sensitive = o.breeding_index >= 5;
  }
  function createObs(b) {
    const t = now();
    const o = {
      id: b.id ?? newId(2), created_at: t, updated_at: t, deleted_at: null, author_id: current.id, under_review: false, region_code: '44', departement_code: nearestDep(b.lat, b.lon), votes_up: 0, votes_down: 0, score: 0,
      possible_duplicate_ids: [], tag_status: 'no', melanistic: false, count: 1, notes: '', wing_tag_code: null, ring_number: null, nest_id: null, gps_accuracy_m: null, location_source: 'map', _commune: '—',
    };
    for (const k of OBS_FIELDS) if (k in b) o[k] = b[k];
    derive(o);
    state.observations.push(o);
    return o;
  }
  function patchObs(o, b) {
    for (const k of OBS_FIELDS) if (k in b) o[k] = b[k];
    derive(o);
    o.updated_at = now();
  }
  const nearestDep = (lat, lon) => (lat >= 49.0 && lon >= 5.95 ? '57' : lat >= 48.4 && lon < 3.5 ? '75' : depOf(lat, lon));
  const NEST_DEFAULTS = { sheet_type: 'NID', nest_type: 'birth', status: 'located', harvest_precision: 'exact', drone_used: false, drone_flights: 0, protection_method: 'NON', stakes: false, protection_moves: [], male_identity: 'unknown', male_melanistic: false, female_identity: 'unknown', female_melanistic: false, farmer_agreement: 'pending', protection_moves_total_m: 0 };
  function createNest(b) {
    const t = now();
    const n = { ...NEST_DEFAULTS, ...b, id: b.id ?? newId(3), created_at: t, updated_at: t, deleted_at: null, author_id: current.id, under_review: false, region_code: '44', _n: state.nests.length, _place: '—' };
    n.sector_id = sectorOf(n.lat, n.lon);
    n.departement_code = nearestDep(n.lat, n.lon);
    n.national_code = nationalCode(n);
    n._history = [{ id: newId(8), from_status: null, to_status: n.status, changed_at: t, actor_pseudonym: current.pseudonym, note: null }];
    n.fledged_total = null;
    state.nests.push(n);
    return n;
  }
  function patchNest(n, b) {
    const { status, id, author_id, ...rest } = b;
    Object.assign(n, rest);
    if (status && status !== n.status) {
      const err = transition(n, status, null);
      if (err) return err;
    }
    n.sector_id = sectorOf(n.lat, n.lon);
    n.national_code = nationalCode(n);
    n.updated_at = now();
    return null;
  }
  function transition(n, to, note) {
    const privileged = isManager(current) || coordinates(current, n);
    if (!privileged && n.author_id !== current.id) return { status: 403, code: 'forbidden' };
    if (!privileged && to !== n.status && !TABLES.nest_status_transitions[n.status].includes(to)) return { status: 422, code: 'invalid_transition', detail: `Transition ${n.status} vers ${to} interdite.` };
    if (to !== n.status) {
      n._history.push({ id: newId(8), from_status: n.status, to_status: to, changed_at: now(), actor_pseudonym: current.pseudonym, note: note ?? null });
      n.status = to;
      if (to === 'fledged' || to === 'fledged_cleared') n.fledged_total ??= n.chicks_max ?? 0;
      n.updated_at = now();
    }
    return null;
  }
  function createChild(type, b) {
    const t = now();
    const rec = { ...b, id: b.id ?? newId(type === 'nest_visit' ? 4 : 5), created_at: t, updated_at: t, deleted_at: null, author_id: current.id };
    (type === 'nest_visit' ? state.visits : state.chicks).push(rec);
    const nest = state.nests.find((n) => n.id === rec.nest_id);
    if (nest) nest.updated_at = now();
    return rec;
  }
  function runOp(op, index) {
    const fail = (status, code, extra = {}) => ({ index, id: op.id, status, error: { type: 'about:blank', title: problemTitle[code] ?? code, status: { stale: 412, forbidden: 403, invalid: 422, not_found: 404 }[status], code, ...extra } });
    const listOf = { observation: state.observations, nest: state.nests, nest_visit: state.visits, nest_chick: state.chicks, photo: state.photos }[op.type];
    if (!listOf) return fail('invalid', 'validation', { detail: `Type ${op.type} non pris en charge par la doublure` });
    const rec = listOf.find((x) => x.id === op.id);
    const project = (r) => ({ observation: () => obsProject(r), nest: () => nestProject(r), nest_visit: () => visitJson(r), nest_chick: () => chickJson(r), photo: () => photoJson(r) })[op.type]();
    const parentNest = (r) => (op.type === 'nest' ? r : state.nests.find((n) => n.id === r.nest_id));
    const allowed = (r) => {
      if (op.type === 'nest_visit' || op.type === 'nest_chick') return canEdit(current, parentNest(r));
      if (op.type === 'photo') return r.author_id === current.id || isManager(current);
      return canEdit(current, r);
    };
    if (op.op === 'create') {
      if (rec) return { index, id: op.id, status: 'applied', record: project(rec) };
      const input = { ...(op.changes ?? {}), id: op.id };
      if ((op.type === 'observation' || op.type === 'nest') && typeof input.lat === 'number' && typeof input.lon === 'number') {
        const refused = guardTerritory(input.lat, input.lon);
        if (refused) return fail('invalid', refused.code, { detail: refused.detail });
      }
      if (op.type === 'observation') {
        const bad = validateObs(input);
        if (bad) return fail('invalid', 'validation');
        return { index, id: op.id, status: 'applied', record: obsProject(createObs(input)) };
      }
      if (op.type === 'nest') return { index, id: op.id, status: 'applied', record: nestProject(createNest(input)) };
      if (op.type === 'nest_visit' || op.type === 'nest_chick') {
        const nest = state.nests.find((n) => n.id === input.nest_id);
        if (!nest || !canEdit(current, nest)) return fail('forbidden', 'forbidden');
        return { index, id: op.id, status: 'applied', record: project(createChild(op.type, input)) };
      }
      return fail('invalid', 'validation');
    }
    if (!rec) return fail('not_found', 'not_found');
    if (op.op === 'restore' || op.op === 'purge') {
      if (!isManager(current) && rec.author_id !== current.id && !(parentNest(rec) && canEdit(current, parentNest(rec)))) return fail('forbidden', current.role === 'data_manager' ? 'mfa_enrolment_required' : 'forbidden');
      if (op.op === 'purge' && current.role === 'data_manager' && rec.author_id !== current.id) return fail('forbidden', 'grade_insufficient', { required_grade: 'admin' });
      if (op.op === 'restore') rec.deleted_at = null;
      else removeRecord(op.type, op.id);
      if (isManager(current) && rec.author_id !== current.id) event(op.op === 'restore' ? 'content_restored' : 'content_purged', op.type, op.id, { author_id: rec.author_id ?? null });
      return { index, id: op.id, status: 'applied', ...(op.op === 'restore' ? { record: project(rec) } : {}) };
    }
    if (rec.deleted_at) return fail('not_found', 'not_found');
    if (!allowed(rec)) return fail('forbidden', 'forbidden');
    if (op.op === 'delete') {
      rec.deleted_at = now();
      return { index, id: op.id, status: 'applied' };
    }
    if (op.op === 'transition' && op.type === 'nest') {
      const err = transition(rec, op.to_status, op.note);
      if (err) return err.code === 'forbidden' ? fail('forbidden', 'forbidden') : fail('invalid', err.code, { detail: err.detail });
      return { index, id: op.id, status: 'applied', record: nestProject(rec) };
    }
    if (op.op === 'update') {
      const version = unquote(op.if_match ?? null);
      if (version && version !== rec.updated_at) return { ...fail('stale', 'stale'), record: project(rec) };
      const changes = op.changes ?? {};
      if (op.type === 'observation') patchObs(rec, changes);
      else if (op.type === 'nest') {
        const err = patchNest(rec, { ...changes, ...(changes.status ? { status: changes.status } : {}) });
        if (err) return fail('invalid', err.code, { detail: err.detail });
      } else {
        Object.assign(rec, changes, { id: rec.id, updated_at: now() });
      }
      return { index, id: op.id, status: 'applied', record: project(rec) };
    }
    return fail('invalid', 'validation', { detail: `Opération ${op.op} non gérée` });
  }

  if (blockExternal) {
    await page.route(
      (url) => !['127.0.0.1', 'localhost'].includes(url.hostname) && url.protocol.startsWith('http'),
      (route) => {
        external.add(new URL(route.request().url()).host);
        return route.abort('blockedbyclient');
      },
    );
  }
  await page.route('**/api/v1/**', handle);
  const snapshotCalls = [];
  await page.route((url) => isSnapshotUrl(url), snapshotHandler(state, snapshotCalls));

  return {
    state,
    calls,
    unhandled,
    external,
    snapshotCalls,
    expireAccess() {
      state.accessGen = (state.accessGen ?? 0) + 1;
    },
    get user() {
      return current;
    },
    setUser(key) {
      current = key ? state.users.find((u) => u.key === key || u.pseudonym === key) : null;
    },
    hold(match) {
      let release = () => {};
      const released = new Promise((resolve) => (release = resolve));
      const hold = { match, released };
      holds.push(hold);
      return () => {
        holds.splice(holds.indexOf(hold), 1);
        release();
      };
    },
    callsTo(method, pathPattern) {
      return calls.filter((c) => c.method === method && (pathPattern instanceof RegExp ? pathPattern.test(c.path) : c.path === pathPattern));
    },
  };
}
