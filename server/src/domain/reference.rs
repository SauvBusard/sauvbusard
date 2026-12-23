pub type Codes = &'static [(&'static str, &'static str)];

pub const SPECIES: Codes = &[
    ("pygargus", "Busard cendré"),
    ("cyaneus", "Busard Saint-Martin"),
    ("aeruginosus", "Busard des roseaux"),
    ("macrourus", "Busard pâle"),
    ("maillardi", "Busard de Maillard"),
    ("unknown", "Busard indéterminé"),
];

pub type SpeciesMeta = (
    &'static str,
    Option<&'static str>,
    Option<i64>,
    &'static str,
    &'static str,
);

pub const SPECIES_META: &[SpeciesMeta] = &[
    ("pygargus", Some("CP"), Some(2887), "Circus pygargus", "BC"),
    ("cyaneus", Some("CC"), Some(2881), "Circus cyaneus", "BSM"),
    (
        "aeruginosus",
        Some("CA"),
        Some(2878),
        "Circus aeruginosus",
        "BDR",
    ),
    (
        "macrourus",
        Some("CM"),
        Some(2884),
        "Circus macrourus",
        "BP",
    ),
    ("maillardi", Some("CI"), None, "Circus maillardi", "BM"),
    ("unknown", None, None, "Circus sp.", "B?"),
];

pub fn national_species_code(species: &str) -> Option<&'static str> {
    SPECIES_META
        .iter()
        .find(|m| m.0 == species)
        .and_then(|m| m.1)
}

pub const SEXES: Codes = &[
    ("male", "Mâle"),
    ("female", "Femelle"),
    ("pair", "Couple"),
    ("immature", "Immature"),
    ("female_type", "Type femelle"),
    ("unknown", "Indéterminé"),
];

pub const BREEDING_INDICES: &[(i64, &str)] = &[
    (0, "Hors reproduction"),
    (
        1,
        "Observation pendant la période de reproduction dans un milieu favorable",
    ),
    (2, "Comportement territorial (parade)"),
    (
        3,
        "Cris d'alarme ou autre comportement agité suggérant la présence d'un nid",
    ),
    (4, "Transport de matériel, construction de nid"),
    (5, "Passage de proie"),
    (6, "Adulte gagnant un nid"),
    (7, "Nid avec œuf(s)"),
    (8, "Nid avec poussin(s)"),
    (9, "Juvénile volant (pour nid non visité)"),
];

pub const TAG_STATUSES: Codes = &[
    ("no", "Non marqué"),
    ("unread", "Marque non lue"),
    ("read", "Marque lue"),
    ("undefined", "Indéterminé"),
];

pub const LOCATION_SOURCES: Codes = &[("gps", "GPS"), ("map", "Carte")];

pub const NEST_STATUSES: Codes = &[
    ("suspected", "Nid supposé"),
    ("located", "Nid localisé"),
    ("marked", "Nid localisé et jalonné"),
    ("protected", "Nid jalonné et protégé"),
    ("fledged", "Jeunes à l'envol"),
    ("fledged_cleared", "Jeunes à l'envol, enclos retiré"),
    ("failed_protected", "Nid protégé en échec"),
    ("failed", "Nid en échec"),
];

pub const NEST_TRANSITIONS: &[(&str, &[&str])] = &[
    ("suspected", &["located", "failed"]),
    ("located", &["marked", "protected", "fledged", "failed"]),
    ("marked", &["protected", "fledged", "failed"]),
    ("protected", &["fledged", "failed_protected"]),
    ("fledged", &["fledged_cleared"]),
    ("failed_protected", &["failed"]),
    ("fledged_cleared", &[]),
    ("failed", &[]),
];

pub fn transition_allowed(from: &str, to: &str) -> bool {
    from == to
        || NEST_TRANSITIONS
            .iter()
            .find(|(f, _)| *f == from)
            .is_some_and(|(_, next)| next.contains(&to))
}

pub const SHEET_TYPES: Codes = &[
    ("NID", "Nid (œufs ou jeunes présents)"),
    ("CPL", "Couple sans œufs ni jeunes"),
];

pub const NEST_TYPES: Codes = &[
    ("birth", "Naissance"),
    ("host", "Accueil"),
    ("care_center", "Centre de soins"),
    ("hack", "Taquet"),
    ("release_site", "Site de lâcher"),
];

pub const DATE_PRECISIONS: Codes = &[("exact", "Exacte"), ("before", "Avant"), ("after", "Après")];

pub const LAYING_CODES: Codes = &[("OBS", "Observé"), ("DED", "Déduit")];

pub const HABITATS: Codes = &[
    ("AVO", "Avoine"),
    ("BAB", "Bande-abri"),
    ("BLE", "Blé (non barbu)"),
    ("BLB", "Blé barbu"),
    ("CIV", "CIVE"),
    ("COL", "Colza"),
    ("CF", "Coupe forestière"),
    ("DAC", "Dactyle"),
    ("FET", "Fétuque"),
    ("FRI", "Friche"),
    ("PRA", "Graminées diverses (prairie)"),
    ("JAC", "Jachère"),
    ("LAH", "Lande humide (bruyères, molinie, bourdaine)"),
    ("LAS", "Lande sèche (genêts, ajoncs, bruyère)"),
    ("LUZ", "Luzerne"),
    ("MAR", "Marais"),
    ("ORP", "Orge de printemps"),
    ("ORH", "Orge d'hiver"),
    ("PIN", "Pinède d'âge indéterminé"),
    ("POI", "Pois"),
    ("RAY", "Ray-grass"),
    ("FEU", "Régénération de feuillus"),
    ("RON", "Roncier, soude, clématite (buisson)"),
    ("ROS", "Roselière"),
    ("AUT", "Autre (préciser dans les remarques)"),
];

pub const PROTECTION_METHODS: Codes = &[
    ("NON", "Pas d'intervention"),
    ("CGT", "Cage-traîneau"),
    ("CAG", "Cage sans fond / carré grillagé avant moisson"),
    ("SA", "Système anti-verse"),
    ("DEG", "Déplacement + grillage"),
    ("DEP", "Déplacement"),
    ("JAL", "Jalons"),
    ("BOT", "Bottes de paille"),
    ("CEL", "Clôture électrique"),
    ("INJ", "Injection dans un autre nid"),
    ("NTM", "Nid trouvé à la moisson"),
    ("CDS", "Centre de soins"),
    ("CANM", "Carré non moissonné"),
    ("AUT", "Autre"),
];

pub const ADULT_IDENTITIES: Codes = &[
    ("ringed", "Bagué"),
    ("not_ringed", "Non bagué"),
    ("tagged_read", "Marque lue"),
    ("tagged_unread", "Marque non lue"),
    ("not_tagged", "Non marqué"),
    ("unknown", "Inconnu"),
];

pub const FIELD_DAY_MODES: Codes = &[
    ("car", "Voiture"),
    ("bike", "Vélo"),
    ("foot", "À pied"),
    ("carpool_passenger", "Covoiturage (passager)"),
];

pub const CHICK_SEXES: Codes = &[
    ("?", "Indéterminé"),
    ("female", "Femelle"),
    ("female_probable", "Femelle probable"),
    ("male", "Mâle"),
    ("male_probable", "Mâle probable"),
];

pub const FARMER_AGREEMENTS: Codes = &[("yes", "Oui"), ("no", "Non"), ("pending", "En attente")];

pub const WING_AGE_TABLE: [(i64, i64, i64, i64); 25] = [
    (8, 42, 47, 45),
    (9, 51, 55, 52),
    (10, 61, 64, 57),
    (11, 70, 73, 65),
    (12, 80, 81, 72),
    (13, 89, 90, 80),
    (14, 98, 98, 89),
    (15, 108, 107, 98),
    (16, 117, 116, 108),
    (17, 127, 124, 119),
    (18, 136, 133, 129),
    (19, 145, 142, 140),
    (20, 155, 150, 151),
    (21, 164, 159, 163),
    (22, 174, 167, 174),
    (23, 183, 176, 182),
    (24, 192, 185, 195),
    (25, 202, 193, 206),
    (26, 211, 202, 212),
    (27, 221, 211, 225),
    (28, 230, 219, 227),
    (29, 239, 228, 238),
    (30, 248, 236, 248),
    (31, 257, 244, 257),
    (32, 266, 252, 266),
];

pub fn chick_age_days(species: &str, wing_mm: i64) -> Option<i64> {
    let pick = |row: &(i64, i64, i64, i64)| match species {
        "pygargus" => Some(row.1),
        "cyaneus" => Some(row.2),
        "aeruginosus" => Some(row.3),
        _ => None,
    };
    let mut best: Option<(i64, i64)> = None;
    for row in WING_AGE_TABLE.iter() {
        let wing = pick(row)?;
        let diff = (wing - wing_mm).abs();
        if best.is_none_or(|(d, _)| diff < d) {
            best = Some((diff, row.0));
        }
    }
    best.filter(|(d, _)| *d <= 10).map(|(_, age)| age)
}

pub fn wilson(up: i64, down: i64) -> f64 {
    let n = (up + down) as f64;
    if n <= 0.0 {
        return 0.0;
    }
    let z = 1.96_f64;
    let p = up as f64 / n;
    let num = p + z * z / (2.0 * n) - z * (p * (1.0 - p) / n + z * z / (4.0 * n * n)).sqrt();
    (num / (1.0 + z * z / n)).max(0.0)
}

pub fn round3(v: f64) -> f64 {
    (v * 1000.0).round() / 1000.0
}

pub fn reputation(up: i64, down: i64, endorsements: i64) -> (i64, &'static str) {
    let score = (100.0 * (0.7 * wilson(up, down) + 0.3 * (endorsements.min(10) as f64) / 10.0))
        .round() as i64;
    let level = if up + down < 5 {
        "new"
    } else if score < 40 {
        "bronze"
    } else if score < 70 {
        "silver"
    } else {
        "gold"
    };
    (score, level)
}

pub const RESUBMIT_REASONS: Codes = &[
    (
        "unreadable",
        "Carte illisible (floue, coupée ou avec un reflet)",
    ),
    (
        "invalid",
        "Carte non valide (autre association ou autre document)",
    ),
    (
        "expired",
        "Carte expirée : envoyez la carte de l'année en cours",
    ),
];
