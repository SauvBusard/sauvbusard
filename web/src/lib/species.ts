export const SPECIES_COLORS: Record<string, string> = {
  pygargus: '#1f77b4',
  cyaneus: '#2ca02c',
  aeruginosus: '#d62728',
  macrourus: '#9467bd',
  maillardi: '#8c564b',
  unknown: '#7f7f7f',
};

export function speciesColor(code: string): string {
  return SPECIES_COLORS[code] ?? SPECIES_COLORS.unknown!;
}
