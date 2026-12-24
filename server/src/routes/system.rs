use crate::app::AppState;
use crate::config::Config;
use crate::domain::reference::*;
use crate::error::{ApiError, ApiResult};
use crate::geo;
use axum::Json;
use axum::extract::State;
use serde_json::{Value, json};

pub async fn health(State(state): State<AppState>) -> ApiResult<Json<Value>> {
    sqlx::query("SELECT 1")
        .execute(&state.pool)
        .await
        .map_err(ApiError::internal)?;
    Ok(Json(
        json!({ "status": "ok", "version": env!("CARGO_PKG_VERSION"), "db": "ok" }),
    ))
}

pub async fn reference(State(state): State<AppState>) -> Json<Value> {
    let mut v = (*state.reference).clone();
    if let Ok(mut conn) = state.pool.acquire().await
        && let Ok(codes) = crate::domain::territory::active(&mut conn).await
    {
        v["territory"] = crate::domain::territory::payload(&codes);
    }
    Json(v)
}

fn labels(codes: Codes) -> Value {
    Value::Array(
        codes
            .iter()
            .map(|(c, l)| json!({ "code": c, "label_fr": l }))
            .collect(),
    )
}

pub fn build_reference(config: &Config) -> Value {
    json!({
        "privacy_policy_version": config.privacy_policy_version,
        "data_controller": config.data_controller,
        "privacy_contact_email": config.privacy_contact_email,
        "registration_open": config.registration_open,
        "membership_card": crate::media::membership_card_policy(config),
        "terms_version": config.terms_version,
        "support_contact": config.support_contact(),
        "moderation_response_hours": crate::moderation::RESPONSE_HOURS,
        "report_reasons": labels(crate::moderation::REASONS),
        "trash_days": 90,
        "media_limits": crate::media::limits(config),
        "account_deletion_grace_days": config.account_deletion_grace_days.min(28),
        "species": SPECIES_META.iter().map(|(code, national, taxref, scientific, abbr)| {
            let label = SPECIES.iter().find(|(c, _)| c == code).map(|(_, l)| *l).unwrap_or_default();
            json!({
                "code": code,
                "national_code": national,
                "taxref_cd_nom": taxref,
                "label_fr": label,
                "scientific_name": scientific,
                "map_abbr": abbr,
            })
        }).collect::<Vec<_>>(),
        "sexes": labels(SEXES),
        "breeding_indices": BREEDING_INDICES.iter().map(|(c, l)| json!({ "code": c, "label_fr": l })).collect::<Vec<_>>(),
        "tag_statuses": labels(TAG_STATUSES),
        "nest_statuses": labels(NEST_STATUSES),
        "nest_status_transitions": NEST_TRANSITIONS.iter().map(|(k, v)| (k.to_string(), json!(v))).collect::<serde_json::Map<_, _>>(),
        "sheet_types": labels(SHEET_TYPES),
        "nest_types": labels(NEST_TYPES),
        "habitats": labels(HABITATS),
        "protection_methods": labels(PROTECTION_METHODS),
        "adult_identities": labels(ADULT_IDENTITIES),
        "chick_sexes": labels(CHICK_SEXES),
        "farmer_agreements": labels(FARMER_AGREEMENTS),
        "wing_age_table": WING_AGE_TABLE.iter().map(|(age, p, c, a)| json!({
            "age_days": age, "pygargus": p, "cyaneus": c, "aeruginosus": a,
        })).collect::<Vec<_>>(),
        "departements": geo::departements().iter().map(|d| json!({
            "code": d.code, "name": d.name, "region_code": d.region_code, "region_name": d.region_name,
        })).collect::<Vec<_>>(),
    })
}
