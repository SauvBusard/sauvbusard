use crate::config::{Config, PhotoStoreKind};
use bytes::Bytes;
use chrono::{DateTime, Utc};
use object_store::path::Path as StorePath;
use object_store::{ObjectStore, ObjectStoreExt, PutPayload};
use std::future::Future;
use std::pin::Pin;
use std::sync::Arc;

pub type StoreFuture<'a, T> = Pin<Box<dyn Future<Output = Result<T, String>> + Send + 'a>>;

pub trait PhotoStore: Send + Sync {
    fn put<'a>(&'a self, key: &'a str, data: Bytes) -> StoreFuture<'a, ()>;
    fn get<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<Bytes>>;
    fn delete<'a>(&'a self, key: &'a str) -> StoreFuture<'a, ()>;
    fn size<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<u64>>;
    fn get_range<'a>(&'a self, key: &'a str, start: u64, end: u64) -> StoreFuture<'a, Bytes>;
    fn list<'a>(&'a self, prefix: &'a str) -> StoreFuture<'a, Vec<StoredObject>>;
}

pub struct StoredObject {
    pub key: String,
    pub size: u64,
    pub last_modified: DateTime<Utc>,
}

pub struct ObjectPhotoStore {
    inner: Arc<dyn ObjectStore>,
}

pub type FsStore = ObjectPhotoStore;
pub type S3Store = ObjectPhotoStore;

impl ObjectPhotoStore {
    pub fn fs(dir: &std::path::Path) -> Result<Self, String> {
        std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
        let store = object_store::local::LocalFileSystem::new_with_prefix(dir)
            .map_err(|e| e.to_string())?;
        Ok(Self {
            inner: Arc::new(store),
        })
    }

    pub fn s3(config: &Config) -> Result<Self, String> {
        let mut b = object_store::aws::AmazonS3Builder::new()
            .with_bucket_name(config.s3_bucket.clone().unwrap_or_default())
            .with_access_key_id(config.s3_access_key.clone().unwrap_or_default())
            .with_secret_access_key(config.s3_secret_key.clone().unwrap_or_default())
            .with_region(
                config
                    .s3_region
                    .clone()
                    .unwrap_or_else(|| "us-east-1".into()),
            );
        if let Some(endpoint) = &config.s3_endpoint {
            b = b
                .with_endpoint(endpoint.clone())
                .with_allow_http(endpoint.starts_with("http://"));
        }
        Ok(Self {
            inner: Arc::new(b.build().map_err(|e| e.to_string())?),
        })
    }
}

impl PhotoStore for ObjectPhotoStore {
    fn put<'a>(&'a self, key: &'a str, data: Bytes) -> StoreFuture<'a, ()> {
        Box::pin(async move {
            self.inner
                .put(&StorePath::from(key), PutPayload::from_bytes(data))
                .await
                .map(|_| ())
                .map_err(|e| e.to_string())
        })
    }

    fn get<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<Bytes>> {
        Box::pin(async move {
            match self.inner.get(&StorePath::from(key)).await {
                Ok(r) => r.bytes().await.map(Some).map_err(|e| e.to_string()),
                Err(object_store::Error::NotFound { .. }) => Ok(None),
                Err(e) => Err(e.to_string()),
            }
        })
    }

    fn size<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<u64>> {
        Box::pin(async move {
            match self.inner.head(&StorePath::from(key)).await {
                Ok(m) => Ok(Some(m.size)),
                Err(object_store::Error::NotFound { .. }) => Ok(None),
                Err(e) => Err(e.to_string()),
            }
        })
    }

    fn get_range<'a>(&'a self, key: &'a str, start: u64, end: u64) -> StoreFuture<'a, Bytes> {
        Box::pin(async move {
            self.inner
                .get_range(&StorePath::from(key), start..end)
                .await
                .map_err(|e| e.to_string())
        })
    }

    fn list<'a>(&'a self, prefix: &'a str) -> StoreFuture<'a, Vec<StoredObject>> {
        Box::pin(async move {
            let found = self
                .inner
                .list_with_delimiter(Some(&StorePath::from(prefix)))
                .await
                .map_err(|e| e.to_string())?;
            Ok(found
                .objects
                .into_iter()
                .map(|m| StoredObject {
                    key: m.location.to_string(),
                    size: m.size,
                    last_modified: m.last_modified,
                })
                .collect())
        })
    }

    fn delete<'a>(&'a self, key: &'a str) -> StoreFuture<'a, ()> {
        Box::pin(async move {
            match self.inner.delete(&StorePath::from(key)).await {
                Ok(()) | Err(object_store::Error::NotFound { .. }) => Ok(()),
                Err(e) => Err(e.to_string()),
            }
        })
    }
}

pub fn from_config(config: &Config) -> Result<Arc<dyn PhotoStore>, String> {
    Ok(match config.photo_store {
        PhotoStoreKind::Fs => Arc::new(FsStore::fs(&config.photo_dir)?),
        PhotoStoreKind::S3 => Arc::new(S3Store::s3(config)?),
    })
}

pub fn full_key(id: &str) -> String {
    format!("photos/{id}.jpg")
}

pub fn thumb_key(id: &str) -> String {
    format!("photos/{id}_thumb.jpg")
}

pub const MEMBERSHIP_CARD_PREFIX: &str = "private/membership-cards/";

pub fn membership_card_key() -> String {
    use rand::TryRng;
    let mut token = [0u8; 32];
    rand::rngs::SysRng
        .try_fill_bytes(&mut token)
        .expect("operating system random source");
    let hex: String = token.iter().map(|b| format!("{b:02x}")).collect();
    format!("{MEMBERSHIP_CARD_PREFIX}{hex}.jpg")
}

pub const FEEDBACK_MEDIA_PREFIX: &str = "private/feedback-media/";

pub fn feedback_media_key(id: &str, ext: &str) -> String {
    format!("{FEEDBACK_MEDIA_PREFIX}{id}.{ext}")
}
