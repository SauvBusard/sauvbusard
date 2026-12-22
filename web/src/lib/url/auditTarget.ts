export const AUDIT_TARGET_TYPES = ['observation', 'nest', 'export'] as const;
export type AuditTargetType = (typeof AUDIT_TARGET_TYPES)[number];

export interface AuditTarget {
  type: AuditTargetType | '';
  id: string;
}

export const AUDIT_TABS = ['actions', 'acces'] as const;
export type AuditTab = (typeof AUDIT_TABS)[number];

const isType = (value: string | null | undefined): value is AuditTargetType => (AUDIT_TARGET_TYPES as readonly string[]).includes(value ?? '');

export function targetFromParams(params: URLSearchParams): AuditTarget {
  const type = params.get('cible');
  if (!isType(type)) return { type: '', id: '' };
  return { type, id: params.get('cibleid')?.trim() ?? '' };
}

export function targetToParams(target: AuditTarget): { cible: string | null; cibleid: string | null } {
  if (!target.type) return { cible: null, cibleid: null };
  return { cible: target.type, cibleid: target.id.trim() || null };
}

export function targetQuery(target: AuditTarget): { entity_type: string | null; entity_id: string | null } {
  if (!target.type) return { entity_type: null, entity_id: null };
  return { entity_type: target.type, entity_id: target.id.trim() || null };
}

export function tabFromParams(params: URLSearchParams): AuditTab {
  return params.get('journal') === 'acces' ? 'acces' : 'actions';
}

export function auditLink(type: Exclude<AuditTargetType, 'export'>, id: string): string {
  const search = new URLSearchParams({ journal: 'acces', cible: type, cibleid: id });
  return `/admin/journal?${search.toString()}`;
}

export function targetScope(target: AuditTarget): string | null {
  if (!target.type) return null;
  return target.id.trim() ? `${target.type} ${target.id.trim()}` : target.type;
}
