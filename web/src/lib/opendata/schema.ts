export interface TableDef {
  name: string;
  file: string;
  columns: [string, string][];
}

const cols = (spec: string): [string, string][] =>
  spec.split(',').map((item) => {
    const [name, type] = item.trim().split(':');
    return [name!, type!];
  });

export const TABLES: TableDef[] = [
  {
    name: 'observations',
    file: 'observations.csv',
    columns: cols(
      'obs_id:VARCHAR,observed_on:DATE,year:INTEGER,iso_week:INTEGER,species:VARCHAR,sex:VARCHAR,breeding_index:INTEGER,tag_status:VARCHAR,wing_tag_code:VARCHAR,ring_number:VARCHAR,melanistic:BOOLEAN,count:INTEGER,lat:DOUBLE,lon:DOUBLE,location_precision:VARCHAR,region_code:VARCHAR,departement_code:VARCHAR,sector_id:VARCHAR,nest_id:VARCHAR,observer_pid:VARCHAR,votes_up:INTEGER,votes_down:INTEGER,score:DOUBLE,photo_count:INTEGER',
    ),
  },
  {
    name: 'nests',
    file: 'nests.csv',
    columns: cols(
      'nest_id:VARCHAR,season_year:INTEGER,species:VARCHAR,sheet_type:VARCHAR,nest_type:VARCHAR,status:VARCHAR,lat:DOUBLE,lon:DOUBLE,region_code:VARCHAR,departement_code:VARCHAR,sector_id:VARCHAR,pair_found_on:DATE,nest_found_on:DATE,first_visit_on:DATE,laying_estimated_on:DATE,fledging_on:DATE,harvest_on:DATE,harvest_precision:VARCHAR,brood_stage_first_visit:VARCHAR,drone_used:BOOLEAN,drone_flights:INTEGER,eggs_count:INTEGER,laying_code:VARCHAR,eggs_unhatched:INTEGER,chicks_max:INTEGER,chicks_dead_in_nest:INTEGER,chicks_missing:INTEGER,chicks_ringed:INTEGER,fledged_before_harvest:INTEGER,fledged_after_harvest:INTEGER,fledged_total:INTEGER,fledged_ringed:INTEGER,dead_after_fledging:INTEGER,habitat:VARCHAR,protection_method:VARCHAR,stakes:BOOLEAN,protection_installed_on:DATE,protection_removed_on:DATE,protection_moves_count:INTEGER,protection_moves_total_m:INTEGER,male_identity:VARCHAR,male_tag_code:VARCHAR,male_ring:VARCHAR,male_melanistic:BOOLEAN,female_identity:VARCHAR,female_tag_code:VARCHAR,female_ring:VARCHAR,female_melanistic:BOOLEAN,farmer_agreement:VARCHAR,observer_pid:VARCHAR',
    ),
  },
  {
    name: 'nest_visits',
    file: 'nest_visits.csv',
    columns: cols('visit_id:VARCHAR,nest_id:VARCHAR,visited_on:DATE,eggs_seen:INTEGER,chicks_seen:INTEGER'),
  },
  {
    name: 'chicks',
    file: 'chicks.csv',
    columns: cols(
      'chick_id:VARCHAR,nest_id:VARCHAR,ring_number:VARCHAR,sex:VARCHAR,weight_g:INTEGER,wing_mm:INTEGER,ringed_on:DATE,age_days:INTEGER,birth_on:DATE',
    ),
  },
  {
    name: 'departements',
    file: 'departements.csv',
    columns: cols('code:VARCHAR,name:VARCHAR,region_code:VARCHAR,region_name:VARCHAR'),
  },
  {
    name: 'species',
    file: 'species.csv',
    columns: cols('code:VARCHAR,national_code:VARCHAR,taxref_cd_nom:INTEGER,scientific_name:VARCHAR,label_fr:VARCHAR,map_abbr:VARCHAR'),
  },
  {
    name: 'codes',
    file: 'codes.csv',
    columns: cols('list:VARCHAR,code:VARCHAR,label_fr:VARCHAR'),
  },
];

export function createTableSql(table: TableDef, virtualFile: string): string {
  const columns = table.columns.map(([name, type]) => `'${name}': '${type}'`).join(', ');
  return `CREATE OR REPLACE TABLE ${table.name} AS SELECT * FROM read_csv('${virtualFile}', header = true, columns = {${columns}}, dateformat = '%Y-%m-%d')`;
}

export interface SnapshotManifest {
  generated_at: string;
  schema_version: number;
  licence: string;
  attribution: string;
  blur_grid_m: number;
  files: { name: string; media_type: string; rows: number; bytes: number; sha256: string }[];
}
