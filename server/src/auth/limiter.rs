use std::collections::HashMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

const SWEEP_ABOVE: usize = 10_000;
const MAX_KEYS: usize = 200_000;

type Hits = HashMap<String, (Duration, Vec<Instant>)>;

pub struct RateLimiter {
    hits: Mutex<(Hits, Instant)>,
}

impl RateLimiter {
    pub fn new() -> Self {
        Self {
            hits: Mutex::new((HashMap::new(), Instant::now())),
        }
    }

    pub fn blocked(&self, key: &str, limit: u32, window: Duration) -> Option<u64> {
        let now = Instant::now();
        let guard = self.hits.lock().unwrap_or_else(|e| e.into_inner());
        let (_, entry) = guard.0.get(key)?;
        let recent: Vec<&Instant> = entry
            .iter()
            .filter(|t| now.duration_since(**t) < window)
            .collect();
        (recent.len() as u32 >= limit).then(|| {
            recent
                .first()
                .map(|t| window.saturating_sub(now.duration_since(**t)).as_secs() + 1)
                .unwrap_or(1)
        })
    }

    pub fn check(&self, key: &str, limit: u32, window: Duration) -> Result<(), u64> {
        let now = Instant::now();
        let mut guard = self.hits.lock().unwrap_or_else(|e| e.into_inner());
        let (map, swept) = &mut *guard;
        if map.len() > SWEEP_ABOVE && now.duration_since(*swept) >= Duration::from_secs(1) {
            map.retain(|_, (w, v)| v.last().is_some_and(|t| now.duration_since(*t) < *w));
            *swept = now;
        }
        if map.len() >= MAX_KEYS && !map.contains_key(key) {
            return Err(1);
        }
        let (kept, entry) = map
            .entry(key.to_string())
            .or_insert_with(|| (window, Vec::new()));
        *kept = (*kept).max(window);
        entry.retain(|t| now.duration_since(*t) < window);
        if entry.len() as u32 >= limit {
            let wait = entry
                .first()
                .map(|t| window.saturating_sub(now.duration_since(*t)).as_secs() + 1)
                .unwrap_or(1);
            return Err(wait);
        }
        entry.push(now);
        Ok(())
    }
}

impl Default for RateLimiter {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn long_window_survives_a_sweep_triggered_by_short_keys() {
        let l = RateLimiter::new();
        let long = Duration::from_secs(900);
        for _ in 0..5 {
            assert!(l.check("recover:ip", 5, long).is_ok());
        }
        for i in 0..SWEEP_ABOVE + 10 {
            let _ = l.check(&format!("auth:{i}"), 10, Duration::from_millis(1));
        }
        std::thread::sleep(Duration::from_millis(5));
        {
            let mut g = l.hits.lock().unwrap();
            g.1 = Instant::now() - Duration::from_secs(2);
        }
        let _ = l.check("auth:trigger", 10, Duration::from_millis(1));
        assert!(l.check("recover:ip", 5, long).is_err());
    }
}
