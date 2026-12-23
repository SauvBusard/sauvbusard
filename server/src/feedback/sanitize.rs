use regex::{Regex, RegexBuilder};
use std::sync::LazyLock;

pub const MAX_LINES: usize = 300;
pub const MAX_LINE_CHARS: usize = 500;

const W: &str = r"(?-u:\b)";
const D: &str = r"[0-9]";

static RULES: LazyLock<Vec<(Regex, &'static str)>> = LazyLock::new(|| {
    [
        (r#"\[\s*[\[{"].*\]"#, "<json>", false),
        (r"\{.*\}", "<json>", false),
        (
            r"\b(authorization|proxy-authorization|cookie|set-cookie|x-api-key)\b\s*[:=].*",
            "$1: <secret>",
            true,
        ),
        (r"\bbearer\s+[A-Za-z0-9._~+/=-]+", "Bearer <secret>", true),
        (
            r"\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)?",
            "<secret>",
            false,
        ),
        (r"\bsbp_[A-Za-z0-9_-]+", "<secret>", false),
        (
            r#"\b(password|passwd|pwd|token|access_token|refresh_token|secret|code|totp|otp|recovery_code|recovery_codes|reset_code|api_key|session|sid)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)"#,
            "$1$2<secret>",
            true,
        ),
        (
            r#"\b(farmer_name|farmer_phone|farmer_email|farmer_contact|farmer|agriculteur|exploitant|phone|telephone|tel|email|name|nom|prenom|first_name|last_name|display_name|pseudonym|pseudo|address|adresse|contact|commune|lieu_dit|lieu-dit|lieudit|locality|place_name)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^,;&]+)"#,
            "$1$2<redacted>",
            true,
        ),
        (
            r#"\b(local_code|national_code|code_local|code_national|insee|code_insee)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)"#,
            "$1$2<code>",
            true,
        ),
        (
            r"\b(lat|lon|lng|latitude|longitude|x|y|easting|northing)\b(\s*[:=]\s*)-?\d+([.,]\d+)?",
            "$1$2<coord>",
            true,
        ),
        (r"\bgeo:-?\d\S*", "geo:<coord>", true),
        (
            r"@-?\d{1,3}\.\d+,-?\d{1,3}\.\d+(,\d+(\.\d+)?z)?",
            "@<coord>",
            false,
        ),
        (r"/\d{1,2}/-?\d{1,3}\.\d+/-?\d{1,3}\.\d+", "/<coord>", false),
        (r"([A-Za-z0-9/._~%-])#\S+", "$1#<fragment>", false),
        (r"([A-Za-z0-9/._~%-])\?\S+", "$1?<query>", false),
        (r"(/home/|/Users/|[A-Za-z]:\\Users\\)[^/\\\s]+", "$1<user>", false),
        (
            r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}",
            "<email>",
            false,
        ),
        (
            r"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b",
            "<id>",
            false,
        ),
        (r"\b[0-9A-Fa-f]{16,}\b", "<id>", false),
        (
            r"\b\d{2}[A-Z]{2,3}(\d{5}|2[AB]\d{3})[A-Z]{1,2}\b",
            "<code>",
            false,
        ),
        (r"(\+33\s?|\b0)[1-9]([\s.-]?\d{2}){4}\b", "<phone>", false),
        (r"\+\d{1,3}([\s.-]?\d){7,14}\b", "<phone>", false),
        (r"\b\d{1,3}(\.\d{1,3}){3}\b", "<ip>", false),
        (r"\b([0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}\b", "<ip>", false),
        (
            r"\b([0-9A-Fa-f]{1,4}:)+:([0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*)?",
            "<ip>",
            false,
        ),
        (
            r#"\d{1,3}\s*°\s*\d{1,2}\s*['′’]\s*(\d{1,2}([.,]\d+)?\s*("|″|”|''))?\s*[NSEOW]?"#,
            "<coord>",
            false,
        ),
        (r"-?\d{1,3}([.,]\d+)?\s*°\s*[NSEOW]?", "<coord>", false),
        (
            r"-?\b\d{1,3}[.,]\d{2,}\s*[,; /]\s*-?\d{1,3}[.,]\d{2,}\b",
            "<coord>",
            false,
        ),
        (
            r"\b\d{6,7}([.,]\d+)?\s*[,; /]\s*\d{6,7}([.,]\d+)?\b",
            "<coord>",
            false,
        ),
        (r"-?\b\d{1,3}[.,]\d{4,}\b", "<coord>", false),
        (r"\b(\d{5}|2[AB]\d{3})\b", "<code>", false),
        (r"([A-Za-z_-]/)\d+\b", "$1<id>", false),
        (r"\b[A-Za-z0-9]{32,}\b", "<secret>", false),
        (r"@[A-Za-z][A-Za-z0-9_.-]+", "@<pseudo>", false),
    ]
    .into_iter()
    .map(|(pattern, replacement, insensitive)| {
        let re = RegexBuilder::new(&pattern.replace(r"\b", W).replace(r"\d", D))
            .case_insensitive(insensitive)
            .build()
            .expect("sanitizer rule");
        (re, replacement)
    })
    .collect()
});

fn name_rules(names: &[&str]) -> Vec<Regex> {
    let mut names: Vec<&str> = names
        .iter()
        .map(|n| n.trim())
        .filter(|n| n.chars().count() >= 3)
        .collect();
    names.sort_by_key(|n| std::cmp::Reverse(n.len()));
    names.dedup();
    names
        .into_iter()
        .filter_map(|n| {
            RegexBuilder::new(&format!(
                r"(^|[^\p{{L}}\p{{N}}_]){}([^\p{{L}}\p{{N}}_]|$)",
                regex::escape(n)
            ))
            .case_insensitive(true)
            .build()
            .ok()
        })
        .collect()
}

fn line(raw: &str, names: &[Regex]) -> String {
    rules(raw.chars().take(MAX_LINE_CHARS).collect(), names)
}

fn rules(mut out: String, names: &[Regex]) -> String {
    for (re, replacement) in RULES.iter() {
        if re.is_match(&out) {
            out = re.replace_all(&out, *replacement).into_owned();
        }
    }
    for re in names {
        for _ in 0..2 {
            out = re.replace_all(&out, "$1<pseudo>$2").into_owned();
        }
    }
    out
}

pub fn sanitize_line(raw: &str, names: &[&str]) -> String {
    line(raw, &name_rules(names))
}

pub fn sanitize_text(raw: &str, names: &[&str]) -> String {
    let rules_for_names = name_rules(names);
    raw.lines()
        .map(|l| rules(l.to_string(), &rules_for_names))
        .collect::<Vec<_>>()
        .join("\n")
}

static REPEAT: LazyLock<Regex> = LazyLock::new(|| Regex::new(r" \(×([0-9]+)\)$").expect("repeat"));
static COLOUR: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"#[0-9A-Fa-f]{3,8}(?-u:\b)|(?i:rgba?|hsla?)\([^)]*\)").expect("colour")
});
static NUMBER: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"[0-9]+").expect("number"));
static DURATION: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?-u:\b)[0-9]+ ms(?-u:\b)").expect("duration"));
static REQUEST: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?-u:\b)(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) \S+ ([0-9]{3}|réseau)")
        .expect("request")
});

fn similarity_key(line: &str) -> String {
    let line = DURATION.replace_all(line, "0 ms");
    let line = COLOUR.replace_all(&line, "#");
    let numbers = |s: &str| NUMBER.replace_all(s, "0").into_owned();
    match REQUEST.find(&line) {
        Some(m) => format!(
            "{}{}{}",
            numbers(&line[..m.start()]),
            m.as_str(),
            numbers(&line[m.end()..])
        ),
        None => numbers(&line),
    }
}

pub fn collapse_repeats(lines: Vec<String>) -> Vec<String> {
    let mut out: Vec<(String, String, u64)> = Vec::new();
    for l in lines {
        let (text, count) = match REPEAT.captures(&l) {
            Some(c) => (
                l[..c.get(0).expect("match").start()].to_string(),
                c[1].parse().unwrap_or(1),
            ),
            None => (l.clone(), 1),
        };
        let key = similarity_key(&text);
        match out.last_mut() {
            Some(last) if last.1 == key => last.2 += count,
            _ => out.push((text, key, count)),
        }
    }
    out.into_iter()
        .map(|(text, _, n)| {
            if n > 1 {
                format!("{text} (×{n})")
            } else {
                text
            }
        })
        .collect()
}

pub fn sanitize_logs(raw: &str, names: &[&str]) -> String {
    let rules = name_rules(names);
    let lines: Vec<&str> = raw.lines().collect();
    let start = lines.len().saturating_sub(MAX_LINES);
    collapse_repeats(lines[start..].iter().map(|l| line(l, &rules)).collect()).join("\n")
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;

    #[test]
    fn shared_fixture() {
        let raw = std::fs::read_to_string(concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../qa/fixtures/feedback/sanitize.json"
        ))
        .expect("fixture");
        let fixture: Value = serde_json::from_str(&raw).expect("json");
        let names: Vec<&str> = fixture["names"]
            .as_array()
            .expect("names")
            .iter()
            .filter_map(Value::as_str)
            .collect();
        for case in fixture["cases"].as_array().expect("cases") {
            let input = case["input"].as_str().expect("input");
            let expected = case["expected"].as_str().expect("expected");
            let out = if case["mode"] == "text" {
                sanitize_text(input, &names)
            } else {
                sanitize_logs(input, &names)
            };
            assert_eq!(out, expected, "case {}", case["name"]);
        }
    }

    #[test]
    fn keeps_the_last_lines_only() {
        let raw: String = (0..400)
            .map(|i| {
                format!(
                    "ligne {i} {}\n",
                    if i % 2 == 0 { "paire" } else { "impaire" }
                )
            })
            .collect();
        let out = sanitize_logs(&raw, &[]);
        let lines: Vec<&str> = out.lines().collect();
        assert_eq!(lines.len(), MAX_LINES);
        assert_eq!(lines[0], "ligne 100 paire");
        assert_eq!(lines[MAX_LINES - 1], "ligne 399 impaire");
    }

    #[test]
    fn truncates_long_lines() {
        let out = sanitize_line(&"a ".repeat(400), &[]);
        assert_eq!(out.chars().count(), MAX_LINE_CHARS);
    }
}
