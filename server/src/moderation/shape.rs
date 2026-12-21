use super::{Target, is_blocked, under_review};
use crate::domain::actor::Actor;
use crate::domain::spec::Obj;
use serde_json::Value;
use sqlx::SqliteConnection;

fn author_of(m: &Obj) -> Option<String> {
    m.get("author_id")
        .and_then(Value::as_str)
        .map(str::to_owned)
}

async fn shape_media(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    m: &mut Obj,
    parent_hidden: bool,
) -> Result<(), sqlx::Error> {
    for (key, target) in [("photos", Target::Photo), ("videos", Target::Video)] {
        let Some(Value::Array(items)) = m.remove(key) else {
            continue;
        };
        let mut kept = Vec::new();
        if !parent_hidden {
            for mut item in items {
                let id = item["id"].as_str().unwrap_or_default().to_string();
                let author = item["author_id"].as_str().map(str::to_owned);
                if is_blocked(conn, &viewer.id, author.as_deref()).await? {
                    continue;
                }
                let review = under_review(conn, target, &id).await?;
                if review && !viewer.is_admin() && !viewer.is_author(author.as_deref()) {
                    continue;
                }
                item["under_review"] = Value::Bool(review);
                kept.push(item);
            }
        }
        m.insert(key.into(), Value::Array(kept));
    }
    Ok(())
}

fn hide_author(m: &mut Obj) {
    m.insert("author_id".into(), Value::Null);
    m.insert("author_pseudonym".into(), Value::Null);
}

pub async fn observation(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    m: &mut Obj,
) -> Result<(), sqlx::Error> {
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let author = author_of(m);
    let hidden = is_blocked(conn, &viewer.id, author.as_deref()).await?;
    let review = under_review(conn, Target::Observation, &id).await?;
    m.insert("author_hidden".into(), Value::Bool(hidden));
    m.insert("under_review".into(), Value::Bool(review));
    if hidden || (review && !viewer.is_admin() && !viewer.is_author(author.as_deref())) {
        m.insert("notes".into(), Value::String(String::new()));
    }
    shape_media(conn, viewer, m, hidden).await?;
    if hidden {
        hide_author(m);
    }
    Ok(())
}

pub async fn nest(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    m: &mut Obj,
) -> Result<(), sqlx::Error> {
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let author = author_of(m);
    let hidden = match m.get("author_hidden") {
        Some(Value::Bool(b)) => *b,
        _ => is_blocked(conn, &viewer.id, author.as_deref()).await?,
    };
    let review = under_review(conn, Target::Nest, &id).await?;
    m.insert("author_hidden".into(), Value::Bool(hidden));
    m.insert("under_review".into(), Value::Bool(review));
    if review && !viewer.is_admin() && !viewer.is_author(author.as_deref()) {
        m.insert("remarks".into(), Value::Null);
    }
    shape_media(conn, viewer, m, hidden).await?;
    if hidden {
        hide_author(m);
    }
    Ok(())
}
