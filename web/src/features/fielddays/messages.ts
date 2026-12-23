import { ApiError } from '../../lib/api';
import { problemMessage } from '../../lib/session/problem';

export function fieldDayMessage(e: unknown): string {
  if (e instanceof ApiError && e.code === 'mfa_enrolment_required') return 'La double authentification est requise pour voir ou modifier les journées des autres membres.';
  if (e instanceof ApiError && e.status === 403) return 'Vous ne pouvez pas modifier cette journée.';
  return problemMessage(e);
}
