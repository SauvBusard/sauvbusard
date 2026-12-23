mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::{
    ADMIN, ALICE, BOB, COORD, NEST, OBS_BOB, OBS_PLAIN, OBS_SENSITIVE, TestApp, nest, obs, uid,
};
use sauvbusard_server::domain::time;
use sauvbusard_server::photos::{full_key, thumb_key};
use sauvbusard_server::retention;
use serde_json::{Value, json};

const ARGS: &[&str] = &["--snapshot-salt", "test-salt-test-salt"];
const VISIT: &str = "01900000-0000-7000-8000-000000000401";
const CHICK: &str = "01900000-0000-7000-8000-000000000501";

async fn app() -> TestApp {
    let app = TestApp::with_args(ARGS).await;
    app.seed().await;
    app
}

async fn status_of(app: &TestApp, method: Method, path: &str, user: &str) -> StatusCode {
    let t = app.token(user);
    app.send(method, &format!("/api/v1{path}"), Some(&t), None)
        .await
        .0
}

async fn restore(app: &TestApp, kind: &str, id: &str, user: &str) -> StatusCode {
    status_of(
        app,
        Method::POST,
        &format!("/trash/{kind}/{id}/restore"),
        user,
    )
    .await
}

async fn purge(app: &TestApp, kind: &str, id: &str, user: &str) -> StatusCode {
    app.delete(&format!("/trash/{kind}/{id}"), user).await
}

fn ids(v: &Value, key: &str) -> Vec<String> {
    v[key]
        .as_array()
        .expect("array")
        .iter()
        .map(|x| x["id"].as_str().expect("id").to_string())
        .collect()
}

async fn trash_ids(app: &TestApp, path: &str, user: &str) -> Vec<String> {
    let (s, v) = app.get(path, user).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    ids(&v, "items")
}

async fn events(app: &TestApp, action: &str) -> i64 {
    app.count(&format!(
        "SELECT COUNT(*) FROM admin_events WHERE action = '{action}'"
    ))
    .await
}

#[tokio::test]
async fn a_trashed_observation_vanishes_for_everyone_but_stays_in_the_authors_and_admins_trash() {
    let app = app().await;
    sauvbusard_server::stats::clear_cache();
    let (_, before) = app.get("/stats/summary", BOB).await;
    let (s, _, bytes) = app
        .send_raw(
            Method::GET,
            "/api/v1/exports/observations.csv",
            Some(&app.token(ADMIN)),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let export_before = String::from_utf8(bytes).expect("utf8").lines().count();
    assert_eq!(
        app.delete(&format!("/observations/{OBS_SENSITIVE}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    for user in [ALICE, BOB, COORD, ADMIN] {
        let (s, _) = app
            .get(&format!("/observations/{OBS_SENSITIVE}"), user)
            .await;
        assert_eq!(s, StatusCode::NOT_FOUND);
        let (_, list) = app.get("/observations?limit=500", user).await;
        assert!(!ids(&list, "items").contains(&OBS_SENSITIVE.to_string()));
    }
    let (_, after) = app.get("/stats/summary", BOB).await;
    assert_ne!(before, after);
    let (_, _, bytes) = app
        .send_raw(
            Method::GET,
            "/api/v1/exports/observations.csv",
            Some(&app.token(ADMIN)),
            None,
        )
        .await;
    assert_eq!(
        String::from_utf8(bytes).expect("utf8").lines().count(),
        export_before - 1
    );

    let out = app.dir.path().join("snapshot");
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, &out)
        .await
        .expect("snapshot");
    let snapshot = std::fs::read_to_string(out.join("observations.csv")).expect("csv");
    assert!(!snapshot.contains(OBS_SENSITIVE));
    assert!(snapshot.contains(OBS_PLAIN));

    let (_, bob_pull) = app.get("/sync/pull", BOB).await;
    assert!(!ids(&bob_pull, "observations").contains(&OBS_SENSITIVE.to_string()));
    let (_, alice_pull) = app.get("/sync/pull", ALICE).await;
    let tomb = alice_pull["observations"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == OBS_SENSITIVE)
        .expect("tombstone");
    assert!(tomb["deleted_at"].is_string());

    let mine = trash_ids(&app, "/me/trash", ALICE).await;
    assert_eq!(mine, vec![OBS_SENSITIVE.to_string()]);
    assert!(trash_ids(&app, "/me/trash", BOB).await.is_empty());
    assert_eq!(
        trash_ids(&app, "/admin/trash", ADMIN).await,
        vec![OBS_SENSITIVE.to_string()]
    );
    let (_, page) = app.get("/me/trash", ALICE).await;
    let item = &page["items"][0];
    assert_eq!(item["type"], "observation");
    assert_eq!(item["author_pseudonym"], "alice_test");
    assert_eq!(item["label"], "Busard cendré, 14/05/2026");
    assert_eq!(item["parent_type"], Value::Null);
    let deleted = time::parse(item["deleted_at"].as_str().unwrap()).unwrap();
    assert_eq!(
        time::parse(item["purge_at"].as_str().unwrap()).unwrap(),
        deleted + Duration::days(90)
    );
}

#[tokio::test]
async fn admin_trash_listing_needs_an_admin_session() {
    let app = app().await;
    assert_eq!(
        status_of(&app, Method::GET, "/admin/trash", COORD).await,
        StatusCode::FORBIDDEN
    );
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app.bearer(Method::GET, "/admin/trash", &t, None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    let (s, _, _) = app.anon(Method::GET, "/admin/trash", None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _) = app.get("/admin/trash?type=dodo", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn restoring_an_observation_follows_the_author_and_admin_rules() {
    let app = app().await;
    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, COORD).await,
        StatusCode::FORBIDDEN
    );
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            &format!("/trash/observation/{OBS_PLAIN}/restore"),
            &t,
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    let cursor = pull["next_cursor"].as_str().unwrap().to_string();

    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (s, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!((s, o["deleted_at"].clone()), (StatusCode::OK, Value::Null));
    let (_, pull) = app.get(&format!("/sync/pull?cursor={cursor}"), ALICE).await;
    let record = &pull["observations"][0];
    assert_eq!(
        (record["id"].as_str(), record["deleted_at"].clone()),
        (Some(OBS_PLAIN), Value::Null)
    );
    assert_eq!(events(&app, "content_restored").await, 0);
    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, ALICE).await,
        StatusCode::NOT_FOUND
    );

    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_restored").await, 1);
    let row = sqlx::query_as::<_, (String, String, String)>(
        "SELECT actor_id, target_type, target_id FROM admin_events WHERE action = 'content_restored'",
    )
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(row, (ADMIN.into(), "observation".into(), OBS_PLAIN.into()));

    assert_eq!(
        restore(&app, "observation", uid(1).as_str(), ADMIN).await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        restore(&app, "dodo", OBS_PLAIN, ADMIN).await,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn a_sector_coordinator_restores_a_nest_with_its_cascaded_children() {
    let app = app().await;
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (s, _) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let trashed = trash_ids(&app, "/me/trash", ALICE).await;
    assert_eq!(trashed, vec![NEST.to_string()]);
    let (_, page) = app.get("/me/trash", ALICE).await;
    let item = &page["items"][0];
    assert_eq!(item["children_count"], 2);
    assert_eq!(
        item["purge_at"],
        time::fmt(time::parse(item["deleted_at"].as_str().unwrap()).unwrap() + Duration::days(90))
    );

    assert_eq!(
        restore(&app, "nest", NEST, BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        restore(&app, "nest", NEST, COORD).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_restored").await, 0);
    let (s, n) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(n["visits"].as_array().unwrap().len(), 1);
    assert_eq!(n["chicks"].as_array().unwrap().len(), 1);
    assert!(trash_ids(&app, "/me/trash", ALICE).await.is_empty());
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    assert!(
        pull["nest_visits"]
            .as_array()
            .unwrap()
            .iter()
            .all(|v| v["deleted_at"].is_null())
    );
}

#[tokio::test]
async fn a_coordinator_cannot_restore_a_nest_outside_their_sector() {
    let app = app().await;
    let far = uid(7001);
    let mut body = nest(&far, "2026-06-01T00:00:00.000Z");
    body["lat"] = json!(48.17234);
    body["lon"] = json!(6.45123);
    let (s, created) = app.post("/nests", BOB, body).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(created["sector_id"], Value::Null);
    assert_eq!(
        app.delete(&format!("/nests/{far}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        restore(&app, "nest", &far, COORD).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        restore(&app, "nest", &far, BOB).await,
        StatusCode::NO_CONTENT
    );
}

#[tokio::test]
async fn a_child_cannot_come_back_before_its_parent_and_keeps_its_own_trash_entry() {
    let app = app().await;
    assert_eq!(
        app.delete(&format!("/nest-visits/{VISIT}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let listed = trash_ids(&app, "/me/trash", ALICE).await;
    assert!(listed.contains(&NEST.to_string()) && listed.contains(&VISIT.to_string()));
    assert!(!listed.contains(&CHICK.to_string()));

    let t = app.token(ALICE);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            &format!("/trash/nest_visit/{VISIT}/restore"),
            &t,
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );

    assert_eq!(
        restore(&app, "nest", NEST, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (_, n) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(n["visits"].as_array().unwrap().len(), 0);
    assert_eq!(n["chicks"].as_array().unwrap().len(), 1);
    assert_eq!(
        trash_ids(&app, "/me/trash", ALICE).await,
        vec![VISIT.to_string()]
    );
    assert_eq!(
        restore(&app, "nest_visit", VISIT, COORD).await,
        StatusCode::NO_CONTENT
    );
    let (_, n) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(n["visits"].as_array().unwrap().len(), 1);
}

#[tokio::test]
async fn a_push_with_a_newer_updated_at_restores_offline_and_brings_the_children_back() {
    let app = app().await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    let (_, nest_row) = app.get("/sync/pull", ALICE).await;
    let stored = nest_row["nests"][0].clone();
    let mut revived = stored.clone();
    revived["deleted_at"] = Value::Null;
    revived["updated_at"] = json!(time::offset_now(Duration::minutes(1)));
    let (s, v) = app
        .post("/sync/push", ALICE, json!({"nests": [revived]}))
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["results"][0]["status"], "applied", "{v}");
    let (s, n) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(n["visits"].as_array().unwrap().len(), 1);

    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    let mut o = pull["observations"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == OBS_PLAIN)
        .unwrap()
        .clone();
    o["deleted_at"] = Value::Null;
    o["updated_at"] = json!(time::offset_now(Duration::minutes(1)));
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"observations": [o]}))
        .await;
    assert_eq!(v["results"][0]["status"], "applied", "{v}");
    let (s, _) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn media_in_the_trash_is_hidden_from_others_and_restorable_by_author_or_admin() {
    let app = app().await;
    let photo = uid(8001);
    app.insert_photo(&photo, Some(OBS_PLAIN), None, ALICE).await;
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["photos"].as_array().unwrap().len(), 1);

    assert_eq!(
        app.delete(&format!("/photos/{photo}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/photos/{photo}"), COORD).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/photos/{}", uid(1)), ALICE).await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.delete(&format!("/photos/{photo}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/photos/{photo}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_deleted").await, 0);

    for (user, expected) in [
        (BOB, StatusCode::NOT_FOUND),
        (COORD, StatusCode::NOT_FOUND),
        (ALICE, StatusCode::OK),
        (ADMIN, StatusCode::OK),
    ] {
        assert_eq!(
            status_of(
                &app,
                Method::GET,
                &format!("/photos/{photo}?size=thumb"),
                user
            )
            .await,
            expected
        );
    }
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert!(o["photos"].as_array().unwrap().is_empty());
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    assert!(
        pull["observations"]
            .as_array()
            .unwrap()
            .iter()
            .any(|o| o["id"] == OBS_PLAIN)
    );
    let (_, page) = app.get("/me/trash", ALICE).await;
    let item = &page["items"][0];
    assert_eq!(
        (item["type"].as_str(), item["bytes"].as_i64()),
        (Some("photo"), Some(100))
    );
    assert_eq!(item["parent_type"], "observation");
    assert_eq!(item["parent_id"], OBS_PLAIN);
    assert_eq!(
        item["url_thumb"],
        format!("/api/v1/photos/{photo}?size=thumb")
    );

    assert_eq!(
        restore(&app, "photo", &photo, BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        restore(&app, "photo", &photo, COORD).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        restore(&app, "photo", &photo, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["photos"].as_array().unwrap().len(), 1);

    assert_eq!(
        app.delete(&format!("/photos/{photo}"), ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_deleted").await, 1);
    assert_eq!(
        restore(&app, "photo", &photo, ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_restored").await, 1);
}

#[tokio::test]
async fn photos_of_a_trashed_parent_are_hidden_without_being_trashed_themselves() {
    let app = app().await;
    let photo = uid(8002);
    app.insert_photo(&photo, None, Some(NEST), ALICE).await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(
        status_of(&app, Method::GET, &format!("/photos/{photo}"), BOB).await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        status_of(&app, Method::GET, &format!("/photos/{photo}"), ADMIN).await,
        StatusCode::OK
    );
    assert_eq!(
        trash_ids(&app, "/me/trash", ALICE).await,
        vec![NEST.to_string()]
    );
    restore(&app, "nest", NEST, ALICE).await;
    assert_eq!(
        status_of(&app, Method::GET, &format!("/photos/{photo}"), BOB).await,
        StatusCode::OK
    );
}

#[tokio::test]
async fn permanent_delete_erases_children_files_and_expires_old_cursors() {
    let app = app().await;
    let photo = uid(8003);
    app.insert_photo(&photo, None, Some(NEST), ALICE).await;
    let (_, first) = app.get("/sync/pull", ALICE).await;
    let old_cursor = first["next_cursor"].as_str().unwrap().to_string();

    assert_eq!(
        purge(&app, "nest", NEST, ALICE).await,
        StatusCode::NOT_FOUND
    );
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(purge(&app, "nest", NEST, BOB).await, StatusCode::FORBIDDEN);
    assert_eq!(
        purge(&app, "nest", NEST, COORD).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        purge(&app, "nest", NEST, ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        purge(&app, "nest", NEST, ALICE).await,
        StatusCode::NOT_FOUND
    );
    for table in ["nests", "nest_visits", "nest_chicks", "photos"] {
        assert_eq!(
            app.count(&format!("SELECT COUNT(*) FROM {table}")).await,
            0,
            "{table}"
        );
    }
    for key in [full_key(&photo), thumb_key(&photo)] {
        assert!(app.state.photos.get(&key).await.unwrap().is_none());
    }
    let (s, v) = app
        .get(&format!("/sync/pull?cursor={old_cursor}"), ALICE)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::GONE, Some("cursor_expired"))
    );
    assert_eq!(events(&app, "content_purged").await, 0);
}

#[tokio::test]
async fn an_admin_purges_someone_elses_trash_item_and_it_is_audited() {
    let app = app().await;
    app.delete(&format!("/observations/{OBS_BOB}"), BOB).await;
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app
        .bearer(
            Method::DELETE,
            &format!("/trash/observation/{OBS_BOB}"),
            &t,
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    assert_eq!(
        purge(&app, "observation", OBS_BOB, ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_purged").await, 1);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_BOB}'"
        ))
        .await,
        0
    );
}

#[tokio::test]
async fn emptying_the_trash_erases_only_the_callers_items() {
    let app = app().await;
    let photo = uid(8004);
    app.insert_photo(&photo, Some(OBS_PLAIN), None, ALICE).await;
    app.delete(&format!("/photos/{photo}"), ALICE).await;
    app.delete(&format!("/observations/{OBS_SENSITIVE}"), ALICE)
        .await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    app.delete(&format!("/observations/{OBS_BOB}"), BOB).await;
    assert_eq!(app.delete("/me/trash", ALICE).await, StatusCode::NO_CONTENT);
    assert!(trash_ids(&app, "/me/trash", ALICE).await.is_empty());
    assert_eq!(
        trash_ids(&app, "/me/trash", BOB).await,
        vec![OBS_BOB.to_string()]
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);
    assert_eq!(app.count("SELECT COUNT(*) FROM nests").await, 0);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_SENSITIVE}'"
        ))
        .await,
        0
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_PLAIN}'"
        ))
        .await,
        1
    );
    assert!(
        app.state
            .photos
            .get(&full_key(&photo))
            .await
            .unwrap()
            .is_none()
    );
}

#[tokio::test]
async fn the_daily_purge_removes_items_after_exactly_ninety_days_by_the_clock() {
    let app = app().await;
    let photo = uid(8005);
    app.insert_photo(&photo, Some(OBS_PLAIN), None, ALICE).await;
    app.delete(&format!("/observations/{OBS_SENSITIVE}"), ALICE)
        .await;
    app.delete(&format!("/photos/{photo}"), ALICE).await;
    app.delete(&format!("/observations/{OBS_BOB}"), BOB).await;
    let run = |days: i64, extra: Duration| {
        let now = app.state.clock.now() + Duration::days(days) + extra;
        let (pool, store) = (app.state.pool.clone(), app.state.clone());
        async move {
            retention::purge_at(&pool, store.photos.as_ref(), now)
                .await
                .expect("purge")
        }
    };
    let report = run(89, Duration::hours(23)).await;
    assert_eq!((report.observations, report.photos), (0, 0));
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 1);

    app.state.clock.advance(Duration::days(91));
    let report = retention::purge_at(
        &app.state.pool,
        app.state.photos.as_ref(),
        app.state.clock.now(),
    )
    .await
    .expect("purge");
    assert_eq!(report.observations, 2);
    assert_eq!(report.photos, 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);
    assert!(
        app.state
            .photos
            .get(&full_key(&photo))
            .await
            .unwrap()
            .is_none()
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_PLAIN}'"
        ))
        .await,
        1
    );
}

#[tokio::test]
async fn the_ninety_day_limit_is_strict_to_the_millisecond() {
    let app = app().await;
    app.delete(&format!("/observations/{OBS_SENSITIVE}"), ALICE)
        .await;
    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    let now = app.state.clock.now() + Duration::days(200);
    let edge = now - Duration::days(90);
    for (id, at) in [
        (OBS_SENSITIVE, time::fmt(edge)),
        (OBS_PLAIN, time::fmt(edge - Duration::milliseconds(1))),
    ] {
        sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
            .bind(at)
            .bind(id)
            .execute(&app.state.pool)
            .await
            .unwrap();
    }
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), now)
        .await
        .expect("purge");
    assert_eq!(report.observations, 1);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_SENSITIVE}'"
        ))
        .await,
        1
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_PLAIN}'"
        ))
        .await,
        0
    );
}

#[tokio::test]
async fn trash_listings_page_newest_deletion_first_and_filter() {
    let app = app().await;
    let video = uid(8006);
    app.insert_video(&video, OBS_BOB, BOB, 1000, 50).await;
    for (i, (id, user)) in [(OBS_SENSITIVE, ALICE), (OBS_PLAIN, ALICE), (OBS_BOB, BOB)]
        .into_iter()
        .enumerate()
    {
        app.delete(&format!("/observations/{id}"), user).await;
        sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
            .bind(format!("2026-12-0{}T10:00:00.000Z", i + 1))
            .bind(id)
            .execute(&app.state.pool)
            .await
            .unwrap();
    }
    sqlx::query("UPDATE videos SET deleted_at = '2026-12-09T10:00:00.000Z' WHERE id = ?")
        .bind(&video)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, first) = app.get("/admin/trash?limit=2", ADMIN).await;
    assert_eq!(
        ids(&first, "items"),
        vec![video.clone(), OBS_BOB.to_string()]
    );
    assert_eq!(first["items"][0]["bytes"], 1050);
    assert_eq!(
        first["items"][0]["url_thumb"],
        format!("/api/v1/videos/{video}/poster?size=thumb")
    );
    assert_eq!(first["items"][0]["label"], "Vidéo, 14/05/2026");
    let cursor = first["next_cursor"].as_str().expect("cursor");
    let (_, second) = app
        .get(&format!("/admin/trash?limit=2&cursor={cursor}"), ADMIN)
        .await;
    assert_eq!(
        ids(&second, "items"),
        vec![OBS_PLAIN.to_string(), OBS_SENSITIVE.to_string()]
    );
    assert_eq!(second["next_cursor"], Value::Null);
    assert_eq!(
        trash_ids(&app, "/admin/trash?type=video", ADMIN).await,
        vec![video.clone()]
    );
    assert_eq!(
        trash_ids(&app, &format!("/admin/trash?author_id={ALICE}"), ADMIN)
            .await
            .len(),
        2
    );
    let (s, _) = app.get("/me/trash?limit=0", ALICE).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn trashed_media_still_counts_in_the_video_quota_until_purged() {
    let app = app().await;
    let video = uid(8007);
    app.insert_video(&video, OBS_PLAIN, ALICE, 1000, 50).await;
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["video_bytes_used"], 1050);
    sqlx::query("UPDATE videos SET deleted_at = '2026-12-09T10:00:00.000Z' WHERE id = ?")
        .bind(&video)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["video_bytes_used"], 1050);
    assert_eq!(app.delete("/me/trash", ALICE).await, StatusCode::NO_CONTENT);
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["video_bytes_used"], 0);
}

#[tokio::test]
async fn trashed_photos_still_count_in_the_photo_usage_until_purged() {
    let app = app().await;
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["photo_bytes_used"], 0);
    let photo = uid(8008);
    app.insert_photo(&photo, Some(OBS_PLAIN), None, ALICE).await;
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["photo_bytes_used"], 100);
    sqlx::query("UPDATE photos SET deleted_at = '2026-12-09T10:00:00.000Z' WHERE id = ?")
        .bind(&photo)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["photo_bytes_used"], 100);
    assert_eq!(app.delete("/me/trash", ALICE).await, StatusCode::NO_CONTENT);
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["photo_bytes_used"], 0);
}

#[tokio::test]
async fn deleting_someone_elses_nest_as_admin_requires_a_two_factor_session_and_is_audited() {
    let app = app().await;
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app
        .bearer(Method::DELETE, &format!("/nests/{NEST}"), &t, None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_deleted").await, 1);
    assert_eq!(
        restore(&app, "nest", NEST, ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/nest-visits/{VISIT}"), COORD).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_deleted").await, 1);
    assert_eq!(
        app.delete(&format!("/nest-chicks/{CHICK}"), ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(events(&app, "content_deleted").await, 2);
}

#[tokio::test]
async fn a_new_observation_can_be_created_trashed_and_restored_through_the_api() {
    let app = app().await;
    let id = uid(8100);
    let (s, _) = app
        .post("/observations", ALICE, obs(&id, "2026-06-01T00:00:00.000Z"))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    app.delete(&format!("/observations/{id}"), ALICE).await;
    assert_eq!(trash_ids(&app, "/me/trash", ALICE).await, vec![id.clone()]);
    assert_eq!(
        restore(&app, "observation", &id, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (s, _) = app.get(&format!("/observations/{id}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn deleting_a_child_then_its_nest_back_to_back_never_shares_one_trash_stamp() {
    for _ in 0..25 {
        let app = app().await;
        app.delete(&format!("/nest-visits/{VISIT}"), ALICE).await;
        app.delete(&format!("/nests/{NEST}"), ALICE).await;
        let stamps = app
            .count(&format!(
                "SELECT COUNT(*) FROM nest_visits v JOIN nests n ON n.id = v.nest_id WHERE v.id = '{VISIT}' AND v.deleted_at = n.deleted_at"
            ))
            .await;
        assert_eq!(stamps, 0);
    }
}

async fn pull_row(app: &TestApp, key: &str, id: &str) -> Value {
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    pull[key]
        .as_array()
        .unwrap()
        .iter()
        .find(|r| r["id"] == id)
        .unwrap_or_else(|| panic!("{key} {id} missing: {pull}"))
        .clone()
}

#[tokio::test]
async fn offline_deletions_sharing_one_client_instant_keep_the_child_out_of_the_nest_cascade() {
    let app = app().await;
    let same = time::offset_now(Duration::minutes(1));
    let mut visit = pull_row(&app, "nest_visits", VISIT).await;
    visit["deleted_at"] = json!(same);
    visit["updated_at"] = json!(same);
    let mut nest = pull_row(&app, "nests", NEST).await;
    nest["deleted_at"] = json!(same);
    nest["updated_at"] = json!(same);
    for body in [json!({"nest_visits": [visit]}), json!({"nests": [nest]})] {
        let (s, v) = app.post("/sync/push", ALICE, body).await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(v["results"][0]["status"], "applied", "{v}");
    }
    let listed = trash_ids(&app, "/me/trash", ALICE).await;
    assert!(
        listed.contains(&VISIT.to_string()) && listed.contains(&NEST.to_string()),
        "{listed:?}"
    );
    assert_eq!(
        restore(&app, "nest", NEST, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (_, n) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(n["visits"].as_array().unwrap().len(), 0);
    assert_eq!(
        trash_ids(&app, "/me/trash", ALICE).await,
        vec![VISIT.to_string()]
    );
}

#[tokio::test]
async fn a_child_pushed_deleted_under_a_trashed_nest_with_the_nest_stamp_stays_independent() {
    let app = app().await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    let nest = pull_row(&app, "nests", NEST).await;
    let mut chick = pull_row(&app, "nest_chicks", CHICK).await;
    chick["deleted_at"] = nest["deleted_at"].clone();
    chick["updated_at"] = json!(time::offset_now(Duration::minutes(1)));
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"nest_chicks": [chick]}))
        .await;
    assert_eq!(v["results"][0]["status"], "applied", "{v}");
    assert_eq!(
        restore(&app, "nest", NEST, ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (_, n) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(n["chicks"].as_array().unwrap().len(), 0);
    assert!(
        trash_ids(&app, "/me/trash", ALICE)
            .await
            .contains(&CHICK.to_string())
    );
}

#[tokio::test]
async fn an_admin_trashes_and_restores_any_members_content_with_a_two_factor_session() {
    let app = app().await;
    let photo = uid(8009);
    app.insert_photo(&photo, Some(OBS_PLAIN), None, ALICE).await;
    let path = format!("/observations/{OBS_PLAIN}");
    let (s, _, v) = app
        .bearer(Method::DELETE, &path, &app.token_without_mfa(ADMIN), None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/batch",
            &app.token_without_mfa(ADMIN),
            Some(json!({"operations": [{"op": "delete", "type": "observation", "id": OBS_PLAIN}]})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["results"][0]["status"], "forbidden");
    assert_eq!(v["results"][0]["error"]["code"], "mfa_enrolment_required");
    assert_eq!(app.delete(&path, BOB).await, StatusCode::FORBIDDEN);
    assert_eq!(app.delete(&path, COORD).await, StatusCode::FORBIDDEN);
    assert_eq!(events(&app, "content_deleted").await, 0);

    assert_eq!(app.delete(&path, ADMIN).await, StatusCode::NO_CONTENT);
    assert_eq!(events(&app, "content_deleted").await, 1);
    assert_eq!(app.get(&path, BOB).await.0, StatusCode::NOT_FOUND);
    assert!(
        trash_ids(&app, "/admin/trash", ADMIN)
            .await
            .contains(&OBS_PLAIN.to_string())
    );
    assert_eq!(
        restore(&app, "observation", OBS_PLAIN, ADMIN).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(app.get(&path, BOB).await.0, StatusCode::OK);

    let (s, v) = app
        .post(
            "/batch",
            ADMIN,
            json!({"operations": [
                {"op": "delete", "type": "observation", "id": OBS_PLAIN},
                {"op": "delete", "type": "photo", "id": photo},
                {"op": "delete", "type": "nest_visit", "id": VISIT},
                {"op": "delete", "type": "nest", "id": NEST},
            ]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let applied = |v: &Value| {
        v["results"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["status"] == "applied")
    };
    assert!(applied(&v), "{v}");
    assert_eq!(events(&app, "content_deleted").await, 5);
    let (s, v) = app
        .post(
            "/batch",
            ADMIN,
            json!({"operations": [
                {"op": "restore", "type": "nest", "id": NEST},
                {"op": "restore", "type": "nest_visit", "id": VISIT},
                {"op": "restore", "type": "observation", "id": OBS_PLAIN},
                {"op": "restore", "type": "photo", "id": photo},
            ]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(applied(&v), "{v}");
    assert_eq!(app.get(&path, BOB).await.0, StatusCode::OK);
    assert_eq!(
        app.get(&format!("/nests/{NEST}"), BOB).await.0,
        StatusCode::OK
    );
}
