use super::actor::Actor;
use super::spec::Obj;
use serde_json::Value;

fn int(m: &Obj, k: &str) -> Option<i64> {
    m.get(k).and_then(Value::as_i64)
}

fn str_of<'a>(m: &'a Obj, k: &str) -> Option<&'a str> {
    m.get(k).and_then(Value::as_str)
}

pub fn is_sensitive_observation(m: &Obj) -> bool {
    int(m, "breeding_index").unwrap_or(0) >= 3
}

pub fn observation(m: &mut Obj) {
    let sensitive = is_sensitive_observation(m);
    m.insert("sensitive".into(), Value::Bool(sensitive));
    m.insert("location_precision".into(), Value::from("exact"));
}

pub fn nest(m: &mut Obj, viewer: &Actor) {
    if !viewer.can_edit(str_of(m, "author_id"), str_of(m, "sector_id")) {
        m.insert("farmer_contact".into(), Value::Null);
    }
    m.insert("location_precision".into(), Value::from("exact"));
    let before = int(m, "fledged_before_harvest");
    let after = int(m, "fledged_after_harvest");
    let total = if before.is_none() && after.is_none() {
        None
    } else {
        Some(before.unwrap_or(0) + after.unwrap_or(0))
    };
    m.insert(
        "fledged_total".into(),
        total.map_or(Value::Null, Value::from),
    );
    let moves: i64 = m
        .get("protection_moves")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_i64).sum())
        .unwrap_or(0);
    m.insert("protection_moves_total_m".into(), Value::from(moves));
}
