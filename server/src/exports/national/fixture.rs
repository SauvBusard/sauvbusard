use super::fill::{SHEETS_PER_BOOK, fiche};
use super::xlsx::{Package, escape};
use std::collections::BTreeMap;

enum V {
    S(usize),
    T(String),
    N(f64),
    F(String),
    Shared(String, String, u32),
    Child(u32),
}

struct Sheet {
    name: String,
    cells: BTreeMap<(u32, u32), (V, Option<u32>)>,
    merges: Vec<&'static str>,
    validations: Vec<(&'static str, &'static str)>,
    x14: Vec<(&'static str, &'static str)>,
}

struct Book {
    strings: Vec<String>,
    sheets: Vec<Sheet>,
}

fn split(r: &str) -> (u32, u32) {
    super::xlsx::split_ref(r).unwrap_or((1, 1))
}

impl Book {
    fn sst(&mut self, s: &str) -> usize {
        match self.strings.iter().position(|x| x == s) {
            Some(i) => i,
            None => {
                self.strings.push(s.to_string());
                self.strings.len() - 1
            }
        }
    }

    fn sheet(&mut self, name: &str) -> usize {
        self.sheets.push(Sheet {
            name: name.to_string(),
            cells: BTreeMap::new(),
            merges: Vec::new(),
            validations: Vec::new(),
            x14: Vec::new(),
        });
        self.sheets.len() - 1
    }

    fn label(&mut self, sh: usize, r: &str, s: &str) {
        let i = self.sst(s);
        self.sheets[sh].cells.insert(split(r), (V::S(i), None));
    }

    fn put(&mut self, sh: usize, r: &str, v: V, style: Option<u32>) {
        self.sheets[sh].cells.insert(split(r), (v, style));
    }
}

fn cell_xml(r: &str, v: &V, style: Option<u32>) -> String {
    let s = style.map(|x| format!(" s=\"{x}\"")).unwrap_or_default();
    match v {
        V::S(i) => format!("<c r=\"{r}\"{s} t=\"s\"><v>{i}</v></c>"),
        V::T(t) => format!(
            "<c r=\"{r}\"{s} t=\"inlineStr\"><is><t>{}</t></is></c>",
            escape(t)
        ),
        V::N(n) => format!("<c r=\"{r}\"{s}><v>{n}</v></c>"),
        V::F(f) => format!("<c r=\"{r}\"{s}><f>{}</f><v>0</v></c>", escape(f)),
        V::Shared(f, rf, si) => format!(
            "<c r=\"{r}\"{s}><f t=\"shared\" ref=\"{rf}\" si=\"{si}\">{}</f><v>0</v></c>",
            escape(f)
        ),
        V::Child(si) => format!("<c r=\"{r}\"{s}><f t=\"shared\" si=\"{si}\"/><v>0</v></c>"),
    }
}

fn sheet_xml(sh: &Sheet) -> String {
    let mut rows: BTreeMap<u32, Vec<String>> = BTreeMap::new();
    for ((r, c), (v, st)) in &sh.cells {
        let a = format!("{}{r}", super::xlsx::col_letters(*c));
        rows.entry(*r).or_default().push(cell_xml(&a, v, *st));
    }
    let mut x = String::from(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" xmlns:x14=\"http://schemas.microsoft.com/office/spreadsheetml/2009/9/main\" xmlns:xm=\"http://schemas.microsoft.com/office/excel/2006/main\"><sheetData>",
    );
    for (r, cells) in rows {
        x.push_str(&format!(
            "<row r=\"{r}\" spans=\"1:70\">{}</row>",
            cells.join("")
        ));
    }
    x.push_str("</sheetData>");
    if !sh.merges.is_empty() {
        x.push_str(&format!("<mergeCells count=\"{}\">", sh.merges.len()));
        for m in &sh.merges {
            x.push_str(&format!("<mergeCell ref=\"{m}\"/>"));
        }
        x.push_str("</mergeCells>");
    }
    if !sh.validations.is_empty() {
        x.push_str(&format!(
            "<dataValidations count=\"{}\">",
            sh.validations.len()
        ));
        for (sq, f) in &sh.validations {
            x.push_str(&format!(
                "<dataValidation type=\"list\" allowBlank=\"1\" showErrorMessage=\"1\" sqref=\"{sq}\"><formula1>{f}</formula1></dataValidation>"
            ));
        }
        x.push_str("</dataValidations>");
    }
    if !sh.x14.is_empty() {
        x.push_str("<extLst><ext uri=\"{CCE6A557-97BC-4b89-ADB6-D9C93CAAB3DF}\"><x14:dataValidations count=\"1\">");
        for (sq, f) in &sh.x14 {
            x.push_str(&format!(
                "<x14:dataValidation type=\"list\" allowBlank=\"1\" showErrorMessage=\"1\"><x14:formula1><xm:f>{f}</xm:f></x14:formula1><xm:sqref>{sq}</xm:sqref></x14:dataValidation>"
            ));
        }
        x.push_str("</x14:dataValidations></ext></extLst>");
    }
    x.push_str("</worksheet>");
    x
}

fn lists(b: &mut Book, d: usize) {
    b.put(d, "Q32", V::N(2026.0), None);
    let indices = [
        "Observations pendant la période de reproduction dans un milieu favorable",
        "Comportement territorial (parade)",
        "Cris d'alarme ou autre comportement agité suggérant la présence d'un nid",
        "Transport de matériel, construction de nid",
        "Passage de proie",
        "Adulte gagnant un nid",
        "Nid avec œuf (s)",
        "Nid avec poussin (s)",
        "Juvénile volant pour nid non visité",
    ];
    for (k, l) in indices.iter().enumerate() {
        let r = 5 + k;
        b.label(d, &format!("V{r}"), l);
        b.put(d, &format!("W{r}"), V::N((k + 1) as f64), None);
    }
    let identities = [
        "bagué",
        "non_bagué",
        "marqué lu",
        "marqué_non_lu",
        "non_marqué",
        "inconnu",
    ];
    for (k, l) in identities.iter().enumerate() {
        b.label(d, &format!("Q{}", 21 + k), l);
    }
    for (k, l) in ["NID", "CPL"].iter().enumerate() {
        b.label(d, &format!("E{}", 34 + k), l);
    }
    for (k, l) in ["Naissance", "Accueil", "CDS", "Taquet", "Site de lâcher"]
        .iter()
        .enumerate()
    {
        b.label(d, &format!("F{}", 34 + k), l);
    }
    for (k, l) in ["Exacte", "Avant", "Apres"].iter().enumerate() {
        b.label(d, &format!("H{}", 34 + k), l);
    }
    for (k, l) in ["NON", "OUI"].iter().enumerate() {
        b.label(d, &format!("I{}", 34 + k), l);
    }
    for (k, l) in ["OBS", "DED"].iter().enumerate() {
        b.label(d, &format!("J{}", 34 + k), l);
    }
    let species = [
        ("Busard Cendré", "CP"),
        ("Busard Saint Martin", "CC"),
        ("Busard des Roseaux", "CA"),
        ("Busard Pâle", "CM"),
        ("Busard de Maillard", "CI"),
    ];
    for (k, (l, code)) in species.iter().enumerate() {
        b.label(d, &format!("Q{}", 37 + k), l);
        b.label(d, &format!("S{}", 37 + k), code);
    }
    let habitats = [
        ("Avoine", "AVO"),
        ("Bande-abri", "BAB"),
        ("Blé", "BLE"),
        ("Blé barbu", "BLB"),
        ("Blé non barbu", "BLE"),
        ("CIVE", "CIV"),
        ("Colza", "COL"),
        ("Coupe forestière", "CF"),
        ("Dactyle", "DAC"),
        ("Fétuque", "FET"),
        ("Friche", "FRI"),
        ("Graminées diverses (prairie)", "PRA"),
        ("Jachère\u{a0}", "JAC"),
        ("Lande humide (bruyères, molinie,bourdaine)", "LAH"),
        ("Lande sèche (genêts et ajoncs, bruyère)", "LAS"),
        ("Luzerne", "LUZ"),
        ("Marais", "MAR"),
        ("Orge de printemps", "ORP"),
        ("Orge d'hiver", "ORH"),
        ("Pinède âge indeterminé", "PIN"),
        ("Pois", "POI"),
        ("Ray-grass", "RAY"),
        ("Régénération feuillus", "FEU"),
        ("Roncier, soude, clématite (buisson)", "RON"),
        ("Roselière", "ROS"),
        ("Autre culture (préciser dans les remarques)", "AUT"),
    ];
    for (k, (l, code)) in habitats.iter().enumerate() {
        b.label(d, &format!("D{}", 45 + k), l);
        b.label(d, &format!("E{}", 45 + k), code);
    }
    let protections = [
        ("Pas d'intervention", "NON"),
        ("Cage-traîneau", "CGT"),
        ("Cage sans fond", "CAG"),
        ("Système anti-verse", "SA"),
        ("Déplacement+grillage", "DEG"),
        ("Déplacement", "DEP"),
        ("Jalons", "JAL"),
        ("Bottes de paille", "BOT"),
        ("Clôture électrique", "CEL"),
        ("Injection autre nid", "INJ"),
        ("Nid trouvé à la moisson", "NTM"),
        ("Centre de soins", "CDS"),
        ("Carré grillagé avant moisson", "CAG"),
        ("Carré non moissonné", "CANM"),
        ("Autre", "Autre"),
    ];
    for (k, (l, code)) in protections.iter().enumerate() {
        b.label(d, &format!("H{}", 45 + k), l);
        b.label(d, &format!("I{}", 45 + k), code);
    }
    for (k, l) in ["OUI", "NON"].iter().enumerate() {
        b.label(d, &format!("M{}", 45 + k), l);
    }
    for (k, l) in ["?", "Femelle", "Femelle?", "Mâle", "Mâle?"]
        .iter()
        .enumerate()
    {
        b.label(d, &format!("I{}", 64 + k), l);
    }
}

pub const LISTS: &[(&str, &str)] = &[
    ("species", "Q37:Q41"),
    ("index", "V5:V13"),
    ("identity", "Q21:Q26"),
    ("nest_type", "F34:F38"),
    ("sheet_type", "E34:E35"),
    ("precision", "H34:H36"),
    ("yes_no", "I34:I35"),
    ("laying", "J34:J35"),
    ("habitat", "D45:D70"),
    ("protection", "H45:H59"),
    ("chick_sex", "I64:I68"),
];

fn fiche_sheet(b: &mut Book, sh: usize, k: usize) {
    b.label(sh, "A2", "FICHE DE NID");
    b.label(sh, "C2", &format!("N°: {k}"));
    b.label(sh, "E2", "Espèce: ");
    b.put(sh, "F2", V::T(String::new()), Some(2));
    if k != 2 {
        b.put(sh, "I2", V::F("Données!Q32".into()), None);
    }
    b.label(sh, "H4", "Code local du nid:");
    b.label(sh, "B5", "Commune: ");
    b.put(sh, "C5", V::T(String::new()), Some(2));
    b.put(
        sh,
        "D9",
        V::F("IFERROR(VLOOKUP(E9,Données!V5:W13,2,FALSE),\"\")".into()),
        None,
    );
    b.label(sh, "C11", "Couple localisé le: ");
    for r in ["D11", "D12", "D13", "D28", "J16", "K16", "C78"] {
        b.put(sh, r, V::T(String::new()), Some(1));
    }
    b.put(
        sh,
        "G16",
        V::F("IFERROR(VLOOKUP(D16,Données!H45:I60,2,FALSE),\"\")".into()),
        None,
    );
    b.put(
        sh,
        "U21",
        V::Shared("IF(D21=\"\",0,D21)".into(), "U21:U23".into(), 0),
        None,
    );
    b.put(sh, "U22", V::Child(0), None);
    b.put(sh, "U23", V::Child(0), None);
    b.put(sh, "I23", V::F("IF(D27+D29=0,\"0\",D27+D29)".into()), None);
    b.put(
        sh,
        "F31",
        V::F("IFERROR(VLOOKUP(E31,intervenants!B2:C3000,2,FALSE),\"\")".into()),
        None,
    );
    b.label(sh, "A31", "Suivi des jeunes");
    b.label(sh, "A42", "");
    b.label(sh, "A75", "Exploitant NOM:");
    let s = &mut b.sheets[sh];
    s.merges = vec!["A2:B2", "F2:G2", "C5:E5", "A42:L73", "C75:F75"];
    s.validations = vec![
        ("F2", "especes"),
        ("E21", "Code_ponte"),
        ("A16", "Type_fiche"),
        ("C34:C40", "Code_sexe"),
    ];
    s.x14 = vec![("K2", "Département!$B$2:$B$19")];
}

fn recap_sheet(b: &mut Book, sh: usize) {
    b.label(sh, "D2", "Bordereau récapitulatif");
    b.put(sh, "T2", V::F("Données!Q32".into()), None);
    for (c, l) in [
        ("A4", "Fiche Nid N°"),
        ("B4", "Espèces"),
        ("C4", "Année"),
        ("D4", "Référence du secteur"),
        ("E4", "secteur"),
        ("L4", "Type de Fiche"),
        ("O4", "Code_nid_local"),
        ("P4", "Latitude"),
        ("R4", "Commune"),
        ("AE4", "Code_ponte"),
        ("AG4", "date_ ponte"),
        ("AY4", "date de localisation du couple"),
        ("BG4", "Agriculteur"),
    ] {
        b.label(sh, c, l);
    }
    for k in 1..=SHEETS_PER_BOOK {
        let r = 4 + k;
        let f = fiche(k);
        b.label(sh, &format!("A{r}"), &format!("N°: {k}"));
        b.put(sh, &format!("B{r}"), V::F(format!("{f}!$F$2")), None);
        b.put(sh, &format!("C{r}"), V::F("Données!Q$32".into()), None);
        b.put(sh, &format!("L{r}"), V::F(format!("{f}!$A$16")), None);
        b.put(sh, &format!("O{r}"), V::F(format!("{f}!$J$4")), None);
        b.put(sh, &format!("P{r}"), V::F(format!("{f}!$J$6")), None);
        b.put(sh, &format!("R{r}"), V::F(format!("{f}!$C$5")), None);
        b.put(sh, &format!("AE{r}"), V::F(format!("{f}!$E$21")), None);
        b.put(
            sh,
            &format!("AY{r}"),
            V::F(format!("IF({f}!$D$11=\"\",\"\",{f}!$D$11)")),
            Some(1),
        );
        b.put(
            sh,
            &format!("BG{r}"),
            V::F(format!("CONCATENATE({f}!$C$75,\"   \",{f}!$I$75)")),
            None,
        );
        if k == 1 {
            b.put(
                sh,
                "AP5",
                V::Shared("AO5+AN5".into(), "AP5:AP34".into(), 0),
                None,
            );
        } else {
            b.put(sh, &format!("AP{r}"), V::Child(0), None);
        }
    }
}

fn effort_sheets(b: &mut Book) {
    let km = b.sheet(super::effort::KM_SHEET);
    b.label(km, "B4", "FICHE ACTION");
    b.put(
        km,
        "B5",
        V::F("CONCATENATE(\"Année :   \",Données!Q32)".into()),
        None,
    );
    b.label(km, "A11", "Action :    ");
    b.label(km, "B11", "Busards");
    b.label(km, "E11", "A1");
    b.label(km, "A15", "NOM et Prénom du bénévole :");
    for (c, l) in [
        ("A17", "Date"),
        ("B17", "Motif (avec le maximum de précision)"),
        ("C17", "Temps passé\n(Heures)"),
        ("D17", "Kilomètres\nparcourus"),
        ("E17", "Autres frais"),
    ] {
        b.label(km, c, l);
    }
    for r in 18..=61 {
        b.put(km, &format!("A{r}"), V::T(String::new()), Some(1));
    }
    b.label(km, "B62", "Total :");
    for c in ["C", "D", "E"] {
        b.put(
            km,
            &format!("{c}62"),
            V::F(format!("IF(SUM({c}18:{c}61)=0,\"\",SUM({c}18:{c}61))")),
            None,
        );
    }
    b.sheets[km].merges = vec!["B4:E4", "B5:E5", "B11:C11"];

    let sy = b.sheet(super::effort::SYNTHESIS_SHEET);
    b.put(sy, "E1", V::F("Données!Q32".into()), None);
    b.label(sy, "A4", "NOM et Prénom du bénévole :");
    b.put(
        sy,
        "C4",
        V::F("IFERROR(VLOOKUP(bordereaux_de_nid!I5,intervenants!C2:D2503,2,FALSE),\"\")".into()),
        None,
    );
    for (c, l) in [
        ("C8", "Temps"),
        ("D8", "Km"),
        ("E8", "Frais"),
        ("A10", "A1"),
        ("B10", "Busards"),
    ] {
        b.label(sy, c, l);
    }
    for c in ["C", "D", "E"] {
        b.put(sy, &format!("{c}10"), V::F(format!("km!{c}62")), None);
    }
    b.sheets[sy].merges = vec!["C4:E4"];

    let rs = b.sheet(super::effort::SUMMARY_SHEET);
    b.label(rs, "B2", "Suivi des Busards ");
    b.put(rs, "S5", V::F("Données!Q32".into()), None);
    for (c, l) in [
        ("J9", "Nombre de bénévoles"),
        ("O9", "Journées bénévoles "),
        ("J10", "Nombre de salariés"),
        ("O10", "Journées salariés "),
        ("J11", "Total surveillants"),
        ("O11", "Total journées (j=8h)"),
        ("L14", "Nombre de km réalisés pour cette action"),
    ] {
        b.label(rs, c, l);
    }
    b.put(rs, "M11", V::F("M9+M10".into()), None);
    b.put(rs, "R11", V::F("R9+R10".into()), None);
    b.sheets[rs].merges = vec![
        "M9:N9", "M10:N10", "M11:N11", "R9:S9", "R10:S10", "R11:S11", "L14:Q14", "R14:S14",
    ];
}

pub fn workbook() -> Vec<u8> {
    let mut b = Book {
        strings: Vec::new(),
        sheets: Vec::new(),
    };
    b.sheet("Feuil1");
    let iv = b.sheet("intervenants");
    b.label(iv, "B1", "Id");
    b.label(iv, "C1", "Identité");
    b.put(iv, "B2", V::N(0.0), None);
    b.label(iv, "C2", "INCONNU");
    let co = b.sheet("Commune");
    b.label(co, "A1", "Code Région");
    for (h, n, i, communes) in [
        ("H1", "H", "I", [("LONGWY", 54323.0), ("NANCY", 54395.0)]),
        (
            "J1",
            "J",
            "K",
            [("BAR LE DUC", 55029.0), ("LAMARCHE EN WOEVRE", 55273.0)],
        ),
        (
            "L1",
            "L",
            "M",
            [("EPINAL", 88160.0), ("SAINT DIE DES VOSGES", 88413.0)],
        ),
    ] {
        let dep = match n {
            "H" => "MEURTHE ET MOSELLE",
            "J" => "MEUSE",
            _ => "VOSGES",
        };
        b.label(co, h, dep);
        for (k, (name, insee)) in communes.iter().enumerate() {
            b.label(co, &format!("{n}{}", 2 + k), name);
            b.put(co, &format!("{i}{}", 2 + k), V::N(*insee), None);
        }
    }
    let de = b.sheet("Département");
    b.label(de, "B1", "Région");
    b.label(de, "B2", "GRAND EST");
    b.label(de, "B3", "HAUTS DE FRANCE");
    b.label(de, "H1", "GRAND EST");
    b.label(de, "I1", "HAUTS DE FRANCE");
    for (k, d) in ["ARDENNES", "MEURTHE ET MOSELLE", "MEUSE", "VOSGES"]
        .iter()
        .enumerate()
    {
        b.label(de, &format!("H{}", 2 + k), d);
    }
    b.label(de, "I2", "AISNE");
    let d = b.sheet("Données");
    b.label(d, "Q2", "Version fixture");
    lists(&mut b, d);
    for k in 1..=SHEETS_PER_BOOK {
        let sh = b.sheet(&fiche(k));
        fiche_sheet(&mut b, sh, k);
    }
    let recap = b.sheet("bordereaux_de_nid");
    recap_sheet(&mut b, recap);
    let g = b.sheet("GEPB");
    b.label(g, "B1", "Code_nid_local");
    b.put(g, "B2", V::F("bordereaux_de_nid!O5".into()), None);
    effort_sheets(&mut b);

    let mut pkg_parts: Vec<(String, Vec<u8>)> = Vec::new();
    let mut ct = String::from(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/><Override PartName=\"/xl/sharedStrings.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml\"/><Override PartName=\"/xl/calcChain.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.calcChain+xml\"/>",
    );
    let mut rels = String::from(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">",
    );
    let mut sheets = String::new();
    for (i, sh) in b.sheets.iter().enumerate() {
        let n = i + 1;
        ct.push_str(&format!("<Override PartName=\"/xl/worksheets/sheet{n}.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"));
        rels.push_str(&format!("<Relationship Id=\"rId{n}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet{n}.xml\"/>"));
        sheets.push_str(&format!(
            "<sheet name=\"{}\" sheetId=\"{n}\" r:id=\"rId{n}\"/>",
            escape(&sh.name)
        ));
        pkg_parts.push((
            format!("xl/worksheets/sheet{n}.xml"),
            sheet_xml(sh).into_bytes(),
        ));
    }
    let k = b.sheets.len();
    rels.push_str(&format!("<Relationship Id=\"rId{}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/><Relationship Id=\"rId{}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings\" Target=\"sharedStrings.xml\"/><Relationship Id=\"rId{}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/calcChain\" Target=\"calcChain.xml\"/></Relationships>", k + 1, k + 2, k + 3));
    ct.push_str("</Types>");
    let names = [
        ("Code_ponte", "Données!$J$34:$J$35"),
        ("Code_sexe", "Données!$I$64:$I$68"),
        ("especes", "Données!$Q$37:$Q$41"),
        ("Type_fiche", "Données!$E$34:$E$35"),
    ];
    let defined: String = names
        .iter()
        .map(|(n, r)| format!("<definedName name=\"{n}\">{}</definedName>", escape(r)))
        .collect();
    let wb = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets>{sheets}</sheets><definedNames>{defined}</definedNames><calcPr calcId=\"191029\"/></workbook>"
    );
    let sst: String = b
        .strings
        .iter()
        .map(|s| format!("<si><t xml:space=\"preserve\">{}</t></si>", escape(s)))
        .collect();
    let sst = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"{0}\" uniqueCount=\"{0}\">{sst}</sst>",
        b.strings.len()
    );
    let styles = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><fonts count=\"1\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs><cellXfs count=\"3\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/><xf numFmtId=\"14\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyNumberFormat=\"1\"/><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyAlignment=\"1\"><alignment horizontal=\"center\"/></xf></cellXfs></styleSheet>";
    let calc = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<calcChain xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><c r=\"I2\" i=\"{}\"/></calcChain>",
        6
    );
    let mut parts: Vec<(String, Vec<u8>)> = vec![
        ("[Content_Types].xml".into(), ct.into_bytes()),
        ("_rels/.rels".into(), "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>".as_bytes().to_vec()),
        ("xl/workbook.xml".into(), wb.into_bytes()),
        ("xl/_rels/workbook.xml.rels".into(), rels.into_bytes()),
        ("xl/styles.xml".into(), styles.as_bytes().to_vec()),
        ("xl/sharedStrings.xml".into(), sst.into_bytes()),
        ("xl/calcChain.xml".into(), calc.into_bytes()),
    ];
    parts.extend(pkg_parts);
    Package::from_parts(parts).write().unwrap_or_default()
}
