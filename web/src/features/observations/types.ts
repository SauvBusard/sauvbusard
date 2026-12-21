export interface PhotoRef {
  id: string;
  width: number;
  height: number;
  url_thumb: string;
  url_full: string;
  under_review: boolean;
}

export interface VideoRef {
  id: string;
  status: 'uploading' | 'ready';
  duration_ms: number | null;
  url_poster_thumb: string;
  under_review: boolean;
}

export type ObsRow = {
  id: string;
  observed_at: string;
  species: string;
  sex: string;
  breeding_index: number;
  tag_status: string;
  wing_tag_code: string | null;
  ring_number: string | null;
  melanistic: boolean;
  count: number;
  lat: number;
  lon: number;
  location_precision: 'exact' | 'blurred';
  sensitive: boolean;
  departement_code: string | null;
  sector_id: string | null;
  nest_id: string | null;
  author_id: string | null;
  author_pseudonym: string | null;
  author_hidden: boolean;
  under_review: boolean;
  photo_count: number;
  video_count: number;
  votes_up: number;
  votes_down: number;
  score: number;
  created_at: string | null;
  updated_at: string;
  notes: string;
};

export type ObsDetail = ObsRow & {
  location_source: string | null;
  gps_accuracy_m: number | null;
  my_vote: -1 | 1 | null;
  photos: PhotoRef[];
  videos: VideoRef[];
  possible_duplicate_ids: string[];
};

export interface VoteSummary {
  observation_id: string;
  votes_up: number;
  votes_down: number;
  score: number;
  my_vote: -1 | 1 | null;
  counted: boolean;
}
