use sauvbusard_server::auth::password;
use sauvbusard_server::db;
use sqlx::SqlitePool;

async fn old_database(dir: &std::path::Path) -> SqlitePool {
    let pool = db::connect(&format!("sqlite://{}/old.db", dir.display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(2, &pool)
        .await
        .expect("migrate to 0002");
    pool
}

async fn insert_old_data(pool: &SqlitePool) {
    let hash = password::hash("fixture-password-1".into())
        .await
        .expect("hash");
    for (id, email, pseudonym, role) in [
        ("u-admin", "admin@example.test", "Admin_Test", "admin"),
        ("u-alice", "alice@example.test", "alice_test", "observer"),
        ("u-bob", "bob@example.test", "bob_test", "coordinator"),
    ] {
        sqlx::query("INSERT INTO users (id, email, pseudonym, display_name, password_hash, role, created_at, updated_at, last_seen_at) VALUES (?1, ?2, ?3, 'Nom Fictif', ?4, ?5, '2026-01-01T00:00:00.000Z', '2026-01-02T00:00:00.000Z', '2026-01-03T00:00:00.000Z')")
            .bind(id).bind(email).bind(pseudonym).bind(&hash).bind(role)
            .execute(pool).await.expect("user");
    }
    sqlx::query("INSERT INTO consents (id, user_id, privacy_policy_version, accepted_at) VALUES ('c1', 'u-alice', '2026-12-01', '2026-01-01T00:00:00.000Z')").execute(pool).await.expect("consent");
    sqlx::query("INSERT INTO refresh_tokens (token_hash, user_id, family_id, issued_at, expires_at) VALUES ('h1', 'u-alice', 'f1', '2026-01-01T00:00:00.000Z', '2099-01-01T00:00:00.000Z')").execute(pool).await.expect("token");
    sqlx::query("INSERT INTO observations (id, author_id, seq, observed_at, lat, lon, created_at, updated_at) VALUES ('o1', 'u-alice', 1, '2026-05-14T09:00:00.000Z', 48.7, 6.2, '2026-05-14T09:00:00.000Z', '2026-05-14T09:00:00.000Z')").execute(pool).await.expect("obs");
    sqlx::query("INSERT INTO photos (id, observation_id, author_id, width, height, bytes, created_at) VALUES ('p1', 'o1', 'u-alice', 10, 10, 100, '2026-05-14T09:00:00.000Z')").execute(pool).await.expect("photo");
    sqlx::query("INSERT INTO votes (observation_id, voter_id, value, created_at, updated_at) VALUES ('o1', 'u-bob', 1, '2026-05-15T09:00:00.000Z', '2026-05-15T09:00:00.000Z')").execute(pool).await.expect("vote");
    sqlx::query("INSERT INTO endorsements (user_id, endorser_id, created_at) VALUES ('u-alice', 'u-bob', '2026-05-15T09:00:00.000Z')").execute(pool).await.expect("endorsement");
    sqlx::query("INSERT INTO videos (id, observation_id, author_id, bytes, sha256, poster_width, poster_height, poster_bytes, created_at, updated_at) VALUES ('v1', 'o1', 'u-alice', 1000, ?, 10, 10, 100, '2026-05-14T09:00:00.000Z', '2026-05-14T09:00:00.000Z')")
        .bind("a".repeat(64))
        .execute(pool).await.expect("video");
}

#[tokio::test]
async fn migration_0003_keeps_seeded_data_and_foreign_keys() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = old_database(dir.path()).await;
    insert_old_data(&pool).await;

    db::migrate(&pool).await.expect("migrate to latest");

    let users: Vec<(String, String, String, String, String)> =
        sqlx::query_as("SELECT id, pseudonym, role, status, display_name FROM users ORDER BY id")
            .fetch_all(&pool)
            .await
            .expect("users");
    assert_eq!(users.len(), 3);
    assert!(users.iter().all(|u| u.3 == "active" && u.4 == "Nom Fictif"));
    assert_eq!(users[0].1, "Admin_Test");
    assert_eq!(users[2].2, "confirmed_observer");

    let columns: Vec<String> = sqlx::query_scalar("SELECT name FROM pragma_table_info('users')")
        .fetch_all(&pool)
        .await
        .expect("columns");
    let kept_emails: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE email IS NOT NULL")
        .fetch_one(&pool)
        .await
        .expect("emails");
    assert_eq!(kept_emails, 0);
    for c in [
        "status",
        "totp_secret",
        "deletion_due_at",
        "last_sync_at",
        "mfa_failures_since",
    ] {
        assert!(columns.contains(&c.to_string()), "{c}");
    }

    let violations: Vec<(String, i64, String, i64)> = sqlx::query_as("PRAGMA foreign_key_check")
        .fetch_all(&pool)
        .await
        .expect("fk check");
    assert!(violations.is_empty(), "{violations:?}");

    for (sql, expected) in [
        ("SELECT COUNT(*) FROM consents WHERE user_id = 'u-alice'", 1),
        (
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = 'u-alice' AND mfa = 0 AND web = 0",
            1,
        ),
        (
            "SELECT COUNT(*) FROM observations WHERE author_id = 'u-alice'",
            1,
        ),
        (
            "SELECT COUNT(*) FROM photos WHERE author_id = 'u-alice' AND deleted_at IS NULL",
            1,
        ),
        ("SELECT COUNT(*) FROM votes WHERE voter_id = 'u-bob'", 1),
        ("SELECT COUNT(*) FROM endorsements", 1),
        ("SELECT COUNT(*) FROM videos WHERE author_id = 'u-alice'", 1),
    ] {
        let n: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(sql.to_string()))
            .fetch_one(&pool)
            .await
            .expect(sql);
        assert_eq!(n, expected, "{sql}");
    }

    let fk: i64 = sqlx::query_scalar("PRAGMA foreign_keys")
        .fetch_one(&pool)
        .await
        .expect("pragma");
    assert_eq!(fk, 1);
    sqlx::query("DELETE FROM users WHERE id = 'u-alice'")
        .execute(&pool)
        .await
        .expect("delete");
    let kept: Vec<Option<String>> =
        sqlx::query_scalar("SELECT author_id FROM observations WHERE id = 'o1'")
            .fetch_all(&pool)
            .await
            .expect("obs");
    assert_eq!(kept, vec![None]);
    let cascaded: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM consents WHERE user_id = 'u-alice'")
            .fetch_one(&pool)
            .await
            .expect("consents");
    assert_eq!(cascaded, 0);
    let dup = sqlx::query("INSERT INTO users (id, pseudonym, password_hash, created_at, updated_at, last_seen_at) VALUES ('x', 'ADMIN_TEST', 'h', 't', 't', 't')")
        .execute(&pool)
        .await;
    assert!(dup.is_err());
}

#[tokio::test]
async fn migrations_apply_twice_without_effect() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = db::connect(&format!("sqlite://{}/fresh.db", dir.path().display()))
        .await
        .expect("db");
    db::migrate(&pool).await.expect("first");
    let count = "SELECT COUNT(*) FROM _sqlx_migrations WHERE success = 1";
    let first: i64 = sqlx::query_scalar(count)
        .fetch_one(&pool)
        .await
        .expect("count");
    db::migrate(&pool).await.expect("second");
    let second: i64 = sqlx::query_scalar(count)
        .fetch_one(&pool)
        .await
        .expect("count");
    assert!(first >= 3);
    assert_eq!(second, first);
}

#[tokio::test]
async fn migration_0016_drops_blur_and_position_audit() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = db::connect(&format!("sqlite://{}/v15.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(15, &pool)
        .await
        .expect("migrate to 0015");
    sqlx::query("INSERT INTO observations (id, author_id, seq, observed_at, lat, lon, blur_lat, blur_lon, created_at, updated_at) VALUES ('o1', NULL, 1, '2026-05-14T09:00:00.000Z', 48.69012, 6.18234, 48.7, 6.2, '2026-05-14T09:00:00.000Z', '2026-05-14T09:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("obs");
    sqlx::query("INSERT INTO blur_state (id, grid_m) VALUES (1, 5000)")
        .execute(&pool)
        .await
        .expect("blur state");
    for (kind, id) in [
        ("observation", "o1"),
        ("nest", "n1"),
        ("export", "snapshot/observations.csv"),
    ] {
        sqlx::query("INSERT INTO access_audit (actor_id, actor_pseudonym, entity_type, entity_id, day, first_at) VALUES ('u-admin', 'admin_test', ?, ?, '2026-12-01', '2026-12-01T10:00:00.000Z')")
            .bind(kind)
            .bind(id)
            .execute(&pool)
            .await
            .expect("audit");
    }

    db::migrate(&pool).await.expect("migrate to latest");

    let audit: Vec<(String, String)> =
        sqlx::query_as("SELECT entity_type, entity_id FROM access_audit")
            .fetch_all(&pool)
            .await
            .expect("audit");
    assert_eq!(
        audit,
        vec![("export".into(), "snapshot/observations.csv".into())]
    );
    for table in ["observations", "nests"] {
        let columns: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT name FROM pragma_table_info('{table}')"
        )))
        .fetch_all(&pool)
        .await
        .expect("columns");
        assert!(columns.contains(&"lat".to_string()), "{table}");
        assert!(
            !columns.iter().any(|c| c.starts_with("blur_")),
            "{table}: {columns:?}"
        );
    }
    let blur_state: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = 'blur_state'",
    )
    .fetch_one(&pool)
    .await
    .expect("tables");
    assert_eq!(blur_state, 0);
    let kept: (f64, f64) = sqlx::query_as("SELECT lat, lon FROM observations WHERE id = 'o1'")
        .fetch_one(&pool)
        .await
        .expect("obs");
    assert_eq!(kept, (48.69012, 6.18234));
}
