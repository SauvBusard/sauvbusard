use sqlx::SqlitePool;

pub async fn purge(_pool: &SqlitePool) -> Result<(), String> {
    Err("retention purge is not implemented yet".into())
}
