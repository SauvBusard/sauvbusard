pub fn round5(v: f64) -> f64 {
    (v * 100_000.0).round() / 100_000.0
}

pub fn blur(lat: f64, lon: f64, grid_m: f64) -> (f64, f64) {
    let dlat = grid_m / 111_320.0;
    let clat = ((lat / dlat).floor() + 0.5) * dlat;
    let dlon = dlat / clat.to_radians().cos();
    let clon = ((lon / dlon).floor() + 0.5) * dlon;
    (round5(clat), round5(clon))
}
