use super::*;
use std::io::Cursor;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Role {
    Image,
    Thumb,
    Poster,
}

impl Role {
    fn max_long_side(self) -> u32 {
        match self {
            Role::Image => PHOTO_MAX_LONG_SIDE,
            Role::Thumb => THUMB_MAX_LONG_SIDE,
            Role::Poster => POSTER_MAX_LONG_SIDE,
        }
    }

    fn max_bytes(self) -> usize {
        match self {
            Role::Image => PHOTO_MAX_BYTES,
            Role::Thumb => THUMB_MAX_BYTES,
            Role::Poster => POSTER_MAX_BYTES,
        }
    }

    fn min_short_side(self) -> u32 {
        match self {
            Role::Thumb => 1,
            _ => PHOTO_MIN_SHORT_SIDE,
        }
    }
}

pub struct Sanitized {
    pub bytes: Vec<u8>,
    pub width: u32,
    pub height: u32,
}

const JFIF: [u8; 18] = [
    0xFF, 0xE0, 0x00, 0x10, b'J', b'F', b'I', b'F', 0, 1, 1, 0, 0, 1, 0, 1, 0, 0,
];

struct Parsed {
    width: u32,
    height: u32,
    keep: Vec<(usize, usize)>,
    orientation: Option<u16>,
}

fn bad(detail: &str) -> MediaError {
    MediaError::unsupported(detail)
}

fn be16(d: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_be_bytes(d.get(at..at + 2)?.try_into().ok()?))
}

fn exif_orientation(tiff: &[u8]) -> Option<u16> {
    let little = match tiff.get(..2)? {
        b"II" => true,
        b"MM" => false,
        _ => return None,
    };
    let u16_at = |at: usize| -> Option<u16> {
        let b: [u8; 2] = tiff.get(at..at + 2)?.try_into().ok()?;
        Some(if little {
            u16::from_le_bytes(b)
        } else {
            u16::from_be_bytes(b)
        })
    };
    let u32_at = |at: usize| -> Option<u32> {
        let b: [u8; 4] = tiff.get(at..at + 4)?.try_into().ok()?;
        Some(if little {
            u32::from_le_bytes(b)
        } else {
            u32::from_be_bytes(b)
        })
    };
    let ifd = u32_at(4)? as usize;
    let count = u16_at(ifd)? as usize;
    (0..count).find_map(|i| {
        let entry = ifd + 2 + i * 12;
        (u16_at(entry)? == 0x0112).then(|| u16_at(entry + 8))?
    })
}

fn parse(d: &[u8]) -> Result<Parsed, MediaError> {
    if d.get(..2) != Some(&[0xFF, 0xD8]) {
        return Err(bad("not a JPEG file"));
    }
    let mut i = 2;
    let mut keep = Vec::new();
    let mut sof: Option<(u32, u32, Vec<u8>)> = None;
    let mut adobe: Option<u8> = None;
    let mut orientation = None;
    let mut seen_scan = false;
    loop {
        if d.get(i) != Some(&0xFF) {
            return Err(bad("truncated or malformed JPEG stream"));
        }
        let start = i;
        while d.get(i) == Some(&0xFF) {
            i += 1;
        }
        let marker = *d.get(i).ok_or_else(|| bad("truncated JPEG stream"))?;
        i += 1;
        if marker == 0xD9 {
            break;
        }
        if marker == 0x00 || marker == 0x01 || (0xD0..=0xD8).contains(&marker) {
            return Err(bad("unexpected JPEG marker"));
        }
        let len = be16(d, i).ok_or_else(|| bad("truncated JPEG segment"))? as usize;
        if len < 2 || i + len > d.len() {
            return Err(bad("truncated JPEG segment"));
        }
        let payload = &d[i + 2..i + len];
        let end = i + len;
        match marker {
            0xE1 => {
                if let Some(tiff) = payload.strip_prefix(b"Exif\0\0") {
                    orientation = orientation.or(exif_orientation(tiff));
                }
            }
            0xEE => {
                if payload.starts_with(b"Adobe") && payload.len() >= 12 {
                    adobe = Some(payload[11]);
                }
            }
            0xE0 | 0xE2..=0xED | 0xEF | 0xFE => {}
            0xC0..=0xC2 => {
                if sof.is_some() {
                    return Err(bad("several frame headers"));
                }
                if payload.len() < 6 || payload[0] != 8 {
                    return Err(bad("only 8-bit JPEG is accepted"));
                }
                let height = u32::from(be16(payload, 1).unwrap_or(0));
                let width = u32::from(be16(payload, 3).unwrap_or(0));
                let n = payload[5] as usize;
                if width == 0 || height == 0 || !(n == 1 || n == 3) || payload.len() != 6 + 3 * n {
                    return Err(bad("only grayscale or YCbCr JPEG is accepted"));
                }
                let ids = (0..n).map(|c| payload[6 + 3 * c]).collect();
                sof = Some((width, height, ids));
                keep.push((start, end));
            }
            0xC4 | 0xDB | 0xDD => keep.push((start, end)),
            0xDA => {
                if sof.is_none() {
                    return Err(bad("scan before frame header"));
                }
                seen_scan = true;
                let mut j = end;
                while j < d.len() {
                    if d[j] != 0xFF {
                        j += 1;
                        continue;
                    }
                    match d.get(j + 1) {
                        Some(0x00 | 0xD0..=0xD7) => j += 2,
                        Some(0xFF) => j += 1,
                        _ => break,
                    }
                }
                keep.push((start, j));
                i = j;
                continue;
            }
            _ => return Err(bad("unsupported JPEG coding")),
        }
        i = end;
    }
    let (width, height, ids) = sof.ok_or_else(|| bad("no frame header"))?;
    if !seen_scan {
        return Err(bad("no image data"));
    }
    if ids.len() == 3 {
        if matches!(adobe, Some(t) if t != 1) {
            return Err(bad("RGB or YCCK JPEG is not accepted"));
        }
        if ids != [1, 2, 3] {
            return Err(bad("unsupported component layout"));
        }
    }
    Ok(Parsed {
        width,
        height,
        keep,
        orientation,
    })
}

pub fn sanitize(data: &[u8], role: Role) -> Result<Sanitized, MediaError> {
    if data.len() > role.max_bytes() {
        return Err(MediaError::too_large(format!(
            "at most {} bytes",
            role.max_bytes()
        )));
    }
    let p = parse(data)?;
    if p.orientation.is_some_and(|o| o != 1) {
        return Err(MediaError::unprocessable(
            "media_orientation_not_applied",
            "the EXIF orientation must be applied to the pixels and absent or 1",
        ));
    }
    let (long, short) = (p.width.max(p.height), p.width.min(p.height));
    if long > role.max_long_side() || short < role.min_short_side() {
        return Err(MediaError::unprocessable(
            "media_dimensions_exceeded",
            format!("{}x{} is outside the limits", p.width, p.height),
        ));
    }
    let mut out = Vec::with_capacity(data.len() + JFIF.len());
    out.extend_from_slice(&[0xFF, 0xD8]);
    out.extend_from_slice(&JFIF);
    for (a, b) in &p.keep {
        out.extend_from_slice(&data[*a..*b]);
    }
    out.extend_from_slice(&[0xFF, 0xD9]);
    let mut reader = image::ImageReader::new(Cursor::new(&out));
    reader.set_format(image::ImageFormat::Jpeg);
    let img = reader
        .decode()
        .map_err(|e| bad(&format!("undecodable JPEG: {e}")))?;
    if img.width() != p.width || img.height() != p.height {
        return Err(bad("decoded size differs from the frame header"));
    }
    Ok(Sanitized {
        bytes: out,
        width: p.width,
        height: p.height,
    })
}

pub fn same_ratio(full: &Sanitized, thumb: &Sanitized) -> bool {
    let lhs = i64::from(thumb.width) * i64::from(full.height);
    let rhs = i64::from(thumb.height) * i64::from(full.width);
    (lhs - rhs).abs() <= i64::from(full.width.max(full.height))
}

pub fn sanitize_pair(
    full: &[u8],
    thumb: &[u8],
    full_role: Role,
) -> Result<(Sanitized, Sanitized), MediaError> {
    let f = sanitize(full, full_role)?;
    let t = sanitize(thumb, Role::Thumb)?;
    if !same_ratio(&f, &t) {
        return Err(MediaError::unprocessable(
            "media_thumbnail_mismatch",
            "the thumbnail aspect ratio differs from the image",
        ));
    }
    Ok((f, t))
}
