use super::xlsx::{Cell, Edit, Package, col_index, patch_sheet, read_sheet, split_ref};
use crate::domain::spec::Obj;
use chrono::NaiveDate;
use serde_json::Value;
use std::collections::{BTreeMap, HashMap};

pub const SHEETS_PER_BOOK: usize = 30;
pub const CHICK_ROWS: usize = 7;
pub const DATA_SHEET: &str = "Données";
pub const RECAP_SHEET: &str = "bordereaux_de_nid";
pub const COMMUNE_SHEET: &str = "Commune";
pub const DEPARTEMENT_SHEET: &str = "Département";
pub const YEAR_CELL: (u32, u32) = (32, 17);
const RECAP_FIRST_ROW: u32 = 5;

pub fn fiche(k: usize) -> String {
    format!("fiche_nid_N{k}")
}

pub fn required_sheets() -> Vec<String> {
    let mut v: Vec<String> = [DATA_SHEET, RECAP_SHEET, COMMUNE_SHEET, DEPARTEMENT_SHEET]
        .iter()
        .map(|s| s.to_string())
        .collect();
    v.extend((1..=SHEETS_PER_BOOK).map(fiche));
    v
}

pub fn species(code: &str) -> Option<&'static str> {
    Some(match code {
        "pygargus" => "Busard Cendré",
        "cyaneus" => "Busard Saint Martin",
        "aeruginosus" => "Busard des Roseaux",
        "macrourus" => "Busard Pâle",
        "maillardi" => "Busard de Maillard",
        _ => return None,
    })
}

pub fn nest_type(code: &str) -> Option<&'static str> {
    Some(match code {
        "birth" => "Naissance",
        "host" => "Accueil",
        "care_center" => "CDS",
        "hack" => "Taquet",
        "release_site" => "Site de lâcher",
        _ => return None,
    })
}

pub fn breeding_index(i: i64) -> Option<&'static str> {
    Some(match i {
        1 => "Observations pendant la période de reproduction dans un milieu favorable",
        2 => "Comportement territorial (parade)",
        3 => "Cris d'alarme ou autre comportement agité suggérant la présence d'un nid",
        4 => "Transport de matériel, construction de nid",
        5 => "Passage de proie",
        6 => "Adulte gagnant un nid",
        7 => "Nid avec œuf (s)",
        8 => "Nid avec poussin (s)",
        9 => "Juvénile volant pour nid non visité",
        _ => return None,
    })
}

pub fn habitat(code: &str) -> Option<&'static str> {
    Some(match code {
        "AVO" => "Avoine",
        "BAB" => "Bande-abri",
        "BLE" => "Blé non barbu",
        "BLB" => "Blé barbu",
        "CIV" => "CIVE",
        "COL" => "Colza",
        "CF" => "Coupe forestière",
        "DAC" => "Dactyle",
        "FET" => "Fétuque",
        "FRI" => "Friche",
        "PRA" => "Graminées diverses (prairie)",
        "JAC" => "Jachère\u{a0}",
        "LAH" => "Lande humide (bruyères, molinie,bourdaine)",
        "LAS" => "Lande sèche (genêts et ajoncs, bruyère)",
        "LUZ" => "Luzerne",
        "MAR" => "Marais",
        "ORP" => "Orge de printemps",
        "ORH" => "Orge d'hiver",
        "PIN" => "Pinède âge indeterminé",
        "POI" => "Pois",
        "RAY" => "Ray-grass",
        "FEU" => "Régénération feuillus",
        "RON" => "Roncier, soude, clématite (buisson)",
        "ROS" => "Roselière",
        "AUT" => "Autre culture (préciser dans les remarques)",
        _ => return None,
    })
}

pub fn protection(code: &str) -> Option<&'static str> {
    Some(match code {
        "NON" => "Pas d'intervention",
        "CGT" => "Cage-traîneau",
        "CAG" => "Cage sans fond",
        "SA" => "Système anti-verse",
        "DEG" => "Déplacement+grillage",
        "DEP" => "Déplacement",
        "JAL" => "Jalons",
        "BOT" => "Bottes de paille",
        "CEL" => "Clôture électrique",
        "INJ" => "Injection autre nid",
        "NTM" => "Nid trouvé à la moisson",
        "CDS" => "Centre de soins",
        "CANM" => "Carré non moissonné",
        "AUT" => "Autre",
        _ => return None,
    })
}

pub fn adult_identity(code: &str) -> Option<&'static str> {
    Some(match code {
        "ringed" => "bagué",
        "not_ringed" => "non_bagué",
        "tagged_read" => "marqué lu",
        "tagged_unread" => "marqué_non_lu",
        "not_tagged" => "non_marqué",
        "unknown" => "inconnu",
        _ => return None,
    })
}

pub fn chick_sex(code: &str) -> Option<&'static str> {
    Some(match code {
        "?" => "?",
        "female" => "Femelle",
        "female_probable" => "Femelle?",
        "male" => "Mâle",
        "male_probable" => "Mâle?",
        _ => return None,
    })
}

pub fn harvest_precision(code: &str) -> Option<&'static str> {
    Some(match code {
        "exact" => "Exacte",
        "before" => "Avant",
        "after" => "Apres",
        _ => return None,
    })
}

pub fn yes_no(b: bool) -> &'static str {
    if b { "OUI" } else { "NON" }
}

#[derive(Default)]
pub struct Geo {
    pub communes: HashMap<String, String>,
    pub departements: HashMap<String, String>,
    pub regions: HashMap<String, String>,
}

fn insee_of(c: &Cell) -> Option<String> {
    match c {
        Cell::Number(n) if *n >= 1000.0 && n.fract() == 0.0 => Some(format!("{:05}", *n as i64)),
        Cell::Text(t) if t.trim().len() == 5 => Some(t.trim().to_uppercase()),
        _ => None,
    }
}

fn dep_code(insee: &str) -> String {
    if insee.starts_with("97") {
        insee[..3].to_string()
    } else {
        insee[..2].to_string()
    }
}

fn text_of(c: &Cell) -> Option<String> {
    match c {
        Cell::Text(t) if !t.trim().is_empty() => Some(t.trim().to_string()),
        _ => None,
    }
}

impl Geo {
    pub fn read(pkg: &Package) -> Result<Geo, String> {
        let sheets: HashMap<String, String> = pkg.sheets()?.into_iter().collect();
        let ss = pkg.shared_strings()?;
        let mut geo = Geo::default();
        let commune = pkg.text(sheets.get(COMMUNE_SHEET).ok_or("no Commune sheet")?)?;
        let cells = read_sheet(&commune, &ss);
        let headers: HashMap<u32, String> = cells
            .iter()
            .filter(|((r, _), _)| *r == 1)
            .filter_map(|((_, c), v)| text_of(&v.value).map(|t| (*c, t)))
            .collect();
        for ((r, c), v) in &cells {
            if *r < 2 || *c <= col_index("H") {
                continue;
            }
            let Some(insee) = insee_of(&v.value) else {
                continue;
            };
            let Some(dep) = headers.get(&(c - 1)) else {
                continue;
            };
            if let Some(name) = cells.get(&(*r, c - 1)).and_then(|n| text_of(&n.value)) {
                geo.communes.entry(insee.clone()).or_insert(name);
                geo.departements
                    .entry(dep_code(&insee))
                    .or_insert_with(|| dep.clone());
            }
        }
        let dep = pkg.text(
            sheets
                .get(DEPARTEMENT_SHEET)
                .ok_or("no Département sheet")?,
        )?;
        let cells = read_sheet(&dep, &ss);
        let first = col_index("H");
        let headers: HashMap<u32, String> = cells
            .iter()
            .filter(|((r, c), _)| *r == 1 && *c >= first)
            .filter_map(|((_, c), v)| text_of(&v.value).map(|t| (*c, t)))
            .collect();
        for ((r, c), v) in &cells {
            if *r < 2 {
                continue;
            }
            if let (Some(region), Some(d)) = (headers.get(c), text_of(&v.value)) {
                geo.regions.entry(d).or_insert_with(|| region.clone());
            }
        }
        Ok(geo)
    }
}

pub struct NestData {
    pub nest: Obj,
    pub sector_name: Option<String>,
    pub farmer_contact: Option<String>,
    pub author_volunteer: Option<String>,
    pub ringer_volunteer: Option<String>,
    pub coordinator_volunteer: Option<String>,
    pub observed_index: Option<i64>,
    pub chicks: Vec<Obj>,
}

fn s<'a>(m: &'a Obj, k: &str) -> Option<&'a str> {
    m.get(k)
        .and_then(Value::as_str)
        .filter(|v| !v.trim().is_empty())
}

fn i(m: &Obj, k: &str) -> Option<i64> {
    m.get(k).and_then(Value::as_i64)
}

fn b(m: &Obj, k: &str) -> bool {
    m.get(k).and_then(Value::as_bool).unwrap_or(false)
}

pub fn excel_date(iso: &str) -> Option<f64> {
    let d = NaiveDate::parse_from_str(iso.get(..10)?, "%Y-%m-%d").ok()?;
    let base = NaiveDate::from_ymd_opt(1899, 12, 30)?;
    Some((d - base).num_days() as f64)
}

fn volunteer(v: &Option<String>) -> Cell {
    Cell::Number(
        v.as_deref()
            .and_then(|x| x.parse::<f64>().ok())
            .unwrap_or(0.0),
    )
}

pub fn index_of(n: &NestData) -> Option<i64> {
    let m = &n.nest;
    let young = i(m, "chicks_max").unwrap_or(0) > 0
        || i(m, "fledged_before_harvest").unwrap_or(0) > 0
        || i(m, "fledged_after_harvest").unwrap_or(0) > 0;
    let derived = if young {
        Some(8)
    } else if i(m, "eggs_count").unwrap_or(0) > 0 {
        Some(7)
    } else {
        None
    };
    [n.observed_index.filter(|x| (1..=9).contains(x)), derived]
        .into_iter()
        .flatten()
        .max()
}

type Cells = BTreeMap<(u32, u32), Cell>;

fn put(cells: &mut Cells, r: &str, v: Option<Cell>) {
    let Some(v) = v else { return };
    if let Some(at) = split_ref(r) {
        cells.insert(at, v);
    }
}

fn text(v: Option<&str>) -> Option<Cell> {
    v.map(|t| Cell::Text(t.to_string()))
}

fn num(v: Option<i64>) -> Option<Cell> {
    v.map(|n| Cell::Number(n as f64))
}

fn date(v: Option<&str>) -> Option<Cell> {
    v.and_then(excel_date).map(Cell::Number)
}

fn mapped(v: Option<&str>, f: fn(&str) -> Option<&'static str>) -> Result<Option<Cell>, String> {
    match v {
        None => Ok(None),
        Some(code) => match f(code) {
            Some(label) => Ok(Some(Cell::Text(label.to_string()))),
            None => Err(format!("no national value for code {code}")),
        },
    }
}

pub fn fiche_cells(n: &NestData, rank: usize, geo: &Geo) -> Result<Cells, String> {
    let m = &n.nest;
    let mut c = Cells::new();
    put(&mut c, "C2", Some(Cell::Text(format!("N°: {rank}"))));
    if s(m, "species") != Some("unknown") {
        put(&mut c, "F2", mapped(s(m, "species"), species)?);
    }
    let insee = s(m, "commune_insee").map(str::to_uppercase);
    let dep_name = insee
        .as_deref()
        .filter(|x| x.len() == 5)
        .map(dep_code)
        .or_else(|| s(m, "departement_code").map(str::to_string))
        .and_then(|d| geo.departements.get(&d).cloned());
    put(
        &mut c,
        "K2",
        text(
            dep_name
                .as_ref()
                .and_then(|d| geo.regions.get(d))
                .map(String::as_str),
        ),
    );
    put(&mut c, "C4", text(dep_name.as_deref()));
    put(&mut c, "L4", Some(volunteer(&n.author_volunteer)));
    put(&mut c, "J4", text(s(m, "local_code")));
    put(
        &mut c,
        "C5",
        text(
            insee
                .as_ref()
                .and_then(|x| geo.communes.get(x))
                .map(String::as_str),
        ),
    );
    put(&mut c, "C6", text(s(m, "lieu_dit")));
    for (r, k) in [("J6", "lat"), ("J7", "lon")] {
        let v = m
            .get(k)
            .and_then(Value::as_f64)
            .map(|x| (x * 1e5).round() / 1e5);
        put(&mut c, r, v.map(Cell::Number));
    }
    put(&mut c, "E9", text(index_of(n).and_then(breeding_index)));
    put(&mut c, "D11", date(s(m, "pair_found_on")));
    put(&mut c, "D12", date(s(m, "nest_found_on")));
    put(&mut c, "D13", date(s(m, "first_visit_on")));
    put(&mut c, "G11", mapped(s(m, "habitat"), habitat)?);
    put(&mut c, "J13", text(s(m, "brood_stage_first_visit")));
    put(&mut c, "L11", text(Some(yes_no(b(m, "drone_used")))));
    put(&mut c, "L12", num(i(m, "drone_flights")));
    put(&mut c, "A16", text(s(m, "sheet_type")));
    put(&mut c, "B16", mapped(s(m, "nest_type"), nest_type)?);
    put(
        &mut c,
        "D16",
        mapped(s(m, "protection_method"), protection)?,
    );
    put(&mut c, "H16", text(Some(yes_no(b(m, "stakes")))));
    put(&mut c, "J16", date(s(m, "protection_installed_on")));
    put(&mut c, "K16", date(s(m, "protection_removed_on")));
    let moves: Vec<i64> = m
        .get("protection_moves")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_i64).collect())
        .unwrap_or_default();
    for (idx, d) in moves.iter().take(6).enumerate() {
        put(
            &mut c,
            &format!("{}19", ["D", "E", "F", "G", "H", "I"][idx]),
            num(Some(*d)),
        );
    }
    put(&mut c, "D21", num(i(m, "eggs_count")));
    put(&mut c, "E21", text(s(m, "laying_code")));
    put(&mut c, "I21", text(s(m, "failure_cause")));
    put(&mut c, "D22", num(i(m, "eggs_unhatched")));
    put(&mut c, "I22", num(i(m, "chicks_ringed")));
    put(&mut c, "D23", num(i(m, "chicks_max")));
    put(&mut c, "D24", num(i(m, "chicks_dead_in_nest")));
    put(&mut c, "I24", num(i(m, "fledged_ringed")));
    put(&mut c, "D25", num(i(m, "chicks_missing")));
    put(&mut c, "I25", num(i(m, "dead_after_fledging")));
    put(&mut c, "D27", num(i(m, "fledged_before_harvest")));
    put(&mut c, "D28", date(s(m, "harvest_on")));
    put(
        &mut c,
        "E28",
        mapped(s(m, "harvest_precision"), harvest_precision)?,
    );
    put(&mut c, "D29", num(i(m, "fledged_after_harvest")));
    for (row, who) in [(28, "female"), (29, "male")] {
        put(
            &mut c,
            &format!("H{row}"),
            mapped(s(m, &format!("{who}_identity")), adult_identity)?,
        );
        put(
            &mut c,
            &format!("J{row}"),
            text(s(m, &format!("{who}_tag_code"))),
        );
        put(
            &mut c,
            &format!("K{row}"),
            text(s(m, &format!("{who}_ring"))),
        );
        put(
            &mut c,
            &format!("L{row}"),
            text(Some(yes_no(b(m, &format!("{who}_melanistic"))))),
        );
    }
    put(&mut c, "E31", Some(volunteer(&n.ringer_volunteer)));
    put(&mut c, "J31", Some(volunteer(&n.coordinator_volunteer)));
    for (idx, ch) in n.chicks.iter().take(CHICK_ROWS).enumerate() {
        let r = 34 + idx;
        put(&mut c, &format!("A{r}"), text(s(ch, "ring_number")));
        put(&mut c, &format!("B{r}"), num(i(ch, "weight_g")));
        put(&mut c, &format!("C{r}"), mapped(s(ch, "sex"), chick_sex)?);
        put(&mut c, &format!("D{r}"), num(i(ch, "wing_mm")));
        put(&mut c, &format!("F{r}"), date(s(ch, "ringed_on")));
    }
    put(&mut c, "A42", text(s(m, "remarks")));
    put(
        &mut c,
        "C75",
        text(n.farmer_contact.as_deref().filter(|x| !x.trim().is_empty())),
    );
    put(&mut c, "C78", date(s(m, "farmer_contacted_on")));
    Ok(c)
}

fn reference_to(formula: &str, sheet: &str) -> Option<(u32, u32)> {
    let f = formula.trim();
    let prefix = format!("{sheet}!");
    if let Some(r) = f.strip_prefix(&prefix) {
        return split_ref(r).filter(|_| r.chars().all(|c| c == '$' || c.is_ascii_alphanumeric()));
    }
    let inner = f.strip_prefix("IF(")?.strip_suffix(')')?;
    let (lhs, rest) = inner.split_once("=\"\",\"\",")?;
    let r = lhs.strip_prefix(&prefix)?;
    (rest == lhs).then(|| split_ref(r)).flatten()
}

pub fn fill(
    template: &Package,
    geo: &Geo,
    year: i64,
    nests: &[NestData],
    first_rank: usize,
    days: &[super::effort::DayData],
) -> Result<Vec<u8>, String> {
    let mut pkg = template.clone();
    let sheets: HashMap<String, String> = pkg.sheets()?.into_iter().collect();
    let path = |name: &str| {
        sheets
            .get(name)
            .cloned()
            .ok_or_else(|| format!("template has no sheet {name}"))
    };
    let mut data = BTreeMap::new();
    data.insert(YEAR_CELL, Edit::Write(Cell::Number(year as f64)));
    let p = path(DATA_SHEET)?;
    let xml = patch_sheet(&pkg.text(&p)?, &data)?;
    pkg.set(&p, xml.into_bytes());

    let ss = pkg.shared_strings()?;
    let recap_path = path(RECAP_SHEET)?;
    let recap_xml = pkg.text(&recap_path)?;
    let recap = read_sheet(&recap_xml, &ss);
    let mut recap_edits = BTreeMap::new();
    for k in 1..=SHEETS_PER_BOOK {
        let rank = first_rank + k - 1;
        let row = RECAP_FIRST_ROW + k as u32 - 1;
        let sheet = fiche(k);
        let cells = match nests.get(k - 1) {
            Some(n) => fiche_cells(n, rank, geo)?,
            None => {
                let mut c = Cells::new();
                put(&mut c, "C2", Some(Cell::Text(format!("N°: {rank}"))));
                c
            }
        };
        let mut edits: BTreeMap<_, _> = cells
            .iter()
            .map(|(at, v)| (*at, Edit::Write(v.clone())))
            .collect();
        let p = path(&sheet)?;
        let fiche_xml = pkg.text(&p)?;
        let year_cell = split_ref("I2").ok_or("bad ref")?;
        if read_sheet(&fiche_xml, &ss)
            .get(&year_cell)
            .is_none_or(|c| c.formula.is_none())
        {
            edits.insert(year_cell, Edit::Write(Cell::Number(year as f64)));
        }
        let xml = patch_sheet(&fiche_xml, &edits)?;
        pkg.set(&p, xml.into_bytes());
        recap_edits.insert((row, 1), Edit::Write(Cell::Text(format!("N°: {rank}"))));
        let Some(n) = nests.get(k - 1) else { continue };
        if let Some(name) = &n.sector_name {
            recap_edits.insert((row, col_index("D")), Edit::Write(Cell::Text(name.clone())));
            recap_edits.insert((row, col_index("E")), Edit::Write(Cell::Text(name.clone())));
        }
        if let Some(d) = s(&n.nest, "laying_estimated_on").and_then(excel_date) {
            recap_edits.insert((row, col_index("AG")), Edit::Write(Cell::Number(d)));
        }
        for ((r, c), rc) in recap.range((row, 0)..(row + 1, 0)) {
            let Some(f) = &rc.formula else { continue };
            if recap_edits.contains_key(&(*r, *c)) {
                continue;
            }
            let value = if f.replace('$', "") == format!("{DATA_SHEET}!Q32") {
                Some(Cell::Number(year as f64))
            } else {
                reference_to(f, &sheet).and_then(|at| cells.get(&at).cloned())
            };
            if let Some(v) = value {
                recap_edits.insert((*r, *c), Edit::Cache(v));
            }
        }
    }
    let xml = patch_sheet(&recap_xml, &recap_edits)?;
    pkg.set(&recap_path, xml.into_bytes());
    super::effort::fill_effort(&mut pkg, days)?;
    pkg.finish_for_recalc()?;
    pkg.write()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn excel_dates() {
        assert_eq!(excel_date("2026-03-01"), Some(46082.0));
        assert_eq!(excel_date("1900-03-01"), Some(61.0));
    }

    #[test]
    fn recognises_copy_formulas() {
        assert_eq!(
            reference_to("fiche_nid_N3!$J$6", "fiche_nid_N3"),
            Some((6, 10))
        );
        assert_eq!(
            reference_to(
                "IF(fiche_nid_N3!$D$11=\"\",\"\",fiche_nid_N3!$D$11)",
                "fiche_nid_N3"
            ),
            Some((11, 4))
        );
        assert_eq!(reference_to("fiche_nid_N30!$J$6", "fiche_nid_N3"), None);
        assert_eq!(
            reference_to("MAX(fiche_nid_N3!$D$34:$D$40)", "fiche_nid_N3"),
            None
        );
    }
}
