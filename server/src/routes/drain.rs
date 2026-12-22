use axum::body::Body;
use axum::extract::Request;
use axum::middleware::Next;
use axum::response::Response;
use http_body::{Body as HttpBody, Frame, SizeHint};
use http_body_util::BodyExt;
use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::task::{Context, Poll};
use std::time::Duration;

pub const DRAIN_LIMIT: u64 = 2 * 1024 * 1024 + 64 * 1024;
const DRAIN_TIMEOUT: Duration = Duration::from_secs(5);

struct Tracked {
    body: Body,
    read: u64,
    ended: bool,
}

struct Shared(Arc<Mutex<Tracked>>);

impl HttpBody for Shared {
    type Data = bytes::Bytes;
    type Error = axum::Error;

    fn poll_frame(
        self: Pin<&mut Self>,
        cx: &mut Context<'_>,
    ) -> Poll<Option<Result<Frame<Self::Data>, Self::Error>>> {
        let mut t = self.0.lock().expect("body lock");
        let polled = Pin::new(&mut t.body).poll_frame(cx);
        match &polled {
            Poll::Ready(Some(Ok(f))) => {
                t.read += f.data_ref().map_or(0, |d| d.len() as u64);
            }
            Poll::Ready(None) | Poll::Ready(Some(Err(_))) => t.ended = true,
            Poll::Pending => {}
        }
        polled
    }

    fn is_end_stream(&self) -> bool {
        self.0.lock().expect("body lock").body.is_end_stream()
    }

    fn size_hint(&self) -> SizeHint {
        self.0.lock().expect("body lock").body.size_hint()
    }
}

pub async fn drain_unread_body(req: Request, next: Next) -> Response {
    let (parts, body) = req.into_parts();
    let tracked = Arc::new(Mutex::new(Tracked {
        body,
        read: 0,
        ended: false,
    }));
    let req = Request::from_parts(parts, Body::new(Shared(tracked.clone())));
    let response = next.run(req).await;
    if let Ok(t) = Arc::try_unwrap(tracked) {
        let Tracked {
            mut body,
            mut read,
            ended,
        } = t.into_inner().expect("body lock");
        if !ended && !body.is_end_stream() {
            let _ = tokio::time::timeout(DRAIN_TIMEOUT, async {
                while read < DRAIN_LIMIT {
                    match body.frame().await {
                        Some(Ok(f)) => read += f.data_ref().map_or(0, |d| d.len() as u64),
                        _ => break,
                    }
                }
            })
            .await;
        }
    }
    response
}
