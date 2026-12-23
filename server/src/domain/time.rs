use chrono::{DateTime, Datelike, Duration, NaiveDate, SecondsFormat, Utc};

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

fn last_sunday(year: i32, month: u32) -> NaiveDate {
    let (y, m) = if month == 12 {
        (year + 1, 1)
    } else {
        (year, month + 1)
    };
    let last = NaiveDate::from_ymd_opt(y, m, 1)
        .and_then(|d| d.pred_opt())
        .unwrap_or_default();
    last - Duration::days(i64::from(last.weekday().num_days_from_sunday()))
}

pub fn paris_offset_hours(utc: DateTime<Utc>) -> i64 {
    let at = |m: u32| {
        last_sunday(utc.year(), m)
            .and_hms_opt(1, 0, 0)
            .unwrap_or_default()
            .and_utc()
    };
    if utc >= at(3) && utc < at(10) { 2 } else { 1 }
}

pub fn paris_date(utc: DateTime<Utc>) -> NaiveDate {
    (utc + Duration::hours(paris_offset_hours(utc))).date_naive()
}

pub fn paris_day(ts: &str) -> Option<NaiveDate> {
    parse(ts).map(paris_date)
}
