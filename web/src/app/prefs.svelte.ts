export type ThemePref = 'system' | 'light' | 'dark';
export type Density = 'compact' | 'standard' | 'comfortable';
export type MotionPref = 'system' | 'reduce' | 'full';
export type SidebarChoice = '1' | '0' | '';

function read<T extends string>(key: string, allowed: readonly T[], fallback: T): T {
  try {
    const v = localStorage.getItem(key) as T | null;
    return v && allowed.includes(v) ? v : fallback;
  } catch {
    return fallback;
  }
}

function write(key: string, value: string): void {
  try {
    localStorage.setItem(key, value);
  } catch {
    return;
  }
}

const media = typeof matchMedia === 'function' ? matchMedia('(prefers-color-scheme: dark)') : null;

export const prefs = $state({
  theme: read<ThemePref>('sb.theme', ['system', 'light', 'dark'], 'system'),
  density: read<Density>('sb.density', ['compact', 'standard', 'comfortable'], 'standard'),
  shortcuts: read<'on' | 'off'>('sb.shortcuts', ['on', 'off'], 'on') === 'on',
  motion: read<MotionPref>('sb.motion', ['system', 'reduce', 'full'], 'system'),
  sidebar: read<'1' | '0' | ''>('sb.u.sidebar', ['1', '0', ''], '') as SidebarChoice,
  systemDark: media?.matches ?? false,
});

media?.addEventListener('change', (e) => {
  prefs.systemDark = e.matches;
  applyPrefs();
});

export function resolvedTheme(): 'light' | 'dark' {
  return prefs.theme === 'system' ? (prefs.systemDark ? 'dark' : 'light') : prefs.theme;
}

export function applyPrefs(): void {
  const root = document.documentElement;
  root.dataset.theme = resolvedTheme();
  root.dataset.density = prefs.density;
  if (prefs.motion === 'system') delete root.dataset.motion;
  else root.dataset.motion = prefs.motion;
}

export function setTheme(theme: ThemePref): void {
  prefs.theme = theme;
  write('sb.theme', theme);
  applyPrefs();
}

export function toggleTheme(): void {
  setTheme(resolvedTheme() === 'dark' ? 'light' : 'dark');
}

export function setDensity(density: Density): void {
  prefs.density = density;
  write('sb.density', density);
  applyPrefs();
}

export function setShortcuts(on: boolean): void {
  prefs.shortcuts = on;
  write('sb.shortcuts', on ? 'on' : 'off');
}

export function setMotion(motion: MotionPref): void {
  prefs.motion = motion;
  write('sb.motion', motion);
  applyPrefs();
}

export function sidebarCollapsed(phone: boolean, compact: boolean, choice: SidebarChoice): boolean {
  if (phone) return false;
  return choice === '' ? compact : choice === '1';
}

export function setSidebarCollapsed(collapsed: boolean): void {
  prefs.sidebar = collapsed ? '1' : '0';
  write('sb.u.sidebar', prefs.sidebar);
}
