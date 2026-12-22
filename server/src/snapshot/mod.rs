use crate::app::AppState;
use crate::auth::extract::SnapshotUser;
use crate::config::Config;
use crate::domain::actor::Actor;
use crate::domain::reference::{
    ADULT_IDENTITIES, BREEDING_INDICES, CHICK_SEXES, Codes, FARMER_AGREEMENTS, HABITATS,
    NEST_STATUSES, NEST_TYPES, PROTECTION_METHODS, SEXES, SHEET_TYPES, SPECIES, SPECIES_META,
    TAG_STATUSES,
};
use crate::error::{ApiError, ApiResult};
use crate::exports::public::{self, Cells, NestFilter, ObsFilter};
use crate::geo;
use axum::Router;
use axum::extract::{Path as UrlPath, State};
use axum::http::{HeaderMap, HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use axum::routing::get;
use chrono::{SecondsFormat, Utc};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sqlx::{Row, SqlitePool};
use std::path::Path;
use std::time::Duration;

const CSV: &str = "text/csv";
const GEOJSON: &str = "application/geo+json";
const ATTRIBUTION: &str = "Contributeurs SauvBusard";

const FILES: [(&str, &str); 10] = [
    ("observations.csv", CSV),
    ("nests.csv", CSV),
    ("nest_visits.csv", CSV),
    ("chicks.csv", CSV),
    ("departements.csv", CSV),
    ("species.csv", CSV),
    ("codes.csv", CSV),
    ("observations.geojson", GEOJSON),
    ("sectors.geojson", GEOJSON),
    ("departements.geojson", GEOJSON),
];

struct Built {
    name: &'static str,
    media_type: &'static str,
    rows: usize,
    bytes: Vec<u8>,
}

fn text(s: &str) -> Value {
    Value::from(s)
}

fn departements_rows() -> Vec<Cells> {
    geo::departements()
        .iter()
        .map(|d| {
            vec![
                text(&d.code),
                text(&d.name),
                text(&d.region_code),
                text(&d.region_name),
            ]
        })
        .collect()
}

fn species_rows() -> Vec<Cells> {
    SPECIES_META
        .iter()
        .map(|(code, national, taxref, scientific, abbr)| {
            let label = SPECIES
                .iter()
                .find(|(c, _)| c == code)
                .map_or("", |(_, l)| *l);
            vec![
                text(code),
                national.map_or(Value::Null, text),
                taxref.map_or(Value::Null, Value::from),
                text(scientific),
                text(label),
                text(abbr),
            ]
        })
        .collect()
}

fn code_rows() -> Vec<Cells> {
    let breeding: Vec<(String, &str)> = BREEDING_INDICES
        .iter()
        .map(|(c, l)| (c.to_string(), *l))
        .collect();
    let plain = |codes: Codes| -> Vec<(String, &str)> {
        codes.iter().map(|(c, l)| (c.to_string(), *l)).collect()
    };
    let lists = [
        ("species", plain(SPECIES)),
        ("sex", plain(SEXES)),
        ("breeding_index", breeding),
        ("tag_status", plain(TAG_STATUSES)),
        ("nest_status", plain(NEST_STATUSES)),
        ("sheet_type", plain(SHEET_TYPES)),
        ("nest_type", plain(NEST_TYPES)),
        ("habitat", plain(HABITATS)),
        ("protection_method", plain(PROTECTION_METHODS)),
        ("adult_identity", plain(ADULT_IDENTITIES)),
        ("chick_sex", plain(CHICK_SEXES)),
        ("farmer_agreement", plain(FARMER_AGREEMENTS)),
    ];
    lists
        .iter()
        .flat_map(|(list, codes)| {
            codes
                .iter()
                .map(move |(c, l)| vec![text(list), text(c), text(l)])
        })
        .collect()
}

async fn sectors_geojson(pool: &SqlitePool) -> Result<(Vec<u8>, usize), sqlx::Error> {
    let rows = sqlx::query("SELECT id, name, geometry FROM sectors ORDER BY id")
        .fetch_all(pool)
        .await?;
    let features: Vec<Value> = rows
        .iter()
        .filter_map(|r| {
            let geometry: Value = serde_json::from_str(&r.get::<String, _>("geometry")).ok()?;
            Some(json!({
                "type": "Feature",
                "properties": { "id": r.get::<String, _>("id"), "name": r.get::<String, _>("name") },
                "geometry": geometry,
            }))
        })
        .collect();
    let n = features.len();
    let bytes = serde_json::to_vec(&json!({ "type": "FeatureCollection", "features": features }))
        .expect("serialize json");
    Ok((bytes, n))
}

fn departements_geojson() -> (Vec<u8>, usize) {
    let mut doc: Value = serde_json::from_str(include_str!("../../assets/departements.geojson"))
        .expect("departements asset");
    let mut n = 0;
    if let Some(features) = doc["features"].as_array_mut() {
        for f in features.iter_mut() {
            let p = &f["properties"];
            f["properties"] = json!({
                "code": p["code"],
                "name": p["name"],
                "region_code": p["region_code"],
            });
        }
        n = features.len();
    }
    (serde_json::to_vec(&doc).expect("serialize json"), n)
}

fn csv_file(name: &'static str, columns: &[&str], rows: &[Cells]) -> Built {
    Built {
        name,
        media_type: CSV,
        rows: rows.len(),
        bytes: public::csv_bytes(columns, rows),
    }
}

fn io(e: std::io::Error) -> String {
    e.to_string()
}

async fn write_atomic(dir: &Path, name: &str, bytes: &[u8]) -> Result<(), String> {
    let tmp = dir.join(format!(".{name}.tmp"));
    tokio::fs::write(&tmp, bytes).await.map_err(io)?;
    tokio::fs::rename(&tmp, dir.join(name)).await.map_err(io)
}

pub async fn generate(pool: &SqlitePool, config: &Config, out: &Path) -> Result<Value, String> {
    let salt = config
        .snapshot_salt
        .as_deref()
        .filter(|s| !s.is_empty())
        .ok_or("SNAPSHOT_SALT must be set to generate the snapshot")?;
    let grid = f64::from(config.blur_grid_m);
    let db = |e: sqlx::Error| e.to_string();
    let observations = public::observations(pool, grid, salt, &ObsFilter::default())
        .await
        .map_err(db)?;
    let nests = public::nests(
        pool,
        &Actor::anonymous(),
        grid,
        salt,
        &NestFilter::default(),
        false,
    )
    .await
    .map_err(db)?;
    let visits = public::visits(pool).await.map_err(db)?;
    let chicks = public::chicks(pool).await.map_err(db)?;
    let departements = departements_rows();
    let (sectors, sector_count) = sectors_geojson(pool).await.map_err(db)?;
    let (dep_geo, dep_count) = departements_geojson();

    let built = vec![
        csv_file("observations.csv", &public::OBS_COLUMNS, &observations),
        csv_file("nests.csv", &public::NEST_COLUMNS, &nests),
        csv_file("nest_visits.csv", &public::VISIT_COLUMNS, &visits),
        csv_file("chicks.csv", &public::CHICK_COLUMNS, &chicks),
        csv_file(
            "departements.csv",
            &["code", "name", "region_code", "region_name"],
            &departements,
        ),
        csv_file(
            "species.csv",
            &[
                "code",
                "national_code",
                "taxref_cd_nom",
                "scientific_name",
                "label_fr",
                "map_abbr",
            ],
            &species_rows(),
        ),
        csv_file("codes.csv", &["list", "code", "label_fr"], &code_rows()),
        Built {
            name: "observations.geojson",
            media_type: GEOJSON,
            rows: observations.len(),
            bytes: public::observations_geojson(&observations),
        },
        Built {
            name: "sectors.geojson",
            media_type: GEOJSON,
            rows: sector_count,
            bytes: sectors,
        },
        Built {
            name: "departements.geojson",
            media_type: GEOJSON,
            rows: dep_count,
            bytes: dep_geo,
        },
    ];

    tokio::fs::create_dir_all(out).await.map_err(io)?;
    let mut files = Vec::new();
    for b in &built {
        write_atomic(out, b.name, &b.bytes).await?;
        let sha: String = Sha256::digest(&b.bytes)
            .iter()
            .map(|x| format!("{x:02x}"))
            .collect();
        files.push(json!({
            "name": b.name,
            "media_type": b.media_type,
            "rows": b.rows,
            "bytes": b.bytes.len(),
            "sha256": sha,
        }));
    }
    let manifest = json!({
        "generated_at": Utc::now().to_rfc3339_opts(SecondsFormat::Secs, true),
        "schema_version": 1,
        "access": "members",
        "attribution": ATTRIBUTION,
        "blur_grid_m": config.blur_grid_m,
        "files": files,
    });
    let mut body = serde_json::to_vec_pretty(&manifest).expect("serialize json");
    body.push(b'\n');
    write_atomic(out, "manifest.json", &body).await?;
    Ok(manifest)
}

pub fn spawn_scheduler(state: AppState) {
    if state
        .config
        .snapshot_salt
        .as_deref()
        .is_none_or(str::is_empty)
    {
        tracing::warn!("SNAPSHOT_SALT is not set: the snapshot is not generated");
        return;
    }
    tokio::spawn(async move {
        let period = Duration::from_secs(state.config.snapshot_interval_h.max(1) * 3600);
        let mut tick = tokio::time::interval(period);
        loop {
            tick.tick().await;
            match generate(&state.pool, &state.config, &state.config.snapshot_dir).await {
                Ok(m) => tracing::info!(
                    files = m["files"].as_array().map_or(0, Vec::len),
                    "snapshot generated"
                ),
                Err(e) => tracing::error!(error = %e, "snapshot generation failed"),
            }
        }
    });
}

const CACHE_CONTROL: &str = "private, max-age=300, must-revalidate";
const DOWNLOADS_PER_MIN: u32 = 300;

fn etag_of(bytes: &[u8]) -> String {
    let hex: String = Sha256::digest(bytes)
        .iter()
        .map(|x| format!("{x:02x}"))
        .collect();
    format!("\"{hex}\"")
}

fn etag_matches(list: &str, etag: &str) -> bool {
    list.split(',')
        .map(str::trim)
        .any(|c| c == "*" || c.strip_prefix("W/").unwrap_or(c) == etag)
}

enum ByteRange {
    Full,
    Partial(usize, usize),
    Unsatisfiable,
}

fn parse_range(value: &str, len: usize) -> ByteRange {
    let Some(spec) = value.trim().strip_prefix("bytes=") else {
        return ByteRange::Full;
    };
    if spec.contains(',') {
        return ByteRange::Full;
    }
    let Some((first, last)) = spec.split_once('-') else {
        return ByteRange::Full;
    };
    let (first, last) = (first.trim(), last.trim());
    let range = if first.is_empty() {
        match last.parse::<usize>() {
            Ok(n) if n > 0 => Some((len.saturating_sub(n), len.saturating_sub(1))),
            Ok(_) => None,
            Err(_) => return ByteRange::Full,
        }
    } else {
        let Ok(start) = first.parse::<usize>() else {
            return ByteRange::Full;
        };
        let end = if last.is_empty() {
            len.saturating_sub(1)
        } else {
            match last.parse::<usize>() {
                Ok(e) if e >= start => e.min(len.saturating_sub(1)),
                _ => return ByteRange::Full,
            }
        };
        (start < len).then_some((start, end))
    };
    match range {
        Some((a, b)) if len > 0 => ByteRange::Partial(a, b),
        _ => ByteRange::Unsatisfiable,
    }
}

fn header_str(headers: &HeaderMap, name: header::HeaderName) -> Option<&str> {
    headers.get(name).and_then(|v| v.to_str().ok())
}

async fn serve_file(
    State(state): State<AppState>,
    SnapshotUser(actor): SnapshotUser,
    UrlPath(name): UrlPath<String>,
    req_headers: HeaderMap,
) -> ApiResult<Response> {
    state
        .limiter
        .check(
            &format!("snapshot:{}", actor.id),
            DOWNLOADS_PER_MIN,
            Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)?;
    let media_type = if name == "manifest.json" {
        "application/json"
    } else {
        FILES
            .iter()
            .find(|(n, _)| *n == name)
            .map(|(_, m)| *m)
            .ok_or_else(ApiError::not_found)?
    };
    let bytes = tokio::fs::read(state.config.snapshot_dir.join(&name))
        .await
        .map_err(|_| ApiError::not_found())?;
    let content_type = if media_type.starts_with("text/") {
        format!("{media_type}; charset=utf-8")
    } else {
        media_type.to_string()
    };
    let etag = etag_of(&bytes);
    let len = bytes.len();

    let not_modified =
        header_str(&req_headers, header::IF_NONE_MATCH).is_some_and(|v| etag_matches(v, &etag));
    let stale_if_range =
        header_str(&req_headers, header::IF_RANGE).is_some_and(|v| v.trim() != etag);
    let range = if not_modified || stale_if_range {
        ByteRange::Full
    } else {
        header_str(&req_headers, header::RANGE).map_or(ByteRange::Full, |v| parse_range(v, len))
    };

    let mut res = match (not_modified, range) {
        (true, _) => StatusCode::NOT_MODIFIED.into_response(),
        (_, ByteRange::Partial(a, b)) => {
            let mut r = (StatusCode::PARTIAL_CONTENT, bytes[a..=b].to_vec()).into_response();
            if let Ok(v) = HeaderValue::from_str(&format!("bytes {a}-{b}/{len}")) {
                r.headers_mut().insert(header::CONTENT_RANGE, v);
            }
            r
        }
        (_, ByteRange::Unsatisfiable) => {
            let mut r = StatusCode::RANGE_NOT_SATISFIABLE.into_response();
            if let Ok(v) = HeaderValue::from_str(&format!("bytes */{len}")) {
                r.headers_mut().insert(header::CONTENT_RANGE, v);
            }
            r
        }
        (_, ByteRange::Full) => (StatusCode::OK, bytes).into_response(),
    };
    let status = res.status();
    if status.is_success() {
        let mut conn = state.pool.acquire().await?;
        crate::domain::store::audit(&mut conn, &actor, "export", &format!("snapshot/{name}"))
            .await?;
    }
    let headers = res.headers_mut();
    if status.is_success()
        && let Ok(v) = HeaderValue::from_str(&content_type)
    {
        headers.insert(header::CONTENT_TYPE, v);
    }
    if let Ok(v) = HeaderValue::from_str(&etag) {
        headers.insert(header::ETAG, v);
    }
    headers.insert(
        header::CACHE_CONTROL,
        HeaderValue::from_static(CACHE_CONTROL),
    );
    headers.insert(header::ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    headers.insert(
        header::VARY,
        HeaderValue::from_static("Authorization, Origin"),
    );
    Ok(res)
}

pub fn router() -> Router<AppState> {
    Router::new().route("/snapshot/{*path}", get(serve_file))
}
