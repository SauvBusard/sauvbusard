import { gradeAtLeast } from '../../lib/session/grades';
import type { Me } from '../../lib/session/types';

export const canSeeEffort = (me: Me | null | undefined): boolean =>
  !!me && (gradeAtLeast(me, 'data_manager') || (me.role !== 'observer' && me.coordinator_sector_ids.length > 0));
