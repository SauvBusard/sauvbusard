use serde_json::Value;

type Ring = Vec<(f64, f64)>;

pub struct Polygon {
    rings: Vec<Ring>,
    min: (f64, f64),
    max: (f64, f64),
}

pub struct MultiPolygon {
    polygons: Vec<Polygon>,
}

fn in_ring(ring: &Ring, x: f64, y: f64) -> bool {
    let mut inside = false;
    let mut j = ring.len().wrapping_sub(1);
    for i in 0..ring.len() {
        let (xi, yi) = ring[i];
        let (xj, yj) = ring[j];
        if (yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi {
            inside = !inside;
        }
        j = i;
    }
    inside
}

impl Polygon {
    fn contains(&self, x: f64, y: f64) -> bool {
        if x < self.min.0 || x > self.max.0 || y < self.min.1 || y > self.max.1 {
            return false;
        }
        let Some((outer, holes)) = self.rings.split_first() else {
            return false;
        };
        in_ring(outer, x, y) && !holes.iter().any(|h| in_ring(h, x, y))
    }
}

impl MultiPolygon {
    pub fn contains(&self, x: f64, y: f64) -> bool {
        self.polygons.iter().any(|p| p.contains(x, y))
    }

    pub fn bbox(&self) -> (f64, f64, f64, f64) {
        let mut b = (f64::MAX, f64::MAX, f64::MIN, f64::MIN);
        for p in &self.polygons {
            b = (
                b.0.min(p.min.0),
                b.1.min(p.min.1),
                b.2.max(p.max.0),
                b.3.max(p.max.1),
            );
        }
        b
    }
}

fn parse_ring(v: &Value) -> Result<Ring, String> {
    let pts = v.as_array().ok_or("ring must be an array")?;
    if pts.len() < 4 {
        return Err("ring needs at least 4 positions".into());
    }
    pts.iter()
        .map(|p| {
            let a = p.as_array().ok_or("position must be an array")?;
            let x = a
                .first()
                .and_then(Value::as_f64)
                .ok_or("invalid longitude")?;
            let y = a.get(1).and_then(Value::as_f64).ok_or("invalid latitude")?;
            if !(-180.0..=180.0).contains(&x) || !(-90.0..=90.0).contains(&y) {
                return Err("position out of range".to_string());
            }
            Ok((x, y))
        })
        .collect()
}

fn parse_polygon(v: &Value) -> Result<Polygon, String> {
    let rings = v
        .as_array()
        .ok_or("polygon must be an array of rings")?
        .iter()
        .map(parse_ring)
        .collect::<Result<Vec<_>, _>>()?;
    if rings.is_empty() {
        return Err("polygon needs a ring".into());
    }
    let mut min = (f64::MAX, f64::MAX);
    let mut max = (f64::MIN, f64::MIN);
    for (x, y) in &rings[0] {
        min = (min.0.min(*x), min.1.min(*y));
        max = (max.0.max(*x), max.1.max(*y));
    }
    Ok(Polygon { rings, min, max })
}

pub fn parse_geometry(v: &Value) -> Result<MultiPolygon, String> {
    let coords = v.get("coordinates").ok_or("missing coordinates")?;
    match v.get("type").and_then(Value::as_str) {
        Some("Polygon") => Ok(MultiPolygon {
            polygons: vec![parse_polygon(coords)?],
        }),
        Some("MultiPolygon") => {
            let polygons = coords
                .as_array()
                .ok_or("coordinates must be an array")?
                .iter()
                .map(parse_polygon)
                .collect::<Result<Vec<_>, _>>()?;
            if polygons.is_empty() {
                return Err("empty MultiPolygon".into());
            }
            Ok(MultiPolygon { polygons })
        }
        _ => Err("geometry must be a Polygon or MultiPolygon".into()),
    }
}
