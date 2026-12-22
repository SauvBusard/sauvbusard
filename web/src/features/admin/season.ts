import { formatInt } from '../../lib/ui/format';

export interface SeasonCounted {
  properties: { season_year?: number; season_nest_count?: number };
}

export function seasonHeader(features: readonly SeasonCounted[]): string {
  const year = features.find((f) => typeof f.properties.season_year === 'number')?.properties.season_year;
  return year === undefined ? 'Nids de la saison' : `Nids de la saison ${year}`;
}

export function seasonCount(feature: SeasonCounted): string {
  return formatInt(feature.properties.season_nest_count);
}
