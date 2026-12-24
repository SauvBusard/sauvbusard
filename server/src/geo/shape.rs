use i_overlay::core::fill_rule::FillRule;
use i_overlay::core::overlay_rule::OverlayRule;
use i_overlay::float::single::SingleFloatOverlay;
use serde_json::{Value, json};

pub type Pt = [f64; 2];
pub type Poly = Vec<Vec<Pt>>;

pub fn polygons_of(geometry: &Value) -> Vec<Poly> {
    let rings = |v: &Value| -> Poly {
        v.as_array()
            .into_iter()
            .flatten()
            .map(|r| {
                let mut ring: Vec<Pt> = r
                    .as_array()
                    .into_iter()
                    .flatten()
                    .filter_map(|p| Some([p.get(0)?.as_f64()?, p.get(1)?.as_f64()?]))
                    .collect();
                if ring.len() > 1 && ring.first() == ring.last() {
                    ring.pop();
                }
                ring
            })
            .filter(|r| r.len() >= 3)
            .collect()
    };
    let coords = &geometry["coordinates"];
    let list = match geometry["type"].as_str() {
        Some("Polygon") => vec![rings(coords)],
        Some("MultiPolygon") => coords.as_array().into_iter().flatten().map(rings).collect(),
        _ => Vec::new(),
    };
    list.into_iter().filter(|p| !p.is_empty()).collect()
}

fn close(ring: &[Pt]) -> Vec<Value> {
    let mut out: Vec<Value> = ring
        .iter()
        .map(|p| json!([super::round5(p[0]), super::round5(p[1])]))
        .collect();
    if let Some(first) = out.first().cloned() {
        out.push(first);
    }
    out
}

pub fn geometry_of(polys: &[Poly]) -> Value {
    let coords: Vec<Value> = polys
        .iter()
        .map(|p| Value::Array(p.iter().map(|r| Value::Array(close(r))).collect()))
        .collect();
    if coords.len() == 1 {
        json!({ "type": "Polygon", "coordinates": coords[0] })
    } else {
        json!({ "type": "MultiPolygon", "coordinates": coords })
    }
}

pub fn union(parts: &[Vec<Poly>]) -> Vec<Poly> {
    let mut acc: Vec<Poly> = Vec::new();
    for poly in parts.iter().flatten() {
        if acc.is_empty() {
            acc = vec![poly.clone()];
            continue;
        }
        acc = acc.overlay(&vec![poly.clone()], OverlayRule::Union, FillRule::EvenOdd);
    }
    acc
}

pub fn intersection(a: &[Poly], b: &[Poly]) -> Vec<Poly> {
    if a.is_empty() || b.is_empty() {
        return Vec::new();
    }
    a.to_vec()
        .overlay(&b.to_vec(), OverlayRule::Intersect, FillRule::EvenOdd)
}

fn ring_area_m2(ring: &[Pt]) -> f64 {
    if ring.len() < 3 {
        return 0.0;
    }
    let r = 6_371_008.8_f64;
    let lat0 = ring.iter().map(|p| p[1]).sum::<f64>() / ring.len() as f64;
    let kx = r * lat0.to_radians().cos() * std::f64::consts::PI / 180.0;
    let ky = r * std::f64::consts::PI / 180.0;
    let mut sum = 0.0;
    for i in 0..ring.len() {
        let a = ring[i];
        let b = ring[(i + 1) % ring.len()];
        sum += (a[0] * kx) * (b[1] * ky) - (b[0] * kx) * (a[1] * ky);
    }
    sum.abs() / 2.0
}

pub fn area_km2(polys: &[Poly]) -> f64 {
    let m2: f64 = polys
        .iter()
        .map(|p| {
            let mut rings = p.iter();
            let outer = rings.next().map_or(0.0, |r| ring_area_m2(r));
            outer - rings.map(|r| ring_area_m2(r)).sum::<f64>()
        })
        .sum();
    m2.max(0.0) / 1_000_000.0
}

#[cfg(test)]
mod tests {
    use super::*;

    fn square(x: f64, y: f64, s: f64) -> Poly {
        vec![vec![[x, y], [x + s, y], [x + s, y + s], [x, y + s]]]
    }

    #[test]
    fn union_of_adjacent_squares_is_one_polygon() {
        let u = union(&[vec![square(0.0, 48.0, 0.1)], vec![square(0.1, 48.0, 0.1)]]);
        assert_eq!(u.len(), 1);
        assert_eq!(u[0].len(), 1);
    }

    #[test]
    fn union_of_overlapping_squares_counts_the_overlap_once() {
        let a = square(0.0, 48.0, 0.1);
        let b = square(0.05, 48.0, 0.1);
        let u = union(&[vec![a.clone()], vec![b.clone()]]);
        let sum = area_km2(&[a]) + area_km2(&[b]);
        let both = area_km2(&u);
        assert!(both < sum * 0.8, "{both} {sum}");
        assert!(both > sum * 0.7, "{both} {sum}");
    }

    #[test]
    fn disjoint_squares_stay_separate_and_intersection_is_empty() {
        let a = vec![square(0.0, 48.0, 0.1)];
        let b = vec![square(1.0, 48.0, 0.1)];
        assert_eq!(union(&[a.clone(), b.clone()]).len(), 2);
        assert!(intersection(&a, &b).is_empty());
    }

    #[test]
    fn a_tenth_of_a_degree_square_near_nancy_is_about_7_3_by_11_1_km() {
        let a = area_km2(&[square(6.0, 48.7, 0.1)]);
        assert!((a - 81.5).abs() < 1.0, "{a}");
    }

    #[test]
    fn geometry_round_trip_closes_rings() {
        let g = geometry_of(&[square(0.0, 48.0, 0.1)]);
        assert_eq!(g["type"], "Polygon");
        assert_eq!(g["coordinates"][0].as_array().unwrap().len(), 5);
        assert_eq!(polygons_of(&g).len(), 1);
    }
}
