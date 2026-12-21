import { describe, expect, it } from 'vitest';
import { DEFAULT_LIMITS } from './limits';
import { bitrateLadder, clampStart, defaultWindow, formatClock, localVideoError, planVideoSize, posterTime, windowAt } from './videoPlan';

describe('planVideoSize', () => {
  it('fits landscape 4K inside 1920x1080 with even sides', () => {
    expect(planVideoSize(3840, 2160, DEFAULT_LIMITS)).toEqual({ width: 1920, height: 1080 });
  });
  it('fits portrait inside the same frame', () => {
    expect(planVideoSize(2160, 3840, DEFAULT_LIMITS)).toEqual({ width: 1080, height: 1920 });
  });
  it('never upscales and keeps even sides', () => {
    expect(planVideoSize(641, 359, DEFAULT_LIMITS)).toEqual({ width: 640, height: 358 });
  });
  it('limits by the short side too', () => {
    const out = planVideoSize(1920, 1440, DEFAULT_LIMITS);
    expect(out.height).toBeLessThanOrEqual(1080);
    expect(out.width).toBeLessThanOrEqual(1920);
  });
});

describe('window', () => {
  it('starts at zero and covers at most 30 s', () => {
    expect(defaultWindow(45, 30)).toEqual({ start: 0, end: 30 });
    expect(defaultWindow(12, 30)).toEqual({ start: 0, end: 12 });
  });
  it('clamps the start so the window stays inside the clip', () => {
    expect(clampStart(20, 45, 30)).toBe(15);
    expect(clampStart(-3, 45, 30)).toBe(0);
    expect(windowAt(10, 45, 30)).toEqual({ start: 10, end: 40 });
    expect(windowAt(10, 20, 30)).toEqual({ start: 0, end: 20 });
  });
  it('formats clock and poster time', () => {
    expect(formatClock(30)).toBe('0:30');
    expect(formatClock(75)).toBe('1:15');
    expect(posterTime(10)).toBe(1);
    expect(posterTime(1.2)).toBe(0.6);
  });
  it('refuses clips shorter than one second and lowers the bitrate step by step', () => {
    expect(localVideoError(0.8, DEFAULT_LIMITS)).toBe('video_too_short');
    expect(localVideoError(1, DEFAULT_LIMITS)).toBeNull();
    expect(bitrateLadder(3_000_000)).toEqual([3_000_000, 2_250_000, 1_500_000]);
  });
});
