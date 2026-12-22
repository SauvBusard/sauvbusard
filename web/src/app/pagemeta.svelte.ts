import { router } from './router.svelte';

export const pageMeta = $state({ path: null as string | null, crumb: null as string | null });

export function setPageCrumb(label: string | null): void {
  pageMeta.path = router.path;
  pageMeta.crumb = label;
}

export function crumbFor(path: string): string | null {
  return pageMeta.path === path ? pageMeta.crumb : null;
}
