use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use reqwest::{Method, StatusCode};
use serde_json::{Value, json};
use std::sync::LazyLock;
use std::time::Duration;

pub const MEDIA_BRANCH: &str = "feedback-media";
const WEB: &str = "https://github.com";

static CLIENT: LazyLock<reqwest::Client> = LazyLock::new(|| {
    reqwest::Client::builder()
        .timeout(Duration::from_secs(60))
        .user_agent(concat!("sauvbusard-server/", env!("CARGO_PKG_VERSION")))
        .build()
        .expect("http client")
});

pub struct Github<'a> {
    pub api: &'a str,
    pub repo: &'a str,
    pub token: &'a str,
}

impl Github<'_> {
    async fn call(
        &self,
        method: Method,
        path: &str,
        body: Option<&Value>,
    ) -> Result<(StatusCode, Value), String> {
        let url = format!(
            "{}/repos/{}/{path}",
            self.api.trim_end_matches('/'),
            self.repo
        );
        let mut req = CLIENT
            .request(method, &url)
            .bearer_auth(self.token)
            .header("accept", "application/vnd.github+json")
            .header("x-github-api-version", "2022-11-28");
        if let Some(b) = body {
            req = req
                .header("content-type", "application/json")
                .body(serde_json::to_vec(b).map_err(|e| e.to_string())?);
        }
        let res = req
            .send()
            .await
            .map_err(|e| format!("github request failed: {}", e.without_url()))?;
        let status = res.status();
        let bytes = res
            .bytes()
            .await
            .map_err(|e| format!("github body: {}", e.without_url()))?;
        Ok((
            status,
            serde_json::from_slice(&bytes).unwrap_or(Value::Null),
        ))
    }

    async fn send(&self, method: Method, path: &str, body: &Value) -> Result<Value, String> {
        let (status, v) = self.call(method, path, Some(body)).await?;
        if !status.is_success() {
            return Err(format!("github answered {status} on {path}"));
        }
        Ok(v)
    }

    async fn ensure_branch(&self) -> Result<(), String> {
        let (status, _) = self
            .call(Method::GET, &format!("git/ref/heads/{MEDIA_BRANCH}"), None)
            .await?;
        if status.is_success() {
            return Ok(());
        }
        if status != StatusCode::NOT_FOUND {
            return Err(format!("github answered {status} on the media branch"));
        }
        let readme = "Pièces jointes publiées des retours d'utilisation SauvBusard, après vérification par un administrateur. Branche orpheline, jamais fusionnée.\n";
        let tree = self
            .send(
                Method::POST,
                "git/trees",
                &json!({ "tree": [{ "path": "README.md", "mode": "100644", "type": "blob", "content": readme }] }),
            )
            .await?;
        let commit = self
            .send(
                Method::POST,
                "git/commits",
                &json!({ "message": "Branche des pièces jointes des retours", "tree": tree["sha"], "parents": [] }),
            )
            .await?;
        let (status, _) = self
            .call(
                Method::POST,
                "git/refs",
                Some(&json!({ "ref": format!("refs/heads/{MEDIA_BRANCH}"), "sha": commit["sha"] })),
            )
            .await?;
        if status.is_success() || status == StatusCode::UNPROCESSABLE_ENTITY {
            Ok(())
        } else {
            Err(format!(
                "github answered {status} creating the media branch"
            ))
        }
    }

    pub async fn publish_file(
        &self,
        path: &str,
        bytes: &[u8],
        message: &str,
    ) -> Result<String, String> {
        self.ensure_branch().await?;
        let body = json!({ "message": message, "content": STANDARD.encode(bytes), "branch": MEDIA_BRANCH });
        let (status, _) = self
            .call(Method::PUT, &format!("contents/{path}"), Some(&body))
            .await?;
        if !status.is_success() && status != StatusCode::UNPROCESSABLE_ENTITY {
            return Err(format!("github answered {status} on a media file"));
        }
        Ok(format!("{WEB}/{}/raw/{MEDIA_BRANCH}/{path}", self.repo))
    }

    pub async fn create_issue(
        &self,
        title: &str,
        body: &str,
        labels: &[&str],
    ) -> Result<(i64, String), String> {
        let v = self
            .send(
                Method::POST,
                "issues",
                &json!({ "title": title, "body": body, "labels": labels }),
            )
            .await?;
        match (v["number"].as_i64(), v["html_url"].as_str()) {
            (Some(n), Some(url)) => Ok((n, url.to_string())),
            _ => Err("github issue response without number".into()),
        }
    }

    pub async fn update_issue(&self, number: i64, body: &str) -> Result<(), String> {
        self.send(
            Method::PATCH,
            &format!("issues/{number}"),
            &json!({ "body": body }),
        )
        .await
        .map(|_| ())
    }
}
