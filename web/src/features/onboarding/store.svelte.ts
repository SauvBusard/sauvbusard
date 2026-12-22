import { config } from '../../app/config';
import { AUTO_KEY, autoEnabled, emptyStore, parseStore, storageKey, type Stored } from './state';

function read(key: string): string | null {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

function write(key: string, value: string): void {
  try {
    localStorage.setItem(key, value);
  } catch {
    return;
  }
}

export const onboarding = $state({
  key: null as string | null,
  data: emptyStore(),
  auto: autoEnabled(read(AUTO_KEY), config.qa),
});

export function bindAccount(userId: string | null): void {
  const key = userId ? storageKey(userId) : null;
  if (key === onboarding.key) return;
  onboarding.key = key;
  onboarding.data = key ? parseStore(read(key)) : emptyStore();
  onboarding.auto = autoEnabled(read(AUTO_KEY), config.qa);
}

export function update(change: (data: Stored) => Stored): void {
  const next = change(onboarding.data);
  if (next === onboarding.data) return;
  onboarding.data = next;
  if (onboarding.key) write(onboarding.key, JSON.stringify(next));
}

export function syncFromStorage(event: StorageEvent): void {
  if (event.key && event.key === onboarding.key) onboarding.data = parseStore(event.newValue);
}
