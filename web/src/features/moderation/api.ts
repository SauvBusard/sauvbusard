import { api } from '../../lib/api';
import type { Decision, ReportBody, ReportGroup, ReportReason, ReportStatus } from './logic';

export interface ReportPage {
  items: ReportGroup[];
  next_cursor: string | null;
}

export interface Block {
  user_id: string;
  pseudonym: string | null;
  created_at: string;
}

export const REPORT_LIMIT = 100;

export const listReportGroups = (status: ReportStatus, signal?: AbortSignal, cursor?: string) =>
  api<ReportPage>('/admin/reports', { query: { status, limit: REPORT_LIMIT, cursor }, signal });

export const resolveReports = (group: Pick<ReportGroup, 'target_type' | 'target_id'>, decision: Decision, reason: ReportReason, note: string) =>
  api<ReportGroup>('/admin/reports/resolve', {
    method: 'POST',
    body: { target_type: group.target_type, target_id: group.target_id, decision, reason, note: note.trim() === '' ? null : note.trim() },
  });

export const sendReport = (body: ReportBody) => api<unknown>('/reports', { method: 'POST', body });

export const listBlocks = () => api<Block[]>('/me/blocks');
export const putBlock = (userId: string) => api<Block>(`/me/blocks/${userId}`, { method: 'PUT' });
export const deleteBlock = (userId: string) => api<void>(`/me/blocks/${userId}`, { method: 'DELETE' });
