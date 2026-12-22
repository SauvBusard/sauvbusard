import brand from '../../styles/brand.json';

export const SPECIES_COLORS: Record<string, string> = Object.fromEntries(
  Object.entries(brand.species).map(([code, s]) => [code, s.light]),
);

export function speciesColor(code: string): string {
  return SPECIES_COLORS[code] ?? SPECIES_COLORS.unknown!;
}
