export type RecordIntent = 'edit' | 'trash';

export interface RecordPermissions {
  edit: boolean;
  trash: boolean;
}

export const intentOfKey = (key: string): RecordIntent | null => (key === 'e' ? 'edit' : key === 'Delete' ? 'trash' : null);

export type Settlement = 'wait' | 'run' | 'drop';

export function settleIntent(intent: RecordIntent, permissions: RecordPermissions | null, failed: boolean): Settlement {
  if (permissions) return permissions[intent] ? 'run' : 'drop';
  return failed ? 'drop' : 'wait';
}
