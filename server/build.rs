fn main() {
    println!("cargo:rerun-if-changed=migrations");
    println!("cargo:rerun-if-env-changed=SAUVBUSARD_GIT_SHA");
    if std::env::var_os("SAUVBUSARD_GIT_SHA").is_none() {
        let sha = std::process::Command::new("git")
            .args(["rev-parse", "--short", "HEAD"])
            .output()
            .ok()
            .filter(|o| o.status.success())
            .and_then(|o| String::from_utf8(o.stdout).ok())
            .map(|s| s.trim().to_string())
            .unwrap_or_else(|| "unknown".into());
        println!("cargo:rustc-env=SAUVBUSARD_GIT_SHA={sha}");
    }
}
