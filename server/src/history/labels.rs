use crate::domain::reference::{self as r, Codes};
use crate::domain::time;
use crate::trash::Kind;
use chrono::{Datelike, Duration, NaiveDate, TimeZone, Utc, Weekday};
use serde_json::Value;

pub enum Fmt {
    Text,
    Code(Codes),
    Bool,
    Date,
    Ts,
    Num,
    Coord,
    Moves,
    Link,
}

pub type FieldLabel = (&'static str, &'static str, Fmt);

const OBSERVATION: &[FieldLabel] = &[
    ("observed_at", "Date d'observation", Fmt::Ts),
    ("species", "Espèce", Fmt::Code(r::SPECIES)),
    ("sex", "Sexe", Fmt::Code(r::SEXES)),
    ("breeding_index", "Indice", Fmt::Num),
    ("count", "Effectif", Fmt::Num),
    ("tag_status", "Marquage", Fmt::Code(r::TAG_STATUSES)),
    ("wing_tag_code", "Marque alaire", Fmt::Text),
    ("ring_number", "Bague", Fmt::Text),
    ("melanistic", "Mélanique", Fmt::Bool),
    ("lat", "Latitude", Fmt::Coord),
    ("lon", "Longitude", Fmt::Coord),
    (
        "location_source",
        "Source de la position",
        Fmt::Code(r::LOCATION_SOURCES),
    ),
    ("gps_accuracy_m", "Précision GPS (m)", Fmt::Num),
    ("notes", "Notes", Fmt::Text),
    ("nest_id", "Nid lié", Fmt::Link),
];

const NEST: &[FieldLabel] = &[
    ("species", "Espèce", Fmt::Code(r::SPECIES)),
    ("season_year", "Saison", Fmt::Num),
    ("status", "Statut", Fmt::Code(r::NEST_STATUSES)),
    ("sheet_type", "Type de fiche", Fmt::Code(r::SHEET_TYPES)),
    ("nest_type", "Type de nid", Fmt::Code(r::NEST_TYPES)),
    ("local_code", "Code local", Fmt::Text),
    ("lat", "Latitude", Fmt::Coord),
    ("lon", "Longitude", Fmt::Coord),
    ("commune_insee", "Commune (INSEE)", Fmt::Text),
    ("lieu_dit", "Lieu-dit", Fmt::Text),
    ("pair_found_on", "Couple localisé le", Fmt::Date),
    ("nest_found_on", "Nid localisé le", Fmt::Date),
    ("first_visit_on", "Première visite le", Fmt::Date),
    ("laying_estimated_on", "Ponte estimée le", Fmt::Date),
    ("fledging_on", "Envol le", Fmt::Date),
    ("harvest_on", "Moisson le", Fmt::Date),
    (
        "harvest_precision",
        "Précision de la moisson",
        Fmt::Code(r::DATE_PRECISIONS),
    ),
    (
        "brood_stage_first_visit",
        "Stade de la nichée à la première visite",
        Fmt::Text,
    ),
    ("drone_used", "Drone utilisé", Fmt::Bool),
    ("drone_flights", "Survols de drone", Fmt::Num),
    ("eggs_count", "Œufs", Fmt::Num),
    ("laying_code", "Code ponte", Fmt::Code(r::LAYING_CODES)),
    ("eggs_unhatched", "Œufs non éclos", Fmt::Num),
    ("chicks_max", "Poussins (max)", Fmt::Num),
    ("chicks_dead_in_nest", "Morts au nid", Fmt::Num),
    ("chicks_missing", "Disparus", Fmt::Num),
    ("chicks_ringed", "Bagués", Fmt::Num),
    (
        "fledged_before_harvest",
        "Envolés avant la moisson",
        Fmt::Num,
    ),
    (
        "fledged_after_harvest",
        "Envolés après la moisson",
        Fmt::Num,
    ),
    ("fledged_ringed", "Envolés bagués", Fmt::Num),
    ("dead_after_fledging", "Morts après l'envol", Fmt::Num),
    ("failure_cause", "Cause de l'échec", Fmt::Text),
    ("habitat", "Culture", Fmt::Code(r::HABITATS)),
    (
        "protection_method",
        "Méthode de protection",
        Fmt::Code(r::PROTECTION_METHODS),
    ),
    ("stakes", "Jalonné", Fmt::Bool),
    ("protection_installed_on", "Protection posée le", Fmt::Date),
    ("protection_removed_on", "Protection retirée le", Fmt::Date),
    ("protection_moves", "Déplacements (m)", Fmt::Moves),
    (
        "male_identity",
        "Mâle : identité",
        Fmt::Code(r::ADULT_IDENTITIES),
    ),
    ("male_tag_code", "Mâle : marque alaire", Fmt::Text),
    ("male_ring", "Mâle : bague", Fmt::Text),
    ("male_melanistic", "Mâle mélanique", Fmt::Bool),
    (
        "female_identity",
        "Femelle : identité",
        Fmt::Code(r::ADULT_IDENTITIES),
    ),
    ("female_tag_code", "Femelle : marque alaire", Fmt::Text),
    ("female_ring", "Femelle : bague", Fmt::Text),
    ("female_melanistic", "Femelle mélanique", Fmt::Bool),
    (
        "farmer_agreement",
        "Accord de l'agriculteur",
        Fmt::Code(r::FARMER_AGREEMENTS),
    ),
    ("farmer_contacted_on", "Agriculteur contacté le", Fmt::Date),
    ("remarks", "Remarques", Fmt::Text),
];

const VISIT: &[FieldLabel] = &[
    ("visited_at", "Date de visite", Fmt::Ts),
    ("eggs_seen", "Œufs vus", Fmt::Num),
    ("chicks_seen", "Poussins vus", Fmt::Num),
    ("notes", "Notes", Fmt::Text),
];

const CHICK: &[FieldLabel] = &[
    ("ring_number", "Bague", Fmt::Text),
    ("sex", "Sexe", Fmt::Code(r::CHICK_SEXES)),
    ("weight_g", "Poids (g)", Fmt::Num),
    ("wing_mm", "Aile pliée (mm)", Fmt::Num),
    ("ringed_on", "Bagué le", Fmt::Date),
];

const FIELD_DAY: &[FieldLabel] = &[
    ("day", "Jour", Fmt::Date),
    ("km", "Kilomètres", Fmt::Num),
    ("duration_min", "Durée (min)", Fmt::Num),
    ("mode", "Déplacement", Fmt::Code(r::FIELD_DAY_MODES)),
    ("sector_id", "Secteur", Fmt::Text),
    ("notes", "Motif", Fmt::Text),
    ("staff", "Salarié", Fmt::Bool),
];

pub fn fields(kind: Kind) -> &'static [FieldLabel] {
    match kind {
        Kind::Observation => OBSERVATION,
        Kind::Nest => NEST,
        Kind::Visit => VISIT,
        Kind::Chick => CHICK,
        Kind::FieldDay => FIELD_DAY,
        Kind::Photo | Kind::Video => &[],
    }
}

pub fn kind_label(kind: &str, reverted_to: Option<i64>) -> String {
    match kind {
        "initial" => "État initial".into(),
        "create" => "Création".into(),
        "trash" => "Mise en corbeille".into(),
        "restore" => "Restauration".into(),
        "revert" => match reverted_to {
            Some(n) if n > 0 => format!("Retour à la version {n}"),
            _ => "Annulation de la création".into(),
        },
        _ => "Modification".into(),
    }
}

fn paris_offset(at: chrono::DateTime<Utc>) -> Duration {
    let last_sunday = |month: u32| {
        let next = if month == 12 {
            NaiveDate::from_ymd_opt(at.year() + 1, 1, 1)
        } else {
            NaiveDate::from_ymd_opt(at.year(), month + 1, 1)
        };
        let mut d = next.and_then(|d| d.pred_opt()).unwrap_or_default();
        while d.weekday() != Weekday::Sun {
            d = d.pred_opt().unwrap_or(d);
        }
        Utc.from_utc_datetime(&d.and_hms_opt(1, 0, 0).unwrap_or_default())
    };
    if at >= last_sunday(3) && at < last_sunday(10) {
        Duration::hours(2)
    } else {
        Duration::hours(1)
    }
}

pub fn paris_bound(s: &str, upper: bool) -> Option<String> {
    if !time::valid_date(s) {
        return time::bound(s, upper);
    }
    let d = NaiveDate::parse_from_str(s, "%Y-%m-%d").ok()?;
    let d = if upper { d.succ_opt()? } else { d };
    let midnight = Utc.from_utc_datetime(&d.and_hms_opt(0, 0, 0)?);
    Some(time::fmt(midnight - paris_offset(midnight)))
}

pub fn french_date(s: &str) -> String {
    match (s.get(8..10), s.get(5..7), s.get(0..4)) {
        (Some(d), Some(m), Some(y)) if s.len() >= 10 => format!("{d}/{m}/{y}"),
        _ => s.to_string(),
    }
}

pub fn french_timestamp(s: &str) -> String {
    match time::parse(s) {
        Some(at) => {
            let local = at + paris_offset(at);
            local.format("%d/%m/%Y %H:%M").to_string()
        }
        None => s.to_string(),
    }
}

pub fn text(fmt: &Fmt, v: &Value) -> String {
    let empty = "—".to_string();
    match (fmt, v) {
        (_, Value::Null) => empty,
        (_, Value::String(s)) if s.is_empty() => empty,
        (Fmt::Bool, v) => {
            if v.as_bool().unwrap_or(false) || v.as_i64() == Some(1) {
                "oui".into()
            } else {
                "non".into()
            }
        }
        (Fmt::Code(codes), Value::String(s)) => codes
            .iter()
            .find(|(c, _)| c == s)
            .map_or_else(|| s.clone(), |(_, l)| (*l).to_string()),
        (Fmt::Date, Value::String(s)) => french_date(s),
        (Fmt::Ts, Value::String(s)) => french_timestamp(s),
        (Fmt::Coord, v) => v.as_f64().map_or(empty, |f| format!("{f:.5}")),
        (Fmt::Moves, Value::Array(a)) if a.is_empty() => empty,
        (Fmt::Moves, Value::Array(a)) => a
            .iter()
            .map(|x| format!("{x} m"))
            .collect::<Vec<_>>()
            .join(", "),
        (Fmt::Link, Value::String(_)) => "lié".into(),
        (_, Value::String(s)) => s.clone(),
        (_, v) => v.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_day_filter_covers_the_paris_day() {
        assert_eq!(
            paris_bound("2026-12-24", false).as_deref(),
            Some("2026-12-23T23:00:00.000Z")
        );
        assert_eq!(
            paris_bound("2026-12-24", true).as_deref(),
            Some("2026-12-24T23:00:00.000Z")
        );
        assert_eq!(
            paris_bound("2026-06-10", false).as_deref(),
            Some("2026-06-09T22:00:00.000Z")
        );
        assert_eq!(
            paris_bound("2026-06-10T08:00:00Z", false).as_deref(),
            Some("2026-06-10T08:00:00.000Z")
        );
        assert_eq!(paris_bound("hier", false), None);
    }

    #[test]
    fn timestamps_are_shown_in_paris_time_across_daylight_saving() {
        assert_eq!(
            french_timestamp("2026-06-15T08:00:00.000Z"),
            "15/06/2026 10:00"
        );
        assert_eq!(
            french_timestamp("2026-01-15T08:00:00.000Z"),
            "15/01/2026 09:00"
        );
        assert_eq!(
            french_timestamp("2026-03-29T00:59:00.000Z"),
            "29/03/2026 01:59"
        );
        assert_eq!(
            french_timestamp("2026-03-29T01:00:00.000Z"),
            "29/03/2026 03:00"
        );
        assert_eq!(
            french_timestamp("2026-10-25T00:59:00.000Z"),
            "25/10/2026 02:59"
        );
        assert_eq!(
            french_timestamp("2026-10-25T01:00:00.000Z"),
            "25/10/2026 02:00"
        );
    }

    #[test]
    fn values_read_in_plain_french() {
        assert_eq!(
            text(&Fmt::Code(r::SPECIES), &Value::from("cyaneus")),
            "Busard Saint-Martin"
        );
        assert_eq!(text(&Fmt::Bool, &Value::from(1)), "oui");
        assert_eq!(text(&Fmt::Bool, &Value::from(false)), "non");
        assert_eq!(text(&Fmt::Num, &Value::from(4)), "4");
        assert_eq!(text(&Fmt::Text, &Value::Null), "—");
        assert_eq!(text(&Fmt::Date, &Value::from("2026-05-14")), "14/05/2026");
        assert_eq!(
            text(&Fmt::Moves, &serde_json::json!([10, 25])),
            "10 m, 25 m"
        );
    }
}
