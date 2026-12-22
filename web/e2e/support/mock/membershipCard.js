import { BASE_NOW } from './fixtures.js';

const CARD_JPEG_BASE64 = [
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA4KCw0LCQ4NDA0QDw4RFiQXFhQUFiwgIRokNC43NjMuMjI6QVNGOj1OPjIySGJJTlZYXV5dOEVmbWVabFNbXVn/',
  '2wBDAQ8QEBYTFioXFypZOzI7WVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVlZWVn/wAARCAEsAeADASIAAhEBAxEB/8QA',
  'GwABAQACAwEAAAAAAAAAAAAAAAUDBAEGBwL/xABLEAABBAEBBAQLBwIDBAkFAAAAAQIDBBEFBhIhMRNBUZMVFjM1VFVhcXTB4RQiUoGRodEysQcjQiQ0NpIX',
  'N0NWYnJz0vCCorLC8f/EABgBAQEBAQEAAAAAAAAAAAAAAAABAgME/8QAHhEBAQEAAgMBAQEAAAAAAAAAAAEREzECElEhA0H/2gAMAwEAAhEDEQA/AIQAK8YA',
  'AAAAAAAACAACgAAAAAAAAAAAByqKiIqouF5LgDgAAAAAAAAAEAAFAAAAAFAAEAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAZIIX2JmQxNV0j3I1qJ1qdhXZ2jA',
  '9te3qzI7bkT7iN4IqmjsurW7QVd/kqqie/C4MGttlTW7bZM76yqqe3s+RG5PzXxqOmz6deWrKiOdw3VTk5F5KU9Z2d8G6eyyyZ8i7yNkaqJhqqn8/IzaZpl5',
  '+0NZupbznRM6b7z97CIvD3ceouJp9uyzVorSxLFaXehRr8q1UTCdXDkhNa8fH8rquh6RBqUNqWxYfAyBEVVa1F4ce33G5DoGnXmyN0/VFmna3eRrmYRTNsmj',
  'GUdW+0NcsbWp0jU4LjC5Q2dGfpssdtdGikgtth4Omy5ET2cQskyJ2m6Lpl7ook1KRLT25dEjEXdVE4pn2HxY0jTGWI68GpPlndO2JzFYibqZwq/kY9kl3toY',
  'FXra9f8A7VPiP/ixPjP/ANgz+WdN2zomj1J3Q2NWlZI3m1Y04EK9FBDbkZVmWeFMbsipjPDj+52jXb2kQ6tNHb0108yY3pEfjPA6rakiltSvrx9FE52Wsznd',
  'TsLDyknSrpGjVrumz3LVuSuyF+6qtaipjCcf3MljQa8lCW1pd5LbYeL2K3Cohm0v/gzVP/P8mnOxyK1dQlfwgSHDlXlnn/bJFkn5MS7enRV9HpXWzOc+wqor',
  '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',
  'nDWfif5L5A2d84az8T/Jpm9w2u831viWfMvkDa7zfW+JZ8y+Cd0ABGgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAGnZ8svuQwmaz5Zfchh',
  'MNQAAAAAAAAAAAAAAAAAAGWv5ZPcpumlX8snuU3TXj0zQgbO+cNZ+J/kvkDZ3zhrPxP8mmb3Da7zfW+JZ8y+QNrvN9b4lnzL4J3QAEaAAAAAAAAAAAAAAAAA',
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAaVnhMvuQxZQojHsQmLqdlBlCjj2IMexCYanZQZQo49iDHsQYanZQZQo49iDHsQYanZQZQo49iDHsQYanZQZQo49iD',
  'HsQYanZQZQo49iDHsQYanZQZQo49iDHsQYa063lk9ym6cIcmpECBs75w1n4n+S+QNnfOGs/E/wAlZvcNrvN9b4lnzL5A2u831viWfMvgndAARoAAAAAAAAAA',
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIGzvnDWfif5L5A2d84az8T/JWb3Da7zfW+JZ8y+QNr+Glwv/0ssMVfYnEu',
  'tcj2o5FyiplFBO6+gARoAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIGzvnDWfif5L6czr+zLkks6vK3ix',
  '9n7q9vMrN7ixdqx3actaZMskbhcdXtIFe7qGhMSrdqyWqzeEc8KZXHUiodnGfyJKtm/qB41VPRbvdfUeNVT0W73X1LyHITL9QPGqp6Ld7r6jxqqei3e6+pfA',
  'Mv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+',
  'o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfA',
  'Mv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+',
  'o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfA',
  'Mv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+',
  'o8aqnot3uvqXwDL9QPGqp6Ld7r6jxqqei3e6+pfAMv1A8aqnot3uvqPGqp6Ld7r6l8Ay/UDxqqei3e6+o8aqnot3uvqXwNMv11qfVr+rNWtpdKWFrvuvsTJu',
  '7qews6XQj02jHWj47vFzvxOXmpuZVUypwLVk/wBr/9k=',
].join('');

export const CARD_REASONS = [
  { code: 'unreadable', label_fr: 'Carte illisible (floue, coupée ou avec un reflet)' },
  { code: 'invalid', label_fr: 'Carte non valide (autre association ou autre document)' },
  { code: 'expired', label_fr: 'Carte expirée : envoyez la carte de l’année en cours' },
];

export const cardJpeg = () => Buffer.from(CARD_JPEG_BASE64, 'base64');

const DAY = 86400000;
const iso = (ms) => new Date(ms).toISOString();
const MAX_BYTES = 1572864;
const MAX_BODY = 2 * 1024 * 1024;
const UPLOADS_PER_HOUR = 10;

const blank = () => ({ state: 'not_required', submitted_at: null, resubmit_reason: null, requested_at: null, verified_at: null, verified_by: null, file: null, uploads: [] });

const cardOf = (u) => (u.card ??= blank());

export function seedMembershipCards(users) {
  const set = (key, patch) => {
    const u = users.find((x) => x.key === key);
    if (u) Object.assign(cardOf(u), patch);
  };
  const file = cardJpeg();
  set('attente', { state: 'missing' });
  set('attente2', { state: 'submitted', submitted_at: iso(BASE_NOW - 4 * DAY), file });
  set('attente_vieux', { state: 'requested', resubmit_reason: 'expired', requested_at: iso(BASE_NOW - 20 * DAY), submitted_at: iso(BASE_NOW - 40 * DAY), file });
  set('alice', { state: 'verified', submitted_at: iso(BASE_NOW - 90 * DAY), verified_at: iso(BASE_NOW - 89 * DAY), verified_by: 'dan', file });
  set('bruno', { state: 'submitted', submitted_at: iso(BASE_NOW - 2 * DAY), verified_at: iso(BASE_NOW - 300 * DAY), verified_by: 'dan', file });
  set('louise', { state: 'requested', resubmit_reason: 'unreadable', requested_at: iso(BASE_NOW - 1 * DAY), submitted_at: iso(BASE_NOW - 120 * DAY), file });
}

export const cardRequired = (state) => state.membershipCardRequired !== false;

export function referenceCard(state) {
  return { required: cardRequired(state), max_bytes: MAX_BYTES, max_long_side: 2048, min_short_side: 64, resubmit_reasons: CARD_REASONS };
}

export function registeredCard(state) {
  return { ...blank(), state: cardRequired(state) ? 'missing' : 'not_required' };
}

export function meCard(u) {
  const c = cardOf(u);
  return { state: c.state, submitted_at: c.submitted_at, resubmit_reason: c.resubmit_reason, requested_at: c.requested_at, verified_at: c.verified_at };
}

export function adminCard(state, u) {
  const c = cardOf(u);
  const verifier = c.verified_by ? state.users.find((x) => x.key === c.verified_by || x.id === c.verified_by) : null;
  return { ...meCard(u), verified_by_pseudonym: verifier && !verifier._erased ? verifier.pseudonym : null, file_stored: !!c.file };
}

export const cardsToReview = (state) => state.users.filter((u) => !u._erased && u.status === 'active' && cardOf(u).state === 'submitted').length;

export const cardsBytes = (state) => state.users.filter((u) => !u._erased).reduce((s, u) => s + (cardOf(u).file?.length ?? 0), 0);

export const cardFilter = (list, wanted) => (wanted ? list.filter((u) => cardOf(u).state === wanted) : list);

export function approvalError(state, u) {
  const c = cardOf(u);
  if (cardRequired(state) && (u.status === 'pending' || u.status === 'rejected') && (c.state === 'missing' || c.state === 'requested')) return { status: 409, code: 'membership_card_missing' };
  return null;
}

export function onApproved(state, u, admin) {
  const c = cardOf(u);
  if (u.status !== 'pending' && u.status !== 'rejected') return;
  if (c.state === 'submitted' || c.state === 'verified') Object.assign(c, { state: 'verified', verified_at: new Date(BASE_NOW + state.clock * 1000).toISOString(), verified_by: admin.key });
  else if (!cardRequired(state) && !c.file && (c.state === 'missing' || c.state === 'requested')) c.state = 'not_required';
}

export async function membershipCardRoutes(ctx) {
  const { p, method, state, current, req, headers, json, problem, send, auth, admin, event, now, byId, parseMultipart, jpegSize } = ctx;
  let m;
  if (p === '/me/membership-card') {
    if (!auth()) return;
    const c = cardOf(current);
    if (method === 'GET') {
      if (!c.file) return await problem(404, 'not_found');
      await send(200, c.file, { 'content-disposition': 'inline', 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer' }, 'image/jpeg');
      return;
    }
    if (method === 'PUT') {
      const stamp = BASE_NOW + state.clock * 1000;
      if (c.state === 'not_required' || (current.status !== 'pending' && current.status !== 'active')) return await problem(409, 'membership_card_not_expected');
      const raw = req.postDataBuffer();
      if (raw && raw.length > MAX_BODY) return await problem(413, 'payload_too_large');
      c.uploads = c.uploads.filter((t) => stamp - t < 3600000);
      if (c.uploads.length >= UPLOADS_PER_HOUR) return await problem(429, 'rate_limited');
      const { files } = parseMultipart(raw, headers['content-type']);
      const bytes = files.file;
      const size = jpegSize(bytes);
      if (!bytes || !size) return await problem(422, 'media_unsupported_format');
      if (bytes.length > MAX_BYTES) return await problem(422, 'media_too_large');
      if (Math.min(size.width, size.height) < 64 || Math.max(size.width, size.height) > 2048) return await problem(422, 'media_dimensions_exceeded');
      c.uploads.push(stamp);
      Object.assign(c, { state: 'submitted', submitted_at: now(), resubmit_reason: null, file: Buffer.from(bytes) });
      await json(200, meCard(current));
      return;
    }
    return;
  }
  if ((m = /^\/admin\/users\/([^/]+)\/membership-card(?:\/(verify|request))?$/.exec(p))) {
    if (!admin()) return;
    const u = byId(m[1]);
    if (!u || u._erased) return await problem(404, 'not_found');
    const c = cardOf(u);
    const action = m[2];
    if (!action && method === 'GET') {
      if (!c.file) return await problem(404, 'not_found');
      event('membership_card_viewed', 'user', u.id, {});
      await send(200, c.file, { 'content-disposition': 'inline', 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer' }, 'image/jpeg');
      return;
    }
    if (method !== 'POST') return;
    if (u.id === current.id) return await problem(403, 'forbidden');
    if (action === 'verify') {
      if (u.status !== 'active' || c.state !== 'submitted') return await problem(422, 'validation', 'La carte n’est pas à vérifier.');
      Object.assign(c, { state: 'verified', verified_at: now(), verified_by: current.key });
      event('membership_card_verified', 'user', u.id, {});
      await json(200, ctx.adminUser(u));
      return;
    }
    if (action === 'request') {
      if (u.status !== 'pending' && u.status !== 'active') return await problem(422, 'validation', 'Ce compte ne peut pas recevoir de demande.');
      if (!CARD_REASONS.some((r) => r.code === ctx.body?.reason)) return await problem(422, 'validation', 'Motif inconnu.');
      Object.assign(c, { state: 'requested', resubmit_reason: ctx.body.reason, requested_at: now() });
      event('membership_card_requested', 'user', u.id, { reason: ctx.body.reason });
      await json(200, ctx.adminUser(u));
      return;
    }
  }
}
