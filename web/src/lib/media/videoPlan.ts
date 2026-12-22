import type { MediaLimits } from './limits';

export interface Window {
  start: number;
  end: number;
}

export function planVideoSize(width: number, height: number, limits: Pick<MediaLimits, 'video_max_long_side' | 'video_max_short_side'>): { width: number; height: number } {
  const long = Math.max(width, height);
  const short = Math.min(width, height);
  const scale = Math.min(1, limits.video_max_long_side / long, limits.video_max_short_side / short);
  const even = (n: number) => Math.max(2, Math.floor((n * scale) / 2) * 2);
  return { width: even(width), height: even(height) };
}

export function defaultWindow(duration: number, maxSeconds: number): Window {
  return { start: 0, end: Math.min(duration, maxSeconds) };
}

export function clampStart(start: number, duration: number, length: number): number {
  return Math.min(Math.max(0, start), Math.max(0, duration - length));
}

export function windowAt(start: number, duration: number, maxSeconds: number): Window {
  const length = Math.min(duration, maxSeconds);
  const s = clampStart(start, duration, length);
  return { start: s, end: s + length };
}

export function formatClock(seconds: number): string {
  const total = Math.max(0, Math.round(seconds));
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}

export function posterTime(duration: number): number {
  return Math.min(1, duration / 2);
}

export function bitrateLadder(target: number): number[] {
  return [target, Math.round(target * 0.75), Math.round(target * 0.5)];
}

export function localVideoError(duration: number, limits: Pick<MediaLimits, 'video_min_duration_ms'>): 'video_too_short' | null {
  return duration * 1000 < limits.video_min_duration_ms ? 'video_too_short' : null;
}
