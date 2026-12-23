use super::fill::excel_date;
use super::xlsx::{Cell, Edit, Package, patch_sheet, read_sheet, split_ref};
use crate::domain::field_days::counted_km;
use std::collections::{BTreeMap, BTreeSet, HashMap};

pub const KM_SHEET: &str = "km";
pub const SYNTHESIS_SHEET: &str = "Synthèse_action";
pub const SUMMARY_SHEET: &str = "Résumé_mission_rapace";
pub const KM_FIRST_ROW: u32 = 18;
pub const KM_ROWS: usize = 44;
const KM_TOTAL_ROW: u32 = 62;
const DEFAULT_MOTIF: &str = "Prospection busards";
const MONTHS: [&str; 12] = [
    "janvier",
    "février",
    "mars",
    "avril",
    "mai",
    "juin",
    "juillet",
    "août",
    "septembre",
    "octobre",
    "novembre",
    "décembre",
];

pub struct DayData {
    pub day: String,
    pub author_id: Option<String>,
    pub pseudonym: Option<String>,
    pub staff: bool,
    pub mode: String,
    pub km: i64,
    pub duration_min: Option<i64>,
    pub notes: Option<String>,
}

impl DayData {
    fn counted(&self) -> i64 {
        counted_km(&self.mode, self.km)
    }
}

pub struct KmRow {
    pub date: String,
    pub motif: String,
    pub minutes: Option<i64>,
    pub km: i64,
}

fn hours(minutes: i64) -> f64 {
    (minutes as f64 / 60.0 * 100.0).round() / 100.0
}

fn round1(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

fn sum_minutes(minutes: impl Iterator<Item = Option<i64>>) -> Option<i64> {
    minutes
        .flatten()
        .fold(None, |acc, m| Some(acc.unwrap_or(0) + m))
}

fn day_motif(d: &DayData) -> String {
    let what = d
        .notes
        .as_deref()
        .map(str::trim)
        .filter(|n| !n.is_empty())
        .unwrap_or(DEFAULT_MOTIF);
    let mut m = match &d.pseudonym {
        Some(p) => format!("{p} : {what}"),
        None => what.to_string(),
    };
    if d.mode == "carpool_passenger" {
        m.push_str(" (covoiturage, passager)");
    }
    m
}

pub fn km_rows(days: &[DayData]) -> Vec<KmRow> {
    let volunteers: Vec<&DayData> = days.iter().filter(|d| !d.staff).collect();
    if volunteers.len() <= KM_ROWS {
        return volunteers
            .iter()
            .map(|d| KmRow {
                date: d.day.clone(),
                motif: day_motif(d),
                minutes: d.duration_min,
                km: d.counted(),
            })
            .collect();
    }
    let mut months: BTreeMap<String, Vec<&DayData>> = BTreeMap::new();
    for d in volunteers {
        months.entry(d.day[..7].to_string()).or_default().push(d);
    }
    months
        .into_iter()
        .map(|(month, list)| {
            let people: BTreeSet<&str> =
                list.iter().filter_map(|d| d.author_id.as_deref()).collect();
            let name = month[5..7]
                .parse::<usize>()
                .ok()
                .and_then(|m| MONTHS.get(m.wrapping_sub(1)))
                .copied()
                .unwrap_or_default();
            KmRow {
                date: format!("{month}-01"),
                motif: format!(
                    "{DEFAULT_MOTIF}, {name} {} : {} journée(s), {} bénévole(s)",
                    &month[..4],
                    list.len(),
                    people.len()
                ),
                minutes: sum_minutes(list.iter().map(|d| d.duration_min)),
                km: list.iter().map(|d| d.counted()).sum(),
            }
        })
        .collect()
}

pub struct Summary {
    pub volunteers: i64,
    pub employees: i64,
    pub volunteer_days_8h: f64,
    pub employee_days_8h: f64,
    pub km: i64,
}

pub fn summary(days: &[DayData]) -> Summary {
    let people = |staff: bool| {
        days.iter()
            .filter(|d| d.staff == staff)
            .filter_map(|d| d.author_id.as_deref())
            .collect::<BTreeSet<_>>()
            .len() as i64
    };
    let days_8h = |staff: bool| {
        let minutes: i64 = days
            .iter()
            .filter(|d| d.staff == staff)
            .filter_map(|d| d.duration_min)
            .sum();
        round1(minutes as f64 / 60.0 / 8.0)
    };
    Summary {
        volunteers: people(false),
        employees: people(true),
        volunteer_days_8h: days_8h(false),
        employee_days_8h: days_8h(true),
        km: days.iter().map(DayData::counted).sum(),
    }
}

fn at(r: &str) -> Result<(u32, u32), String> {
    split_ref(r).ok_or_else(|| format!("bad reference {r}"))
}

fn total_cache(v: f64) -> Cell {
    if v == 0.0 {
        Cell::Empty
    } else {
        Cell::Number(v)
    }
}

fn cache_if(
    cells: &BTreeMap<(u32, u32), super::xlsx::ReadCell>,
    edits: &mut BTreeMap<(u32, u32), Edit>,
    r: &str,
    formula: &str,
    v: Cell,
) -> Result<(), String> {
    let pos = at(r)?;
    let same = cells
        .get(&pos)
        .and_then(|c| c.formula.as_deref())
        .is_some_and(|f| f.replace(['$', ' '], "") == formula);
    if same {
        edits.insert(pos, Edit::Cache(v));
    }
    Ok(())
}

pub fn fill_effort(pkg: &mut Package, days: &[DayData]) -> Result<(), String> {
    if days.is_empty() {
        return Ok(());
    }
    let sheets: HashMap<String, String> = pkg.sheets()?.into_iter().collect();
    let ss = pkg.shared_strings()?;
    let rows = km_rows(days);
    let total_hours = (rows
        .iter()
        .filter_map(|r| r.minutes)
        .map(hours)
        .sum::<f64>()
        * 100.0)
        .round()
        / 100.0;
    let total_km: i64 = rows.iter().map(|r| r.km).sum();

    if let Some(p) = sheets.get(KM_SHEET) {
        let xml = pkg.text(p)?;
        let cells = read_sheet(&xml, &ss);
        let mut edits = BTreeMap::new();
        for (i, row) in rows.iter().enumerate() {
            let r = KM_FIRST_ROW + i as u32;
            if let Some(d) = excel_date(&row.date) {
                edits.insert((r, 1), Edit::Write(Cell::Number(d)));
            }
            edits.insert((r, 2), Edit::Write(Cell::Text(row.motif.clone())));
            if let Some(m) = row.minutes {
                edits.insert((r, 3), Edit::Write(Cell::Number(hours(m))));
            }
            edits.insert((r, 4), Edit::Write(Cell::Number(row.km as f64)));
        }
        for (col, v) in [("C", total_hours), ("D", total_km as f64)] {
            let r = format!("{col}{KM_TOTAL_ROW}");
            let first = format!("{col}{KM_FIRST_ROW}");
            let last = format!("{col}{}", KM_FIRST_ROW + KM_ROWS as u32 - 1);
            cache_if(
                &cells,
                &mut edits,
                &r,
                &format!("IF(SUM({first}:{last})=0,\"\",SUM({first}:{last}))"),
                total_cache(v),
            )?;
        }
        let out = patch_sheet(&xml, &edits)?;
        pkg.set(p, out.into_bytes());
    }

    if let Some(p) = sheets.get(SYNTHESIS_SHEET) {
        let xml = pkg.text(p)?;
        let cells = read_sheet(&xml, &ss);
        let mut edits = BTreeMap::new();
        cache_if(
            &cells,
            &mut edits,
            "C10",
            "km!C62",
            total_cache(total_hours),
        )?;
        cache_if(
            &cells,
            &mut edits,
            "D10",
            "km!D62",
            total_cache(total_km as f64),
        )?;
        let out = patch_sheet(&xml, &edits)?;
        pkg.set(p, out.into_bytes());
    }

    if let Some(p) = sheets.get(SUMMARY_SHEET) {
        let xml = pkg.text(p)?;
        let cells = read_sheet(&xml, &ss);
        let s = summary(days);
        let mut edits = BTreeMap::new();
        for (r, v) in [
            ("M9", s.volunteers as f64),
            ("M10", s.employees as f64),
            ("R9", s.volunteer_days_8h),
            ("R10", s.employee_days_8h),
            ("R14", s.km as f64),
        ] {
            edits.insert(at(r)?, Edit::Write(Cell::Number(v)));
        }
        cache_if(
            &cells,
            &mut edits,
            "M11",
            "M9+M10",
            Cell::Number((s.volunteers + s.employees) as f64),
        )?;
        cache_if(
            &cells,
            &mut edits,
            "R11",
            "R9+R10",
            Cell::Number(round1(s.volunteer_days_8h + s.employee_days_8h)),
        )?;
        let out = patch_sheet(&xml, &edits)?;
        pkg.set(p, out.into_bytes());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(day: &str, author: &str, staff: bool, mode: &str, km: i64, min: Option<i64>) -> DayData {
        DayData {
            day: day.into(),
            author_id: Some(author.into()),
            pseudonym: Some(author.into()),
            staff,
            mode: mode.into(),
            km,
            duration_min: min,
            notes: None,
        }
    }

    #[test]
    fn one_row_per_volunteer_day_and_passenger_km_not_counted() {
        let days = [
            d("2026-06-10", "obs_a", false, "car", 80, Some(360)),
            d("2026-06-11", "obs_a", false, "carpool_passenger", 40, None),
            d("2026-06-12", "sal_b", true, "car", 50, Some(480)),
        ];
        let rows = km_rows(&days);
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].motif, "obs_a : Prospection busards");
        assert_eq!(
            rows[1].motif,
            "obs_a : Prospection busards (covoiturage, passager)"
        );
        assert_eq!(rows[1].km, 0);
        let s = summary(&days);
        assert_eq!((s.volunteers, s.employees, s.km), (1, 1, 130));
        assert_eq!((s.volunteer_days_8h, s.employee_days_8h), (0.8, 1.0));
    }

    #[test]
    fn more_than_44_volunteer_days_are_grouped_by_month() {
        let days: Vec<DayData> = (0..45)
            .map(|i| {
                let day = format!("2026-{:02}-{:02}", 5 + i / 28, 1 + i % 28);
                d(
                    &day,
                    if i % 2 == 0 { "a" } else { "b" },
                    false,
                    "car",
                    10,
                    Some(60),
                )
            })
            .collect();
        let rows = km_rows(&days);
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].date, "2026-05-01");
        assert_eq!(
            rows[0].motif,
            "Prospection busards, mai 2026 : 28 journée(s), 2 bénévole(s)"
        );
        assert_eq!((rows[0].minutes, rows[0].km), (Some(1680), 280));
        assert_eq!(
            rows[1].motif,
            "Prospection busards, juin 2026 : 17 journée(s), 2 bénévole(s)"
        );
    }
}
