import { fullReference } from '../../lib/table/reference.svelte';

export async function communeNameOf(insee: string | null | undefined): Promise<string | null> {
  if (!insee) return null;
  try {
    const { communeLabel, loadGazetteer } = await import('../entry/places');
    const commune = (await loadGazetteer()).byInsee(insee);
    return commune ? communeLabel(commune) : null;
  } catch {
    return null;
  }
}

export function departementLabel(code: string | null | undefined): string {
  if (!code) return '–';
  const ref = fullReference.value?.departements.find((d) => d.code === code);
  const name = ref?.name ?? ref?.label_fr;
  return name ? `${name} (${code})` : code;
}
