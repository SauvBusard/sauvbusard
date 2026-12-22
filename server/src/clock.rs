use crate::domain::time;
use chrono::{DateTime, Duration, Utc};
use std::sync::atomic::{AtomicI64, Ordering};

#[derive(Debug, Default)]
pub struct Clock {
    offset_ms: AtomicI64,
    last_stamp_ms: AtomicI64,
}

impl Clock {
    pub fn now(&self) -> DateTime<Utc> {
        Utc::now() + Duration::milliseconds(self.offset_ms.load(Ordering::Relaxed))
    }

    pub fn stamp(&self) -> String {
        let wanted = self.now().timestamp_millis();
        let prev = self
            .last_stamp_ms
            .try_update(Ordering::SeqCst, Ordering::SeqCst, |last| {
                Some(wanted.max(last + 1))
            })
            .unwrap_or(wanted);
        let issued = wanted.max(prev + 1);
        time::fmt(DateTime::from_timestamp_millis(issued).unwrap_or_else(|| self.now()))
    }

    pub fn stamp_in(&self, delta: Duration) -> String {
        time::fmt(self.now() + delta)
    }

    pub fn advance(&self, delta: Duration) {
        self.offset_ms
            .fetch_add(delta.num_milliseconds(), Ordering::Relaxed);
    }
}

#[cfg(test)]
mod tests {
    use super::Clock;

    #[test]
    fn stamps_are_strictly_increasing_even_within_one_millisecond() {
        let clock = Clock::default();
        let stamps: Vec<String> = (0..2000).map(|_| clock.stamp()).collect();
        assert!(stamps.windows(2).all(|w| w[0] < w[1]));
    }
}
