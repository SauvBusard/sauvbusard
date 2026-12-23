pub mod github;
pub mod sanitize;

use serde_json::{Map, Value};

pub const DESCRIPTION_MAX_CHARS: usize = 5000;
pub const STEPS_MAX_CHARS: usize = 2000;
pub const LOGS_MAX_BYTES: usize = 262_144;
pub const LOGS_MAX_ISSUE_CHARS: usize = 40_000;
pub const CONTEXT_MAX_BYTES: usize = 8192;
pub const CONTEXT_VALUE_MAX_CHARS: usize = 120;
pub const PHOTOS_MAX: usize = 3;
pub const VIDEOS_MAX: usize = 1;
pub const BODY_LIMIT_BYTES: usize = 22 * 1024 * 1024;
pub const PER_HOUR: i64 = 5;
pub const PER_DAY: i64 = 20;
pub const TITLE_SNIPPET_CHARS: usize = 60;
pub const RETENTION_DAYS: i64 = 365;

pub const CONTEXT_KEYS: [&str; 11] = [
    "app_version",
    "build",
    "platform",
    "os_version",
    "device_class",
    "screen",
    "locale",
    "theme",
    "sun_mode",
    "network",
    "route",
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Category {
    Bug,
    Idea,
    Question,
}

impl Category {
    pub fn parse(s: &str) -> Option<Self> {
        match s {
            "bug" => Some(Self::Bug),
            "idea" => Some(Self::Idea),
            "question" => Some(Self::Question),
            _ => None,
        }
    }

    pub fn code(self) -> &'static str {
        match self {
            Self::Bug => "bug",
            Self::Idea => "idea",
            Self::Question => "question",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Bug => "Bug",
            Self::Idea => "Idée",
            Self::Question => "Question",
        }
    }

    pub fn label_name(self) -> &'static str {
        match self {
            Self::Bug => "bug",
            _ => "retour",
        }
    }
}

pub enum MediaKind {
    Photo,
    Video,
}

pub struct StoredMedia {
    pub kind: MediaKind,
    pub url: String,
}

pub struct Report<'a> {
    pub surface: &'a str,
    pub category: Category,
    pub description: &'a str,
    pub steps: Option<&'a str>,
    pub context: &'a [(String, String)],
    pub logs: Option<&'a str>,
    pub reporter: &'a str,
    pub media: &'a [StoredMedia],
}

pub fn clean_context(raw: &Value, names: &[&str]) -> Vec<(String, String)> {
    let empty = Map::new();
    let obj = raw.as_object().unwrap_or(&empty);
    CONTEXT_KEYS
        .iter()
        .filter_map(|k| {
            let v = match obj.get(*k)? {
                Value::String(s) => s.clone(),
                Value::Number(n) => n.to_string(),
                Value::Bool(b) => b.to_string(),
                _ => return None,
            };
            let one_line = v.replace(['\r', '\n'], " ");
            let short: String = one_line.chars().take(CONTEXT_VALUE_MAX_CHARS).collect();
            let clean = sanitize::sanitize_line(&short, names);
            (!clean.trim().is_empty()).then(|| (k.to_string(), clean))
        })
        .collect()
}

pub fn clean_logs(raw: &str, names: &[&str]) -> String {
    let clean = sanitize::sanitize_logs(raw, names);
    let total = clean.chars().count();
    if total <= LOGS_MAX_ISSUE_CHARS {
        return clean;
    }
    let tail: String = clean.chars().skip(total - LOGS_MAX_ISSUE_CHARS).collect();
    match tail.split_once('\n') {
        Some((_, rest)) => rest.to_string(),
        None => tail,
    }
}

pub fn title(surface: &str, category: Category, description: &str) -> String {
    let flat = description.split_whitespace().collect::<Vec<_>>().join(" ");
    let snippet: String = flat.chars().take(TITLE_SNIPPET_CHARS).collect();
    format!("[{surface}] {} : {snippet}", category.label())
}

fn fenced(text: &str) -> String {
    format!("~~~~text\n{}\n~~~~", text.replace("~~~~", "~ ~ ~ ~"))
}

fn inline(text: &str) -> String {
    format!("`{}`", text.replace('`', "'").replace('|', "/"))
}

pub fn body(r: &Report) -> String {
    let mut out = String::new();
    out.push_str("## Description\n\n");
    out.push_str(&fenced(r.description));
    out.push_str("\n\n");
    if let Some(steps) = r.steps {
        out.push_str("## Étapes pour reproduire\n\n");
        out.push_str(&fenced(steps));
        out.push_str("\n\n");
    }
    out.push_str("## Contexte technique\n\n");
    out.push_str(&format!("- Origine : {}\n", r.surface));
    out.push_str(&format!("- Catégorie : {}\n", r.category.label()));
    out.push_str(&format!("- Auteur : r-{}\n", r.reporter));
    for (k, v) in r.context {
        out.push_str(&format!("- {k} : {}\n", inline(v)));
    }
    out.push('\n');
    if let Some(logs) = r.logs {
        let lines = logs.lines().count();
        out.push_str("## Journal technique\n\n");
        out.push_str(&format!(
            "<details><summary>Journal désensibilisé ({lines} lignes)</summary>\n\n{}\n\n</details>\n\n",
            fenced(logs)
        ));
    }
    if !r.media.is_empty() {
        out.push_str("## Médias\n\n");
        let mut photo = 0;
        for m in r.media {
            match m.kind {
                MediaKind::Photo => {
                    photo += 1;
                    out.push_str(&format!("![Image {photo}]({}?raw=true)\n\n", m.url));
                }
                MediaKind::Video => out.push_str(&format!("[Vidéo]({})\n\n", m.url)),
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn title_uses_the_first_sixty_characters() {
        let t = title(
            "app",
            Category::Bug,
            "  La carte\nne   s'affiche plus quand je reviens de la fiche d'un nid en mode soleil ",
        );
        assert_eq!(
            t,
            "[app] Bug : La carte ne s'affiche plus quand je reviens de la fiche d'un"
        );
        assert_eq!(title("site", Category::Idea, "x"), "[site] Idée : x");
    }

    #[test]
    fn context_keeps_known_keys_and_sanitizes_values() {
        let raw = json!({
            "route": "/nests/0190f2a4-1b2c-7d3e-8f40-123456789abc?tab=visits",
            "screen": "412x915@2.6",
            "secret": "drop me",
            "network": true,
            "locale": {"nested": 1},
            "os_version": "Android 14 chez Busard_Lorrain",
        });
        let ctx = clean_context(&raw, &["Busard_Lorrain"]);
        assert_eq!(
            ctx,
            vec![
                (
                    "os_version".to_string(),
                    "Android 14 chez <pseudo>".to_string()
                ),
                ("screen".to_string(), "412x915@2.6".to_string()),
                ("network".to_string(), "true".to_string()),
                ("route".to_string(), "/nests/<id>?<query>".to_string()),
            ]
        );
    }

    #[test]
    fn logs_keep_the_tail_within_the_issue_budget() {
        let filler = "ab ".repeat(130);
        let raw: String = (0..300).map(|i| format!("{i:03} {filler}\n")).collect();
        let out = clean_logs(&raw, &[]);
        assert!(out.chars().count() <= LOGS_MAX_ISSUE_CHARS);
        assert!(out.ends_with(&format!("299 {filler}")));
        assert!(out.starts_with(|c: char| c.is_ascii_digit()));
    }

    #[test]
    fn body_neutralises_fences_and_links_media() {
        let media = [
            StoredMedia {
                kind: MediaKind::Photo,
                url: "https://github.com/o/r/blob/main/media/1.jpg".into(),
            },
            StoredMedia {
                kind: MediaKind::Video,
                url: "https://github.com/o/r/blob/main/media/2.mp4".into(),
            },
        ];
        let ctx = vec![("route".to_string(), "/a|b`c".to_string())];
        let b = body(&Report {
            surface: "app",
            category: Category::Bug,
            description: "avant ~~~~ après",
            steps: None,
            context: &ctx,
            logs: Some("l1\nl2"),
            reporter: "0123456789ab",
            media: &media,
        });
        assert!(b.contains("avant ~ ~ ~ ~ après"));
        assert!(!b.contains("Étapes pour reproduire"));
        assert!(b.contains("- Auteur : r-0123456789ab\n"));
        assert!(b.contains("- route : `/a/b'c`\n"));
        assert!(b.contains("<details><summary>Journal désensibilisé (2 lignes)</summary>"));
        assert!(b.contains("![Image 1](https://github.com/o/r/blob/main/media/1.jpg?raw=true)"));
        assert!(b.contains("[Vidéo](https://github.com/o/r/blob/main/media/2.mp4)"));
    }
}
