const base = import.meta.env.BASE_URL;

function resolveBase(url: string): string {
  const abs = new URL(url, new URL(base, window.location.origin));
  const text = abs.toString();
  return text.endsWith('/') ? text : `${text}/`;
}

export const config = {
  base,
  snapshotUrl: () => resolveBase(import.meta.env.VITE_SNAPSHOT_URL ?? (import.meta.env.DEV ? '/snapshot/' : '')),
  mapStyleUrl: import.meta.env.VITE_MAP_STYLE_URL ?? 'https://tiles.openfreemap.org/styles/liberty',
  codeUrl: import.meta.env.VITE_CODE_URL ?? 'https://github.com/SauvBusard/sauvbusard',
  publicUrl: (file: string) => `${base}${file}`,
  apiUrl: (import.meta.env.VITE_API_URL ?? '/api/v1').replace(/\/$/, ''),
  pagesUrl: (import.meta.env.VITE_PAGES_URL ?? 'https://sauvbusard.github.io/sauvbusard').replace(/\/$/, ''),
  qa: import.meta.env.VITE_QA === 'true',
  dev: import.meta.env.DEV,
};

export const SQL_ROW_LIMIT = 100_000;
