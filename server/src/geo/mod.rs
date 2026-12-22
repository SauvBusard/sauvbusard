mod blur;
mod polygon;

pub use blur::{blur, round5};
pub use polygon::{MultiPolygon, parse_geometry};

use serde_json::Value;
use sqlx::SqliteConnection;
use std::sync::OnceLock;

pub struct Departement {
    pub code: String,
    pub name: String,
    pub region_code: String,
    pub region_name: String,
    pub shape: MultiPolygon,
}

static DEPARTEMENTS: OnceLock<Vec<Departement>> = OnceLock::new();

pub fn departements() -> &'static [Departement] {
    DEPARTEMENTS.get_or_init(|| {
        let raw: Value = serde_json::from_str(include_str!("../../assets/departements.geojson"))
            .expect("departements asset");
        raw["features"]
            .as_array()
            .expect("features")
            .iter()
            .filter_map(|f| {
                let p = &f["properties"];
                Some(Departement {
                    code: p["code"].as_str()?.to_string(),
                    name: p["name"].as_str()?.to_string(),
                    region_code: p["region_code"].as_str()?.to_string(),
                    region_name: p["region_name"].as_str()?.to_string(),
                    shape: parse_geometry(&f["geometry"]).ok()?,
                })
            })
            .collect()
    })
}

pub fn locate_departement(lat: f64, lon: f64) -> Option<&'static Departement> {
    departements().iter().find(|d| d.shape.contains(lon, lat))
}

pub struct Placement {
    pub region_code: Option<String>,
    pub departement_code: Option<String>,
    pub sector_id: Option<String>,
}

pub async fn locate_sector(
    conn: &mut SqliteConnection,
    lat: f64,
    lon: f64,
) -> Result<Option<String>, sqlx::Error> {
    let rows: Vec<(String, String)> = sqlx::query_as(
        "SELECT id, geometry FROM sectors WHERE min_lon <= ?1 AND max_lon >= ?1 AND min_lat <= ?2 AND max_lat >= ?2 ORDER BY created_at, id",
    )
    .bind(lon)
    .bind(lat)
    .fetch_all(conn)
    .await?;
    for (id, geometry) in rows {
        let Ok(v) = serde_json::from_str::<Value>(&geometry) else {
            continue;
        };
        if parse_geometry(&v).is_ok_and(|g| g.contains(lon, lat)) {
            return Ok(Some(id));
        }
    }
    Ok(None)
}

pub async fn place(
    conn: &mut SqliteConnection,
    lat: f64,
    lon: f64,
) -> Result<Placement, sqlx::Error> {
    let dep = locate_departement(lat, lon);
    Ok(Placement {
        region_code: dep.map(|d| d.region_code.clone()),
        departement_code: dep.map(|d| d.code.clone()),
        sector_id: locate_sector(conn, lat, lon).await?,
    })
}

pub fn blur_columns(vals: &mut serde_json::Map<String, Value>, grid_m: f64) {
    let at = |k: &str| vals.get(k).and_then(Value::as_f64).unwrap_or(0.0);
    let (lat, lon) = blur(at("lat"), at("lon"), grid_m);
    vals.insert("blur_lat".into(), Value::from(lat));
    vals.insert("blur_lon".into(), Value::from(lon));
}

pub async fn sync_blur(pool: &sqlx::SqlitePool, grid_m: f64) -> Result<(), sqlx::Error> {
    let mut tx = pool.begin_with("BEGIN IMMEDIATE").await?;
    let stored: Option<f64> = sqlx::query_scalar("SELECT grid_m FROM blur_state WHERE id = 1")
        .fetch_optional(&mut *tx)
        .await?;
    let all = stored != Some(grid_m);
    for table in ["observations", "nests"] {
        let filter = if all {
            ""
        } else {
            " WHERE blur_lat IS NULL OR blur_lon IS NULL"
        };
        let rows: Vec<(String, f64, f64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!(
            "SELECT id, lat, lon FROM {table}{filter}"
        )))
        .fetch_all(&mut *tx)
        .await?;
        for (id, lat, lon) in rows {
            let (blat, blon) = blur(lat, lon, grid_m);
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {table} SET blur_lat = ?, blur_lon = ? WHERE id = ?"
            )))
            .bind(blat)
            .bind(blon)
            .bind(&id)
            .execute(&mut *tx)
            .await?;
        }
    }
    sqlx::query(
        "INSERT INTO blur_state (id, grid_m) VALUES (1, ?) ON CONFLICT(id) DO UPDATE SET grid_m = excluded.grid_m",
    )
    .bind(grid_m)
    .execute(&mut *tx)
    .await?;
    tx.commit().await
}

pub fn haversine_m(lat1: f64, lon1: f64, lat2: f64, lon2: f64) -> f64 {
    let r = 6_371_000.0;
    let (p1, p2) = (lat1.to_radians(), lat2.to_radians());
    let dphi = (lat2 - lat1).to_radians();
    let dl = (lon2 - lon1).to_radians();
    let a = (dphi / 2.0).sin().powi(2) + p1.cos() * p2.cos() * (dl / 2.0).sin().powi(2);
    2.0 * r * a.sqrt().asin()
}

pub async fn recompute_sectors(conn: &mut SqliteConnection) -> Result<(), sqlx::Error> {
    for table in ["observations", "nests"] {
        let rows: Vec<(String, f64, f64, Option<String>)> = sqlx::query_as(sqlx::AssertSqlSafe(
            format!("SELECT id, lat, lon, sector_id FROM {table}"),
        ))
        .fetch_all(&mut *conn)
        .await?;
        for (id, lat, lon, current) in rows {
            let wanted = locate_sector(conn, lat, lon).await?;
            if wanted != current {
                let seq = crate::db::next_seq(conn).await?;
                sqlx::query(sqlx::AssertSqlSafe(format!(
                    "UPDATE {table} SET sector_id = ?, seq = ? WHERE id = ?"
                )))
                .bind(&wanted)
                .bind(seq)
                .bind(&id)
                .execute(&mut *conn)
                .await?;
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn locates_nancy_in_54() {
        let d = locate_departement(48.69, 6.18).expect("dept");
        assert_eq!(d.code, "54");
        assert_eq!(d.region_code, "44");
    }

    #[test]
    fn locates_bar_le_duc_in_55_and_epinal_in_88() {
        assert_eq!(locate_departement(48.77, 5.16).expect("dept").code, "55");
        assert_eq!(locate_departement(48.17, 6.45).expect("dept").code, "88");
    }

    #[test]
    fn outside_france_is_none() {
        assert!(locate_departement(51.5, -0.12).is_none());
    }

    #[test]
    fn blur_is_idempotent_and_on_grid() {
        let (a, b) = blur(48.69012, 6.18234, 5000.0);
        let (c, d) = blur(a, b, 5000.0);
        assert_eq!((a, b), (c, d));
        assert!((a - 48.69012).abs() < 0.05);
    }
}
