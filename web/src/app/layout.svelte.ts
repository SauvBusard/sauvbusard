function mq(query: string): MediaQueryList | null {
  return typeof matchMedia === 'function' ? matchMedia(query) : null;
}

const phone = mq('(max-width: 767px)');
const compact = mq('(max-width: 1279px)');

export const layout = $state({
  phone: phone?.matches ?? false,
  compact: compact?.matches ?? false,
  online: typeof navigator === 'undefined' ? true : navigator.onLine,
});

phone?.addEventListener('change', (e) => (layout.phone = e.matches));
compact?.addEventListener('change', (e) => (layout.compact = e.matches));
if (typeof window !== 'undefined') {
  window.addEventListener('online', () => (layout.online = true));
  window.addEventListener('offline', () => (layout.online = false));
}
