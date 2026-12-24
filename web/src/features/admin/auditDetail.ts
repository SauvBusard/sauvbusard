import { formatDateTime } from '../../lib/ui/format';
import { reasonLabel } from '../auth/cardLogic';
import { ROLE_LABEL, STATUS_LABEL } from './api';

export interface DetailLine {
  key: string;
  label: string;
  value: string;
}

export interface DetailContext {
  sectors?: Record<string, string>;
  reasons?: Record<string, string>;
  users?: Record<string, string>;
  action?: string;
}

const SECRET = /password|secret|token/i;
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const LABEL: Record<string, string> = {
  reason: 'Motif',
  note: 'Note',
  mode: 'Mode',
  role: 'Rôle',
  from_role: 'Ancien rôle',
  to_role: 'Nouveau rôle',
  status: 'État',
  from_status: 'Ancien état',
  sector_ids: 'Secteurs',
  sector_id: 'Secteur',
  decision: 'Décision',
  author_id: 'Auteur',
  trashed: 'Mis en corbeille',
  suspended: 'Compte suspendu',
  via: 'Origine',
  count: 'Nombre',
  name: 'Nom',
  pseudonym: 'Pseudonyme',
  membership_card: 'Carte d’adhérent',
  from: 'Avant',
  to: 'Après',
  outside_nests: 'Nids hors territoire',
  outside_observations: 'Observations hors territoire',
};

const VALUE: Record<string, Record<string, string>> = {
  mode: { anonymise: 'Anonymisation', delete: 'Suppression complète' },
  decision: { dismiss: 'Classé sans suite', trash: 'Mis en corbeille', suspend: 'Compte suspendu', trash_and_suspend: 'Corbeille et suspension' },
  via: { 'create-admin': 'Commande create-admin' },
  membership_card: { verified: 'Vérifiée', not_required: 'Non requise' },
};

export function humanise(key: string): string {
  const text = key.replace(/[_-]+/g, ' ').trim();
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : key;
}

function shortId(id: string): string {
  return `…${id.slice(-8)}`;
}

function scalar(key: string, value: string | number | boolean, ctx: DetailContext): string {
  if (typeof value === 'boolean') return value ? 'Oui' : 'Non';
  if (typeof value === 'number') return String(value);
  if (SECRET.test(key)) return '•••';
  const mapped = VALUE[key]?.[value];
  if (mapped) return mapped;
  if (/role$/.test(key) && value in ROLE_LABEL) return ROLE_LABEL[value as keyof typeof ROLE_LABEL];
  if (/status$/.test(key) && value in STATUS_LABEL) return STATUS_LABEL[value as keyof typeof STATUS_LABEL];
  if (/sector_ids?$/.test(key) && ctx.sectors?.[value]) return ctx.sectors[value]!;
  if (key === 'reason' && ctx.reasons?.[value]) return ctx.reasons[value]!;
  if (/(author|user|actor)_id$/.test(key) && ctx.users?.[value]) return ctx.users[value]!;
  if (ISO.test(value)) return formatDateTime(value);
  if (UUID.test(value) || /_ids?$/.test(key)) return shortId(value);
  return value;
}

function cardDetail(detail: Record<string, unknown> | null | undefined): DetailLine[] {
  const reason = typeof detail?.reason === 'string' ? reasonLabel(detail.reason) || detail.reason : '';
  return reason ? [{ key: 'reason', label: 'Motif', value: reason }] : [];
}

export function auditDetail(detail: Record<string, unknown> | null | undefined, ctx: DetailContext = {}): DetailLine[] {
  if (ctx.action?.startsWith('membership_card_')) return cardDetail(detail);
  const lines: DetailLine[] = [];
  for (const [key, raw] of Object.entries(detail ?? {})) {
    if (raw === null || raw === undefined || raw === '') continue;
    let value: string;
    if (Array.isArray(raw)) {
      if (!raw.length) continue;
      value = raw.map((v) => (typeof v === 'object' && v !== null ? JSON.stringify(v) : scalar(key, v as string | number | boolean, ctx))).join(', ');
    } else if (typeof raw === 'object') {
      value = JSON.stringify(raw);
    } else {
      value = scalar(key, raw as string | number | boolean, ctx);
    }
    lines.push({ key, label: LABEL[key] ?? humanise(key), value });
  }
  return lines;
}

export function detailSummary(lines: DetailLine[]): string {
  return lines.map((l) => `${l.label} : ${l.value}`).join(' · ');
}
