import { formatBytes } from '../../lib/ui/format';

function positive(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : null;
}

export function photoQuotaBytes(mediaLimits: unknown): number | null {
  return positive((mediaLimits as Record<string, unknown> | null | undefined)?.photo_quota_bytes_per_user);
}

export function videoQuotaBytes(mediaLimits: unknown): number | null {
  return positive((mediaLimits as Record<string, unknown> | null | undefined)?.video_quota_bytes_per_user);
}

export function photoQuotaLine(quota: number | null): string {
  return quota === null ? 'Quota de photos : non communiqué.' : `Quota de photos : ${formatBytes(quota)} par compte, photos en pleine taille et corbeille comprises.`;
}

export interface Usage {
  used: number;
  quota: number;
  ratio: number;
  text: string;
}

export function usageOf(used: number | null | undefined, quota: number | null): Usage | null {
  if (quota === null || typeof used !== 'number' || used < 0) return null;
  return { used, quota, ratio: Math.min(1, used / quota), text: `${formatBytes(used)} sur ${formatBytes(quota)}` };
}
