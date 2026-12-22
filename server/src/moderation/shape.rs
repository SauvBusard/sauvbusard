use super::Target;
use crate::domain::actor::Actor;
use crate::domain::lookups::Lookups;
use crate::domain::spec::Obj;
use serde_json::Value;

fn author_of(m: &Obj) -> Option<String> {
    m.get("author_id")
        .and_then(Value::as_str)
        .map(str::to_owned)
}

fn shape_media(lk: &Lookups, viewer: &Actor, m: &mut Obj, parent_hidden: bool) {
    for (key, target) in [("photos", Target::Photo), ("videos", Target::Video)] {
        let Some(Value::Array(items)) = m.remove(key) else {
            continue;
        };
        let mut kept = Vec::new();
        if !parent_hidden {
            for mut item in items {
                let id = item["id"].as_str().unwrap_or_default().to_string();
                let author = item["author_id"].as_str().map(str::to_owned);
                if lk.is_blocked(author.as_deref()) {
                    continue;
                }
                let review = lk.under_review(target, &id);
                if review && !viewer.is_admin() && !viewer.is_author(author.as_deref()) {
                    continue;
                }
                item["under_review"] = Value::Bool(review);
                kept.push(item);
            }
        }
        m.insert(key.into(), Value::Array(kept));
    }
}

fn hide_author(m: &mut Obj) {
    m.insert("author_id".into(), Value::Null);
    m.insert("author_pseudonym".into(), Value::Null);
}

pub fn observation(lk: &Lookups, viewer: &Actor, m: &mut Obj) {
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let author = author_of(m);
    let hidden = lk.is_blocked(author.as_deref());
    let review = lk.under_review(Target::Observation, &id);
    m.insert("author_hidden".into(), Value::Bool(hidden));
    m.insert("under_review".into(), Value::Bool(review));
    if hidden || (review && !viewer.is_admin() && !viewer.is_author(author.as_deref())) {
        m.insert("notes".into(), Value::String(String::new()));
    }
    shape_media(lk, viewer, m, hidden);
    if hidden {
        hide_author(m);
    }
}

pub fn nest(lk: &Lookups, viewer: &Actor, m: &mut Obj) {
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let author = author_of(m);
    let hidden = match m.get("author_hidden") {
        Some(Value::Bool(b)) => *b,
        _ => lk.is_blocked(author.as_deref()),
    };
    let review = lk.under_review(Target::Nest, &id);
    m.insert("author_hidden".into(), Value::Bool(hidden));
    m.insert("under_review".into(), Value::Bool(review));
    if review && !viewer.is_admin() && !viewer.is_author(author.as_deref()) {
        m.insert("remarks".into(), Value::Null);
    }
    shape_media(lk, viewer, m, hidden);
    if hidden {
        hide_author(m);
    }
}
