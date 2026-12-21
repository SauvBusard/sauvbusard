use crate::domain::reference::SPECIES;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use std::collections::HashMap;

pub type Params = HashMap<String, String>;

pub fn encode_cursor(parts: &[&str]) -> String {
    URL_SAFE_NO_PAD.encode(parts.join("|"))
}

pub fn decode_cursor(c: &str, n: usize) -> ApiResult<Vec<String>> {
    let bad = || ApiError::invalid("cursor", "invalid cursor");
    let raw = URL_SAFE_NO_PAD.decode(c).map_err(|_| bad())?;
    let s = String::from_utf8(raw).map_err(|_| bad())?;
    let parts: Vec<String> = s.splitn(n, '|').map(str::to_string).collect();
    if parts.len() != n {
        return Err(bad());
    }
    Ok(parts)
}

pub fn pair_cursor(p: &Params) -> ApiResult<Option<(String, String)>> {
    match p.get("cursor") {
        None => Ok(None),
        Some(c) => {
            let mut v = decode_cursor(c, 2)?;
            let b = v.pop().unwrap_or_default();
            let a = v.pop().unwrap_or_default();
            Ok(Some((a, b)))
        }
    }
}

pub fn limit(p: &Params, default: i64, max: i64) -> ApiResult<i64> {
    match p.get("limit") {
        None => Ok(default),
        Some(s) => match s.parse::<i64>() {
            Ok(n) if (1..=max).contains(&n) => Ok(n),
            _ => Err(ApiError::invalid(
                "limit",
                &format!("must be between 1 and {max}"),
            )),
        },
    }
}

pub fn bbox(p: &Params) -> ApiResult<Option<(f64, f64, f64, f64)>> {
    let Some(s) = p.get("bbox") else {
        return Ok(None);
    };
    let v: Vec<f64> = s.split(',').filter_map(|x| x.trim().parse().ok()).collect();
    if v.len() != 4 || s.split(',').count() != 4 || v[0] > v[2] || v[1] > v[3] {
        return Err(ApiError::invalid(
            "bbox",
            "expected min_lon,min_lat,max_lon,max_lat",
        ));
    }
    Ok(Some((v[0], v[1], v[2], v[3])))
}

pub fn list_of(p: &Params, key: &str, allowed: &[&str]) -> ApiResult<Vec<String>> {
    let Some(s) = p.get(key) else {
        return Ok(Vec::new());
    };
    let items: Vec<String> = s
        .split(',')
        .map(|x| x.trim().to_string())
        .filter(|x| !x.is_empty())
        .collect();
    if let Some(bad) = items.iter().find(|i| !allowed.contains(&i.as_str())) {
        return Err(ApiError::validation(vec![FieldError::new(
            key,
            format!("unknown value {bad}"),
        )]));
    }
    Ok(items)
}

pub fn species(p: &Params) -> ApiResult<Vec<String>> {
    let codes: Vec<&str> = SPECIES.iter().map(|(c, _)| *c).collect();
    list_of(p, "species", &codes)
}

pub fn time_bound(p: &Params, key: &str, upper: bool) -> ApiResult<Option<String>> {
    match p.get(key) {
        None => Ok(None),
        Some(s) => match time::bound(s, upper) {
            Some(v) => Ok(Some(v)),
            None => Err(ApiError::invalid(
                key,
                "expected a date or an RFC 3339 timestamp",
            )),
        },
    }
}

pub fn flag(p: &Params, key: &str) -> ApiResult<bool> {
    match p.get(key).map(String::as_str) {
        None | Some("false") | Some("0") => Ok(false),
        Some("true") | Some("1") => Ok(true),
        Some(_) => Err(ApiError::invalid(key, "must be true or false")),
    }
}

pub fn int(p: &Params, key: &str) -> ApiResult<Option<i64>> {
    match p.get(key) {
        None => Ok(None),
        Some(s) => s
            .parse()
            .map(Some)
            .map_err(|_| ApiError::invalid(key, "must be an integer")),
    }
}

pub fn page(items: Vec<serde_json::Value>, next: Option<(String, String)>) -> serde_json::Value {
    let cursor = next.map(|(a, b)| encode_cursor(&[&a, &b]));
    serde_json::json!({ "items": items, "next_cursor": cursor })
}
