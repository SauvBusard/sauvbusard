export const AUDIT_TABS = ['actions', 'telechargements'] as const;
export type AuditTab = (typeof AUDIT_TABS)[number];

export function tabFromParams(params: URLSearchParams): AuditTab {
  return params.get('journal') === 'telechargements' ? 'telechargements' : 'actions';
}
