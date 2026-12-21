use chrono::{DateTime, Duration, NaiveDate, SecondsFormat, Utc};

pub fn fmt(dt: DateTime<Utc>) -> String {
    dt.to_rfc3339_opts(SecondsFormat::Millis, true)
}

pub fn now() -> String {
    fmt(Utc::now())
}

pub fn offset_now(delta: Duration) -> String {
    fmt(Utc::now() + delta)
}

pub fn parse(s: &str) -> Option<DateTime<Utc>> {
    DateTime::parse_from_rfc3339(s)
        .ok()
        .map(|d| d.with_timezone(&Utc))
}

pub fn normalize(s: &str) -> Option<String> {
    parse(s).map(fmt)
}

pub fn valid_date(s: &str) -> bool {
    s.len() == 10 && NaiveDate::parse_from_str(s, "%Y-%m-%d").is_ok()
}

pub fn bound(s: &str, upper: bool) -> Option<String> {
    if valid_date(s) {
        let d = NaiveDate::parse_from_str(s, "%Y-%m-%d").ok()?;
        let d = if upper { d.succ_opt()? } else { d };
        return Some(format!("{}T00:00:00.000Z", d.format("%Y-%m-%d")));
    }
    normalize(s).map(|n| if upper { bump(&n) } else { n })
}

pub fn bump(ts: &str) -> String {
    match parse(ts) {
        Some(d) => fmt(d + Duration::milliseconds(1)),
        None => now(),
    }
}
