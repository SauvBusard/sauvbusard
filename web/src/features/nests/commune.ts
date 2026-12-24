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
