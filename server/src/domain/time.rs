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
        return Some(fmt(paris_midnight(d)?));
    }
    normalize(s).map(|n| if upper { bump(&n) } else { n })
}

pub fn paris_midnight(d: NaiveDate) -> Option<DateTime<Utc>> {
    let midnight = d.and_hms_opt(0, 0, 0)?.and_utc();
    Some(midnight - Duration::hours(paris_offset_hours(midnight)))
}

pub fn paris_sql(col: &str) -> String {
    let switch = |month: &str| {
        format!("date(substr({col}, 1, 4) || '-{month}-01', 'weekday 0', '-7 days') || 'T01:00:00'")
    };
    format!(
        "datetime({col}, CASE WHEN {col} >= {} AND {col} < {} THEN '+2 hours' ELSE '+1 hours' END)",
        switch("04"),
        switch("11")
    )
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_bare_date_bounds_the_paris_day_across_daylight_saving() {
        for (day, lower, upper) in [
            (
                "2026-12-24",
                "2026-12-23T23:00:00.000Z",
                "2026-12-24T23:00:00.000Z",
            ),
            (
                "2026-06-10",
                "2026-06-09T22:00:00.000Z",
                "2026-06-10T22:00:00.000Z",
            ),
            (
                "2026-03-29",
                "2026-03-28T23:00:00.000Z",
                "2026-03-29T22:00:00.000Z",
            ),
            (
                "2026-10-25",
                "2026-10-24T22:00:00.000Z",
                "2026-10-25T23:00:00.000Z",
            ),
            (
                "2026-01-01",
                "2025-12-31T23:00:00.000Z",
                "2026-01-01T23:00:00.000Z",
            ),
        ] {
            assert_eq!(bound(day, false).as_deref(), Some(lower), "{day}");
            assert_eq!(bound(day, true).as_deref(), Some(upper), "{day}");
        }
        assert_eq!(
            bound("2026-06-10T08:00:00+02:00", false).as_deref(),
            Some("2026-06-10T06:00:00.000Z")
        );
        assert_eq!(
            bound("2026-06-10T08:00:00Z", true).as_deref(),
            Some("2026-06-10T08:00:00.001Z")
        );
        assert_eq!(bound("hier", false), None);
    }

    #[test]
    fn paris_day_of_a_timestamp_matches_its_bounds() {
        for ts in [
            "2026-12-23T23:30:00.000Z",
            "2026-06-09T22:30:00.000Z",
            "2026-03-29T00:59:00.000Z",
            "2026-03-29T01:00:00.000Z",
            "2026-10-25T00:59:00.000Z",
            "2026-10-25T01:00:00.000Z",
            "2025-12-31T23:30:00.000Z",
        ] {
            let day = paris_day(ts).expect("day").to_string();
            let lower = bound(&day, false).expect("lower");
            let upper = bound(&day, true).expect("upper");
            assert!(lower.as_str() <= ts && ts < upper.as_str(), "{ts} in {day}");
        }
    }
}
