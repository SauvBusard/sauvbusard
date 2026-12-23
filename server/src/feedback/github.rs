use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde_json::{Value, json};
use std::sync::LazyLock;
use std::time::Duration;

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
    async fn send(
        &self,
        method: reqwest::Method,
        path: &str,
        body: &Value,
    ) -> Result<Value, String> {
        let url = format!(
            "{}/repos/{}/{path}",
            self.api.trim_end_matches('/'),
            self.repo
        );
        let res = CLIENT
            .request(method, &url)
            .bearer_auth(self.token)
            .header("accept", "application/vnd.github+json")
            .header("x-github-api-version", "2022-11-28")
            .header("content-type", "application/json")
            .body(serde_json::to_vec(body).map_err(|e| e.to_string())?)
            .send()
            .await
            .map_err(|e| format!("github request failed: {}", e.without_url()))?;
        let status = res.status();
        let bytes = res
            .bytes()
            .await
            .map_err(|e| format!("github body: {}", e.without_url()))?;
        if !status.is_success() {
            return Err(format!("github answered {status} on {path}"));
        }
        serde_json::from_slice(&bytes).map_err(|e| format!("github json: {e}"))
    }

    pub async fn put_file(
        &self,
        path: &str,
        bytes: &[u8],
        message: &str,
    ) -> Result<String, String> {
        let body = json!({ "message": message, "content": STANDARD.encode(bytes) });
        let v = self
            .send(reqwest::Method::PUT, &format!("contents/{path}"), &body)
            .await?;
        v["content"]["html_url"]
            .as_str()
            .map(str::to_string)
            .ok_or_else(|| "github contents response without html_url".to_string())
    }

    pub async fn create_issue(
        &self,
        title: &str,
        body: &str,
        labels: &[&str],
    ) -> Result<(i64, String), String> {
        let v = self
            .send(
                reqwest::Method::POST,
                "issues",
                &json!({ "title": title, "body": body, "labels": labels }),
            )
            .await?;
        match (v["number"].as_i64(), v["html_url"].as_str()) {
            (Some(n), Some(url)) => Ok((n, url.to_string())),
            _ => Err("github issue response without number".into()),
        }
    }
}
