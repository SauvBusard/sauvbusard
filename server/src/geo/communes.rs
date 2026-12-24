use serde_json::{Value, json};
use sqlx::SqlitePool;
use std::sync::OnceLock;
use std::time::Duration;

pub const MAX_COMMUNES: usize = 300;

#[derive(Debug)]
pub enum CommuneError {
    Unavailable,
    Unknown(String),
}

fn http() -> &'static reqwest::Client {
    static CLIENT: OnceLock<reqwest::Client> = OnceLock::new();
    CLIENT.get_or_init(|| {
        reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .connect_timeout(Duration::from_secs(4))
            .timeout(Duration::from_secs(10))
            .user_agent("SauvBusard-server")
            .build()
            .expect("http client")
    })
}

pub fn valid_code(code: &str) -> bool {
    code.len() == 5
        && code
            .bytes()
            .all(|b| b.is_ascii_digit() || b == b'A' || b == b'B')
}

fn encode(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

async fn get_json(url: &str) -> Result<Option<Value>, CommuneError> {
    let res = http().get(url).send().await.map_err(|e| {
        tracing::warn!(error = %e, "geo api unreachable");
        CommuneError::Unavailable
    })?;
    if res.status() == reqwest::StatusCode::NOT_FOUND {
        return Ok(None);
    }
    if !res.status().is_success() {
        tracing::warn!(status = %res.status(), "geo api error");
        return Err(CommuneError::Unavailable);
    }
    let bytes = res.bytes().await.map_err(|_| CommuneError::Unavailable)?;
    serde_json::from_slice(&bytes)
        .map(Some)
        .map_err(|_| CommuneError::Unavailable)
}

pub async fn search(base: &str, query: &str) -> Result<Vec<Value>, CommuneError> {
    let q = query.trim();
    let base = base.trim_end_matches('/');
    let filter = if q.len() == 5 && q.bytes().all(|b| b.is_ascii_digit()) {
        format!("codePostal={q}")
    } else if q.chars().count() >= 2 {
        format!("nom={}&boost=population", encode(q))
    } else {
        return Ok(Vec::new());
    };
    let url = format!("{base}/communes?{filter}&fields=nom,code,codesPostaux,departement&limit=20");
    let raw = get_json(&url).await?.unwrap_or(Value::Null);
    Ok(raw
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|c| {
            let code = c["code"].as_str().filter(|c| valid_code(c))?;
            Some(json!({
                "code": code,
                "name": c["nom"].as_str()?,
                "postal_codes": c["codesPostaux"],
                "departement_code": c["departement"]["code"],
                "departement_name": c["departement"]["nom"],
            }))
        })
        .collect())
}

pub struct Boundary {
    pub code: String,
    pub name: String,
    pub geometry: Value,
}

async fn cached(pool: &SqlitePool, code: &str) -> Result<Option<Boundary>, sqlx::Error> {
    let row: Option<(String, String)> =
        sqlx::query_as("SELECT name, geometry FROM geo_communes WHERE code = ?")
            .bind(code)
            .fetch_optional(pool)
            .await?;
    Ok(row.and_then(|(name, g)| {
        Some(Boundary {
            code: code.to_string(),
            name,
            geometry: serde_json::from_str(&g).ok()?,
        })
    }))
}

async fn fetch(base: &str, code: &str) -> Result<Boundary, CommuneError> {
    let url = format!(
        "{}/communes/{code}?fields=nom,code,contour&format=geojson&geometry=contour",
        base.trim_end_matches('/')
    );
    let feature = get_json(&url)
        .await?
        .ok_or_else(|| CommuneError::Unknown(code.to_string()))?;
    let geometry = feature["geometry"].clone();
    if crate::geo::parse_geometry(&geometry).is_err() {
        return Err(CommuneError::Unavailable);
    }
    let name = feature["properties"]["nom"]
        .as_str()
        .unwrap_or(code)
        .to_string();
    Ok(Boundary {
        code: code.to_string(),
        name,
        geometry,
    })
}

pub async fn boundaries(
    pool: &SqlitePool,
    base: &str,
    codes: &[String],
) -> Result<Vec<Boundary>, CommuneError> {
    let mut found = Vec::new();
    let mut missing = Vec::new();
    for code in codes {
        if !valid_code(code) {
            return Err(CommuneError::Unknown(code.clone()));
        }
        match cached(pool, code).await.map_err(|e| {
            tracing::error!(error = %e, "commune cache");
            CommuneError::Unavailable
        })? {
            Some(b) => found.push(b),
            None => missing.push(code.clone()),
        }
    }
    for batch in missing.chunks(6) {
        let mut set = tokio::task::JoinSet::new();
        for code in batch {
            let (base, code) = (base.to_string(), code.clone());
            set.spawn(async move { fetch(&base, &code).await });
        }
        while let Some(res) = set.join_next().await {
            let b = res.map_err(|_| CommuneError::Unavailable)??;
            let _ = sqlx::query(
                "INSERT INTO geo_communes (code, name, geometry, fetched_at) VALUES (?, ?, ?, ?)
                 ON CONFLICT(code) DO UPDATE SET name = excluded.name, geometry = excluded.geometry, fetched_at = excluded.fetched_at",
            )
            .bind(&b.code)
            .bind(&b.name)
            .bind(b.geometry.to_string())
            .bind(crate::domain::time::now())
            .execute(pool)
            .await;
            found.push(b);
        }
    }
    let order = |c: &str| codes.iter().position(|x| x == c).unwrap_or(usize::MAX);
    found.sort_by_key(|b| order(&b.code));
    Ok(found)
}
