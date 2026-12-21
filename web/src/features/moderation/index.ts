export type ReportTargetType = 'observation' | 'nest' | 'photo' | 'video' | 'user';

export interface ReportTarget {
  type: ReportTargetType;
  id: string;
  authorId?: string | null;
  label?: string;
}

export async function openReportDialog(target: ReportTarget): Promise<boolean> {
  void target;
  return false;
}

export async function toggleBlock(userId: string): Promise<boolean> {
  void userId;
  return false;
}
