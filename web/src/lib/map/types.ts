export type EntityKind = 'observation' | 'nest';

export interface MapEntity {
  key: string;
  id: string;
  kind: EntityKind;
  lat: number;
  lon: number;
  blurred: boolean;
  code: string;
}

export type MapLayerId = 'obs' | 'nids' | 'secteurs' | 'mailles' | 'densite';

export type Basemap = 'plan' | 'ortho';

export interface MapView {
  lng: number;
  lat: number;
  zoom: number;
}

export interface BlurredCell {
  id: string;
  kind: EntityKind;
  lat: number;
  lon: number;
  keys: string[];
  code: string;
}

export interface ExportMeta {
  title: string;
  filters: string;
  count: string;
  date: string;
}
