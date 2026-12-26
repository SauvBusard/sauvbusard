export type EntityKind = 'observation' | 'nest';

export interface MapEntity {
  key: string;
  id: string;
  kind: EntityKind;
  lat: number;
  lon: number;
  code: string;
  species?: string;
}

export type MapLayerId = 'obs' | 'nids' | 'secteurs' | 'densite';

export type Basemap = 'plan' | 'ortho';

export interface MapView {
  lng: number;
  lat: number;
  zoom: number;
}

export interface ExportMeta {
  title: string;
  filters: string;
  count: string;
  date: string;
}
