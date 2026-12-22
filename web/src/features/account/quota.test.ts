import { describe, expect, it } from 'vitest';
import { photoQuotaBytes, photoQuotaLine, usageOf, videoQuotaBytes } from './quota';
import { ApiError } from '../../lib/session/problem';

describe('quotas', () => {
  it('reads the photo limit only when it is a positive number', () => {
    expect(photoQuotaBytes({ photo_quota_bytes_per_user: 2147483648 })).toBe(2147483648);
    expect(photoQuotaBytes({})).toBeNull();
    expect(photoQuotaBytes(undefined)).toBeNull();
    expect(photoQuotaBytes({ photo_quota_bytes_per_user: 0 })).toBeNull();
    expect(videoQuotaBytes({ video_quota_bytes_per_user: 536870912 })).toBe(536870912);
  });

  it('describes the limit, or its absence', () => {
    expect(photoQuotaLine(2147483648)).toContain('2');
    expect(photoQuotaLine(2147483648)).toContain('Gio');
    expect(photoQuotaLine(null)).toBe('Quota de photos : non communiqué.');
  });

  it('computes a usage ratio capped at one', () => {
    expect(usageOf(512 * 1024 * 1024, 1024 * 1024 * 1024)).toMatchObject({ ratio: 0.5 });
    expect(usageOf(3, 2)?.ratio).toBe(1);
    expect(usageOf(undefined, 2)).toBeNull();
    expect(usageOf(1, null)).toBeNull();
    expect(usageOf(10 * 1024 * 1024, photoQuotaBytes({ photo_quota_bytes_per_user: 50 * 1024 * 1024 }))?.ratio).toBeCloseTo(0.2);
  });

  it('turns a 409 photo_quota_exceeded into a French message', () => {
    const error = new ApiError(409, { type: 'about:blank', title: 'x', status: 409, code: 'photo_quota_exceeded' });
    expect(error.message).toContain('Quota de photos atteint');
  });
});
