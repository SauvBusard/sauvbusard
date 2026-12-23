use std::collections::{BTreeMap, HashMap};
use std::io::{Cursor, Read, Write};
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipArchive, ZipWriter};

#[derive(Clone)]
pub struct Package {
    parts: Vec<(String, Vec<u8>)>,
}

#[derive(Debug, Clone, PartialEq)]
pub enum Cell {
    Text(String),
    Number(f64),
    Empty,
}

pub struct ReadCell {
    pub formula: Option<String>,
    pub value: Cell,
}

impl Package {
    pub fn from_parts(parts: Vec<(String, Vec<u8>)>) -> Package {
        Package { parts }
    }

    pub fn open(bytes: &[u8]) -> Result<Package, String> {
        let mut zip = ZipArchive::new(Cursor::new(bytes)).map_err(|e| e.to_string())?;
        let mut parts = Vec::with_capacity(zip.len());
        for i in 0..zip.len() {
            let mut f = zip.by_index(i).map_err(|e| e.to_string())?;
            if f.is_dir() {
                continue;
            }
            let mut buf = Vec::with_capacity(f.size() as usize);
            f.read_to_end(&mut buf).map_err(|e| e.to_string())?;
            let name = f.name().map_err(|e| e.to_string())?.to_string();
            parts.push((name, buf));
        }
        Ok(Package { parts })
    }

    pub fn part(&self, name: &str) -> Option<&[u8]> {
        self.parts
            .iter()
            .find(|(n, _)| n == name)
            .map(|(_, b)| b.as_slice())
    }

    pub fn text(&self, name: &str) -> Result<String, String> {
        let b = self
            .part(name)
            .ok_or_else(|| format!("missing part {name}"))?;
        String::from_utf8(b.to_vec()).map_err(|_| format!("{name} is not UTF-8"))
    }

    pub fn set(&mut self, name: &str, bytes: Vec<u8>) {
        match self.parts.iter_mut().find(|(n, _)| n == name) {
            Some(p) => p.1 = bytes,
            None => self.parts.push((name.to_string(), bytes)),
        }
    }

    pub fn remove(&mut self, name: &str) {
        self.parts.retain(|(n, _)| n != name);
    }

    pub fn write(&self) -> Result<Vec<u8>, String> {
        let mut zip = ZipWriter::new(Cursor::new(Vec::new()));
        let opts = SimpleFileOptions::default().compression_method(CompressionMethod::Deflated);
        for (name, bytes) in &self.parts {
            zip.start_file(name.as_str(), opts)
                .map_err(|e| e.to_string())?;
            zip.write_all(bytes).map_err(|e| e.to_string())?;
        }
        Ok(zip.finish().map_err(|e| e.to_string())?.into_inner())
    }

    pub fn sheets(&self) -> Result<Vec<(String, String)>, String> {
        let wb = self.text("xl/workbook.xml")?;
        let rels = self.text("xl/_rels/workbook.xml.rels")?;
        let mut targets = HashMap::new();
        for tag in tags(&rels, "Relationship") {
            if let (Some(id), Some(t)) = (attr(tag, "Id"), attr(tag, "Target")) {
                let path = match t.strip_prefix('/') {
                    Some(abs) => abs.to_string(),
                    None => format!("xl/{t}"),
                };
                targets.insert(id, path);
            }
        }
        let mut out = Vec::new();
        for tag in tags(&wb, "sheet") {
            let name = attr(tag, "name").map(|n| unescape(&n)).unwrap_or_default();
            let path = attr(tag, "r:id")
                .and_then(|id| targets.get(&id).cloned())
                .unwrap_or_default();
            out.push((name, path));
        }
        Ok(out)
    }

    pub fn shared_strings(&self) -> Result<Vec<String>, String> {
        let Some(b) = self.part("xl/sharedStrings.xml") else {
            return Ok(Vec::new());
        };
        let xml = std::str::from_utf8(b).map_err(|_| "sharedStrings is not UTF-8".to_string())?;
        let mut out = Vec::new();
        let mut rest = xml;
        while let Some(i) = find_tag(rest, "si") {
            rest = &rest[i..];
            let end = rest.find("</si>").map_or(rest.len(), |e| e + 5);
            let si = &rest[..end];
            let si = match si.find("<rPh") {
                Some(p) => &si[..p],
                None => si,
            };
            out.push(texts(si));
            rest = &rest[end..];
        }
        Ok(out)
    }

    pub fn finish_for_recalc(&mut self) -> Result<(), String> {
        let wb = self.text("xl/workbook.xml")?;
        let wb = match find_tag(&wb, "calcPr") {
            Some(i) => {
                let end = i + wb[i..].find('>').ok_or("bad calcPr")? + 1;
                let tag = remove_attr(&wb[i..end], "fullCalcOnLoad");
                let (head, close) = match tag.strip_suffix("/>") {
                    Some(h) => (h.trim_end().to_string(), "/>"),
                    None => (tag.trim_end_matches('>').trim_end().to_string(), ">"),
                };
                format!(
                    "{}{head} fullCalcOnLoad=\"1\"{close}{}",
                    &wb[..i],
                    &wb[end..]
                )
            }
            None => {
                let at = [
                    "<oleSize",
                    "<customWorkbookViews",
                    "<pivotCaches",
                    "<smartTagPr",
                    "<smartTagTypes",
                    "<webPublishing",
                    "<fileRecoveryPr",
                    "<webPublishObjects",
                    "<extLst",
                    "</workbook>",
                ]
                .iter()
                .filter_map(|t| wb.find(t))
                .min()
                .ok_or("bad workbook.xml")?;
                format!("{}<calcPr fullCalcOnLoad=\"1\"/>{}", &wb[..at], &wb[at..])
            }
        };
        self.set("xl/workbook.xml", wb.into_bytes());
        if self.part("xl/calcChain.xml").is_some() {
            self.remove("xl/calcChain.xml");
            let rels = self.text("xl/_rels/workbook.xml.rels")?;
            let rels = drop_tags(&rels, "Relationship", |t| {
                attr(t, "Target").is_some_and(|x| x.ends_with("calcChain.xml"))
            });
            self.set("xl/_rels/workbook.xml.rels", rels.into_bytes());
            let ct = self.text("[Content_Types].xml")?;
            let ct = drop_tags(&ct, "Override", |t| {
                attr(t, "PartName").is_some_and(|x| x.ends_with("calcChain.xml"))
            });
            self.set("[Content_Types].xml", ct.into_bytes());
        }
        Ok(())
    }
}

fn remove_attr(tag: &str, name: &str) -> String {
    let key = format!(" {name}=\"");
    match tag.find(&key) {
        Some(i) => {
            let rest = &tag[i + key.len()..];
            let end = rest.find('"').map_or(rest.len(), |e| e + 1);
            format!("{}{}", &tag[..i], &rest[end..])
        }
        None => tag.to_string(),
    }
}

fn drop_tags(xml: &str, name: &str, pred: impl Fn(&str) -> bool) -> String {
    let mut out = String::with_capacity(xml.len());
    let mut rest = xml;
    while let Some(i) = find_tag(rest, name) {
        let end = i + rest[i..].find('>').map_or(rest.len() - i, |e| e + 1);
        let tag = &rest[i..end];
        out.push_str(&rest[..i]);
        if !pred(tag) {
            out.push_str(tag);
        }
        rest = &rest[end..];
    }
    out.push_str(rest);
    out
}

fn find_tag(xml: &str, name: &str) -> Option<usize> {
    let open = format!("<{name}");
    let mut from = 0;
    while let Some(i) = xml[from..].find(&open) {
        let at = from + i;
        let next = xml.as_bytes().get(at + open.len()).copied();
        if matches!(next, Some(b' ' | b'>' | b'/' | b'\n' | b'\r' | b'\t')) {
            return Some(at);
        }
        from = at + open.len();
    }
    None
}

fn tags<'a>(xml: &'a str, name: &str) -> Vec<&'a str> {
    let mut out = Vec::new();
    let mut rest = xml;
    while let Some(i) = find_tag(rest, name) {
        let end = i + rest[i..].find('>').map_or(rest.len() - i, |e| e + 1);
        out.push(&rest[i..end]);
        rest = &rest[end..];
    }
    out
}

pub fn attr(tag: &str, name: &str) -> Option<String> {
    let key = format!(" {name}=\"");
    let i = tag.find(&key)? + key.len();
    let end = tag[i..].find('"')?;
    Some(tag[i..i + end].to_string())
}

fn texts(xml: &str) -> String {
    let mut out = String::new();
    let mut rest = xml;
    while let Some(i) = find_tag(rest, "t") {
        let open_end = i + rest[i..].find('>').map_or(rest.len() - i, |e| e + 1);
        if rest[..open_end].ends_with("/>") {
            rest = &rest[open_end..];
            continue;
        }
        let close = rest[open_end..]
            .find("</t>")
            .map_or(rest.len(), |c| open_end + c);
        out.push_str(&unescape(&rest[open_end..close]));
        rest = &rest[(close + 4).min(rest.len())..];
    }
    out
}

pub fn unescape(s: &str) -> String {
    if !s.contains('&') && !s.contains("_x") {
        return s.to_string();
    }
    let s = s
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'");
    let mut out = String::with_capacity(s.len());
    let mut rest = s.as_str();
    while let Some(i) = rest.find("&#") {
        out.push_str(&rest[..i]);
        let tail = &rest[i + 2..];
        let end = tail.find(';').unwrap_or(0);
        let code = if let Some(h) = tail[..end].strip_prefix('x') {
            u32::from_str_radix(h, 16).ok()
        } else {
            tail[..end].parse().ok()
        };
        match code.and_then(char::from_u32) {
            Some(c) if end > 0 => {
                out.push(c);
                rest = &tail[end + 1..];
            }
            _ => {
                out.push_str("&#");
                rest = tail;
            }
        }
    }
    out.push_str(rest);
    out.replace("_x000a_", "\n").replace("&amp;", "&")
}

pub fn escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\t' | '\n' | '\r' => out.push(c),
            c if (c as u32) < 0x20 => {}
            c => out.push(c),
        }
    }
    out
}

pub fn col_index(letters: &str) -> u32 {
    letters
        .bytes()
        .fold(0, |acc, b| acc * 26 + u32::from(b - b'A' + 1))
}

pub fn col_letters(mut idx: u32) -> String {
    let mut out = Vec::new();
    while idx > 0 {
        let r = (idx - 1) % 26;
        out.push(b'A' + r as u8);
        idx = (idx - 1) / 26;
    }
    out.reverse();
    String::from_utf8(out).unwrap_or_default()
}

pub fn split_ref(r: &str) -> Option<(u32, u32)> {
    let r = r.replace('$', "");
    let pos = r.find(|c: char| c.is_ascii_digit())?;
    let (letters, digits) = r.split_at(pos);
    if letters.is_empty() || !letters.bytes().all(|b| b.is_ascii_uppercase()) {
        return None;
    }
    Some((digits.parse().ok()?, col_index(letters)))
}

struct RawCell<'a> {
    col: u32,
    xml: &'a str,
}

fn cell_end(xml: &str, start: usize) -> usize {
    let open_end = start + xml[start..].find('>').map_or(xml.len() - start, |e| e + 1);
    if xml[..open_end].ends_with("/>") {
        open_end
    } else {
        xml[open_end..]
            .find("</c>")
            .map_or(xml.len(), |e| open_end + e + 4)
    }
}

fn row_cells(body: &str) -> Vec<RawCell<'_>> {
    let mut out = Vec::new();
    let mut from = 0;
    while let Some(i) = find_tag(&body[from..], "c") {
        let start = from + i;
        let end = cell_end(body, start);
        let xml = &body[start..end];
        let col = attr(xml, "r")
            .and_then(|r| split_ref(&r))
            .map_or(0, |(_, c)| c);
        out.push(RawCell { col, xml });
        from = end;
    }
    out
}

fn inner(cell: &str, name: &str) -> Option<String> {
    let i = find_tag(cell, name)?;
    let open_end = i + cell[i..].find('>')? + 1;
    if cell[..open_end].ends_with("/>") {
        return Some(String::new());
    }
    let close = cell[open_end..].find(&format!("</{name}>"))?;
    Some(cell[open_end..open_end + close].to_string())
}

fn read_cell(xml: &str, ss: &[String]) -> ReadCell {
    let open_end = xml.find('>').map_or(xml.len(), |e| e + 1);
    let open = &xml[..open_end];
    let formula = inner(xml, "f").map(|f| unescape(&f));
    let t = attr(open, "t").unwrap_or_default();
    let value = match t.as_str() {
        "inlineStr" => inner(xml, "is").map_or(Cell::Empty, |is| Cell::Text(texts(&is))),
        _ => match inner(xml, "v") {
            None => Cell::Empty,
            Some(v) => match t.as_str() {
                "s" => v
                    .trim()
                    .parse::<usize>()
                    .ok()
                    .and_then(|i| ss.get(i).cloned())
                    .map_or(Cell::Empty, Cell::Text),
                "str" | "e" => Cell::Text(unescape(&v)),
                "b" => Cell::Number(if v.trim() == "1" { 1.0 } else { 0.0 }),
                _ => v.trim().parse().map_or(Cell::Empty, Cell::Number),
            },
        },
    };
    ReadCell { formula, value }
}

fn sheet_data(xml: &str) -> Option<(usize, usize)> {
    let start = find_tag(xml, "sheetData")?;
    let open_end = start + xml[start..].find('>')? + 1;
    if xml[..open_end].ends_with("/>") {
        return Some((start, open_end));
    }
    let close = xml[open_end..].find("</sheetData>")? + open_end + 12;
    Some((start, close))
}

struct RawRow<'a> {
    num: u32,
    open: &'a str,
    body: &'a str,
}

fn rows(data: &str) -> Vec<RawRow<'_>> {
    let mut out = Vec::new();
    let mut from = 0;
    while let Some(i) = find_tag(&data[from..], "row") {
        let start = from + i;
        let open_end = start
            + data[start..]
                .find('>')
                .map_or(data.len() - start, |e| e + 1);
        let open = &data[start..open_end];
        let num = attr(open, "r").and_then(|r| r.parse().ok()).unwrap_or(0);
        if open.ends_with("/>") {
            out.push(RawRow {
                num,
                open,
                body: "",
            });
            from = open_end;
            continue;
        }
        let close = data[open_end..]
            .find("</row>")
            .map_or(data.len(), |e| open_end + e);
        out.push(RawRow {
            num,
            open,
            body: &data[open_end..close],
        });
        from = (close + 6).min(data.len());
    }
    out
}

pub fn read_sheet(xml: &str, ss: &[String]) -> BTreeMap<(u32, u32), ReadCell> {
    let mut out = BTreeMap::new();
    let Some((s, e)) = sheet_data(xml) else {
        return out;
    };
    for row in rows(&xml[s..e]) {
        for c in row_cells(row.body) {
            out.insert((row.num, c.col), read_cell(c.xml, ss));
        }
    }
    out
}

#[derive(Debug, Clone)]
pub enum Edit {
    Write(Cell),
    Cache(Cell),
}

fn number(n: f64) -> String {
    if n.fract() == 0.0 && n.abs() < 1e15 {
        format!("{}", n as i64)
    } else {
        format!("{n}")
    }
}

fn style_of(cell: Option<&str>) -> String {
    cell.and_then(|c| {
        let open = &c[..c.find('>').map_or(c.len(), |e| e + 1)];
        attr(open, "s")
    })
    .map(|s| format!(" s=\"{s}\""))
    .unwrap_or_default()
}

fn render(r: &str, old: Option<&str>, edit: &Edit) -> Result<String, String> {
    let s = style_of(old);
    let old_formula = old.and_then(|c| {
        let i = find_tag(c, "f")?;
        let open_end = i + c[i..].find('>')? + 1;
        let end = if c[..open_end].ends_with("/>") {
            open_end
        } else {
            open_end + c[open_end..].find("</f>")? + 4
        };
        Some(c[i..end].to_string())
    });
    match edit {
        Edit::Write(v) => {
            if old_formula.is_some() {
                return Err(format!("{r} holds a formula and is not an input cell"));
            }
            Ok(match v {
                Cell::Text(t) if t.is_empty() => format!("<c r=\"{r}\"{s}/>"),
                Cell::Text(t) => format!(
                    "<c r=\"{r}\"{s} t=\"inlineStr\"><is><t xml:space=\"preserve\">{}</t></is></c>",
                    escape(t)
                ),
                Cell::Number(n) => format!("<c r=\"{r}\"{s}><v>{}</v></c>", number(*n)),
                Cell::Empty => format!("<c r=\"{r}\"{s}/>"),
            })
        }
        Edit::Cache(v) => {
            let Some(f) = old_formula else {
                return Err(format!("{r} holds no formula to cache"));
            };
            Ok(match v {
                Cell::Text(t) => format!("<c r=\"{r}\"{s} t=\"str\">{f}<v>{}</v></c>", escape(t)),
                Cell::Number(n) => format!("<c r=\"{r}\"{s}>{f}<v>{}</v></c>", number(*n)),
                Cell::Empty => format!("<c r=\"{r}\"{s} t=\"str\">{f}<v></v></c>"),
            })
        }
    }
}

fn row_open(open: &str) -> String {
    let t = remove_attr(open.trim_end_matches("/>").trim_end_matches('>'), "spans");
    format!("{t}>")
}

pub fn patch_sheet(xml: &str, edits: &BTreeMap<(u32, u32), Edit>) -> Result<String, String> {
    if edits.is_empty() {
        return Ok(xml.to_string());
    }
    let (s, e) = sheet_data(xml).ok_or("sheet without sheetData")?;
    let data = &xml[s..e];
    let mut by_row: BTreeMap<u32, Vec<(u32, &Edit)>> = BTreeMap::new();
    for ((r, c), ed) in edits {
        by_row.entry(*r).or_default().push((*c, ed));
    }
    let existing = rows(data);
    let mut out = String::with_capacity(data.len() + edits.len() * 80);
    out.push_str("<sheetData>");
    let mut pending = by_row.into_iter().peekable();
    let emit_new = |out: &mut String, r: u32, cells: &[(u32, &Edit)]| -> Result<(), String> {
        out.push_str(&format!("<row r=\"{r}\">"));
        for (c, ed) in cells {
            out.push_str(&render(&format!("{}{r}", col_letters(*c)), None, ed)?);
        }
        out.push_str("</row>");
        Ok(())
    };
    for row in &existing {
        while let Some((r, _)) = pending.peek() {
            if *r < row.num {
                let (r, cells) = pending.next().ok_or("unreachable")?;
                emit_new(&mut out, r, &cells)?;
            } else {
                break;
            }
        }
        let mine = match pending.peek() {
            Some((r, _)) if *r == row.num => pending.next().map(|(_, c)| c),
            _ => None,
        };
        let Some(mine) = mine else {
            if row.open.ends_with("/>") {
                out.push_str(row.open);
            } else {
                out.push_str(row.open);
                out.push_str(row.body);
                out.push_str("</row>");
            }
            continue;
        };
        out.push_str(&row_open(row.open));
        let cells = row_cells(row.body);
        let mut edits_iter = mine.iter().peekable();
        for c in &cells {
            while let Some((col, ed)) = edits_iter.peek() {
                if *col < c.col {
                    out.push_str(&render(
                        &format!("{}{}", col_letters(*col), row.num),
                        None,
                        ed,
                    )?);
                    edits_iter.next();
                } else {
                    break;
                }
            }
            match edits_iter.peek() {
                Some((col, ed)) if *col == c.col => {
                    out.push_str(&render(
                        &format!("{}{}", col_letters(*col), row.num),
                        Some(c.xml),
                        ed,
                    )?);
                    edits_iter.next();
                }
                _ => out.push_str(c.xml),
            }
        }
        for (col, ed) in edits_iter {
            out.push_str(&render(
                &format!("{}{}", col_letters(*col), row.num),
                None,
                ed,
            )?);
        }
        out.push_str("</row>");
    }
    for (r, cells) in pending {
        emit_new(&mut out, r, &cells)?;
    }
    out.push_str("</sheetData>");
    Ok(format!("{}{}{}", &xml[..s], out, &xml[e..]))
}

pub fn count_validations(xml: &str) -> usize {
    tags(xml, "dataValidation").len() + tags(xml, "x14:dataValidation").len()
}

pub fn merged_cells(xml: &str) -> Vec<String> {
    tags(xml, "mergeCell")
        .iter()
        .filter_map(|t| attr(t, "ref"))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn refs_round_trip() {
        assert_eq!(col_index("A"), 1);
        assert_eq!(col_index("BR"), 70);
        assert_eq!(col_letters(70), "BR");
        assert_eq!(split_ref("$J$31"), Some((31, 10)));
    }

    #[test]
    fn patch_keeps_untouched_cells_and_orders_inserts() {
        let xml = r#"<worksheet><sheetData><row r="2" spans="1:3"><c r="A2" s="4" t="s"><v>0</v></c><c r="C2" s="5"><f>B2*2</f><v>0</v></c></row><row r="5"><c r="A5"/></row></sheetData><mergeCells count="1"><mergeCell ref="A5:B5"/></mergeCells></worksheet>"#;
        let mut edits = BTreeMap::new();
        edits.insert((2, 2), Edit::Write(Cell::Number(3.0)));
        edits.insert((2, 3), Edit::Cache(Cell::Number(6.0)));
        edits.insert((3, 1), Edit::Write(Cell::Text("a&b".into())));
        edits.insert((5, 1), Edit::Write(Cell::Text("x".into())));
        let out = patch_sheet(xml, &edits).unwrap();
        assert!(out.contains(r#"<row r="2"><c r="A2" s="4" t="s"><v>0</v></c><c r="B2"><v>3</v></c><c r="C2" s="5"><f>B2*2</f><v>6</v></c></row><row r="3"><c r="A3" t="inlineStr"><is><t xml:space="preserve">a&amp;b</t></is></c></row>"#), "{out}");
        assert!(out.contains(r#"<mergeCell ref="A5:B5"/>"#));
        let read = read_sheet(&out, &["L".into()]);
        assert_eq!(read[&(3, 1)].value, Cell::Text("a&b".into()));
        assert_eq!(read[&(2, 3)].formula.as_deref(), Some("B2*2"));
        let mut bad = BTreeMap::new();
        bad.insert((2, 3), Edit::Write(Cell::Number(1.0)));
        assert!(patch_sheet(xml, &bad).is_err());
    }
}
