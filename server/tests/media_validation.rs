mod common;

use common::media::*;
use sauvbusard_server::media::jpeg::{Role, sanitize, sanitize_pair};
use sauvbusard_server::media::mp4::{self, Info};

fn code_of<T>(r: Result<T, sauvbusard_server::media::MediaError>) -> &'static str {
    match r {
        Err(e) => e.code,
        Ok(_) => panic!("must be refused"),
    }
}

fn without_app0(jpeg: &[u8]) -> Vec<u8> {
    let mut out = jpeg[..2].to_vec();
    let mut i = 2;
    while jpeg[i] == 0xFF && jpeg[i + 1] == 0xE0 {
        i += 2 + u16::from_be_bytes([jpeg[i + 2], jpeg[i + 3]]) as usize;
    }
    out.extend_from_slice(&jpeg[i..]);
    out
}

fn first_segments(jpeg: &[u8]) -> Vec<u8> {
    let mut markers = Vec::new();
    let mut i = 2;
    while i + 4 <= jpeg.len() && jpeg[i] == 0xFF && jpeg[i + 1] != 0xDA {
        markers.push(jpeg[i + 1]);
        i += 2 + u16::from_be_bytes([jpeg[i + 2], jpeg[i + 3]]) as usize;
    }
    markers
}

#[test]
fn device_progressive_444_photo_is_accepted_and_rewritten_losslessly() {
    let out = sanitize(PHOTO, Role::Image).expect("accepted");
    assert_eq!((out.width, out.height), (160, 120));
    assert_eq!(&out.bytes[..4], &[0xFF, 0xD8, 0xFF, 0xE0]);
    assert_eq!(&out.bytes[6..11], b"JFIF\0");
    assert_eq!(&out.bytes[out.bytes.len() - 2..], &[0xFF, 0xD9]);
    assert!(first_segments(&out.bytes).contains(&0xC2));
    assert_eq!(without_app0(&out.bytes), without_app0(PHOTO));
}

#[test]
fn baseline_420_photo_is_accepted() {
    let out = sanitize(PHOTO_420, Role::Image).expect("accepted");
    assert_eq!((out.width, out.height), (160, 120));
    assert!(first_segments(&out.bytes).contains(&0xC0));
}

#[test]
fn thumbnails_and_posters_follow_their_own_roles() {
    assert!(sanitize(THUMB, Role::Thumb).is_ok());
    assert!(sanitize(THUMB_420, Role::Thumb).is_ok());
    assert!(sanitize(PHOTO, Role::Poster).is_ok());
}

#[test]
fn every_metadata_segment_and_trailing_byte_is_removed() {
    let mut dirty = insert_after_soi(PHOTO, &exif(1, b"SECRET-GPS"));
    for seg in [
        segment(0xE1, b"http://ns.adobe.com/xap/1.0/\0SECRET-XMP"),
        segment(0xE2, b"ICC_PROFILE\0SECRET-ICC"),
        segment(0xE2, b"MPF\0SECRET-MPF"),
        segment(0xED, b"Photoshop 3.0\0SECRET-IPTC"),
        segment(0xFE, b"SECRET-COMMENT"),
        segment(
            0xE0,
            b"JFIF\0\x01\x02\x00\x00\x01\x00\x01\x02\x02SECRET-THUMB",
        ),
    ] {
        dirty = insert_after_soi(&dirty, &seg);
    }
    dirty.extend_from_slice(b"SECRET-TRAILER\xFF\xD8\xFF\xE1second image");
    for marker in [
        &b"SECRET-GPS"[..],
        b"SECRET-XMP",
        b"SECRET-ICC",
        b"SECRET-MPF",
        b"SECRET-IPTC",
        b"SECRET-COMMENT",
        b"SECRET-THUMB",
        b"SECRET-TRAILER",
    ] {
        assert!(contains(&dirty, marker));
    }
    let out = sanitize(&dirty, Role::Image).expect("accepted");
    for marker in [
        &b"SECRET"[..],
        b"Exif",
        b"ICC_PROFILE",
        b"Photoshop",
        b"second image",
    ] {
        assert!(!contains(&out.bytes, marker), "{marker:?}");
    }
    assert_eq!(out.bytes, sanitize(PHOTO, Role::Image).unwrap().bytes);
    let markers = first_segments(&out.bytes);
    assert_eq!(markers.iter().filter(|m| **m == 0xE0).count(), 1);
    assert!(
        !markers
            .iter()
            .any(|m| (0xE1..=0xEF).contains(m) || *m == 0xFE)
    );
}

#[test]
fn exif_orientation_other_than_one_is_refused_in_both_byte_orders() {
    assert_eq!(
        code_of(sanitize(&with_orientation(PHOTO, 6), Role::Image)),
        "media_orientation_not_applied"
    );
    assert!(sanitize(&with_orientation(PHOTO, 1), Role::Image).is_ok());
    let mut p = b"Exif\0\0II\x2a\0\x08\0\0\0".to_vec();
    p.extend_from_slice(&1u16.to_le_bytes());
    p.extend_from_slice(&0x0112u16.to_le_bytes());
    p.extend_from_slice(&3u16.to_le_bytes());
    p.extend_from_slice(&1u32.to_le_bytes());
    p.extend_from_slice(&8u16.to_le_bytes());
    p.extend_from_slice(&[0, 0]);
    let little = insert_after_soi(PHOTO, &segment(0xE1, &p));
    assert_eq!(
        code_of(sanitize(&little, Role::Image)),
        "media_orientation_not_applied"
    );
}

#[test]
fn dimensions_are_checked_per_role() {
    assert!(sanitize(&gray(2048, 64), Role::Image).is_ok());
    assert!(sanitize(&gray(64, 2048), Role::Image).is_ok());
    for (w, h) in [(2049, 64), (64, 2049), (100, 63), (63, 100)] {
        assert_eq!(
            code_of(sanitize(&gray(w, h), Role::Image)),
            "media_dimensions_exceeded",
            "{w}x{h}"
        );
    }
    assert!(sanitize(&gray(400, 20), Role::Thumb).is_ok());
    assert_eq!(
        code_of(sanitize(&gray(401, 20), Role::Thumb)),
        "media_dimensions_exceeded"
    );
    assert!(sanitize(&gray(1280, 64), Role::Poster).is_ok());
    assert_eq!(
        code_of(sanitize(&gray(1281, 64), Role::Poster)),
        "media_dimensions_exceeded"
    );
}

#[test]
fn byte_limits_are_checked_per_role() {
    let junk = |n: usize| {
        let mut v = vec![0xFF, 0xD8];
        v.resize(n, 0);
        v
    };
    for (role, limit) in [
        (Role::Image, 1_572_864),
        (Role::Thumb, 102_400),
        (Role::Poster, 307_200),
    ] {
        assert_eq!(code_of(sanitize(&junk(limit + 1), role)), "media_too_large");
        assert_eq!(
            code_of(sanitize(&junk(limit), role)),
            "media_unsupported_format"
        );
    }
}

#[test]
fn other_codings_and_broken_files_are_refused() {
    let sof = [0xFF, 0xC2, 0x00, 0x11, 0x08];
    let cases: Vec<(&str, Vec<u8>)> = vec![
        ("empty", Vec::new()),
        ("png", b"\x89PNG\r\n\x1a\n0000000000".to_vec()),
        ("heic", b"\0\0\0\x18ftypheic\0\0\0\0mif1heic".to_vec()),
        ("avif", b"\0\0\0\x1cftypavif\0\0\0\0mif1avif".to_vec()),
        ("webp", b"RIFF\x10\0\0\0WEBPVP8 ".to_vec()),
        ("pdf", b"%PDF-1.4\n%%EOF\n".to_vec()),
        ("truncated", PHOTO[..PHOTO.len() / 2].to_vec()),
        ("no eoi", PHOTO[..PHOTO.len() - 2].to_vec()),
        ("arithmetic", patch(PHOTO, &sof[..2], 1, 0xC9)),
        ("lossless", patch(PHOTO, &sof[..2], 1, 0xC3)),
        ("hierarchical", patch(PHOTO, &sof[..2], 1, 0xC5)),
        ("12 bit", patch(PHOTO, &sof, 4, 12)),
        ("four components", patch(PHOTO, &sof, 9, 4)),
        (
            "adobe rgb",
            insert_after_soi(PHOTO, &segment(0xEE, b"Adobe\0\x64\0\0\0\0\0")),
        ),
        (
            "adobe ycck",
            insert_after_soi(PHOTO, &segment(0xEE, b"Adobe\0\x64\0\0\0\0\x02")),
        ),
        ("component ids", patch(PHOTO, &sof, 10, b'R')),
    ];
    for (name, data) in cases {
        assert_eq!(
            code_of(sanitize(&data, Role::Image)),
            "media_unsupported_format",
            "{name}"
        );
    }
    let ok_adobe = insert_after_soi(PHOTO, &segment(0xEE, b"Adobe\0\x64\0\0\0\0\x01"));
    assert!(sanitize(&ok_adobe, Role::Image).is_ok());
}

#[test]
fn truncated_prefixes_never_panic() {
    for cut in (0..PHOTO.len()).step_by(5) {
        let _ = sanitize(&PHOTO[..cut], Role::Image);
    }
    for cut in (0..CLIP.len()).step_by(97) {
        let _ = mp4::process(&CLIP[..cut]);
    }
}

#[test]
fn thumbnail_must_keep_the_aspect_ratio() {
    assert!(sanitize_pair(PHOTO, THUMB, Role::Image).is_ok());
    let square = gray(40, 40);
    assert_eq!(
        code_of(sanitize_pair(PHOTO, &square, Role::Image)),
        "media_thumbnail_mismatch"
    );
    assert_eq!(
        code_of(sanitize_pair(PHOTO, &gray(401, 300), Role::Image)),
        "media_dimensions_exceeded"
    );
}

fn boxes(d: &[u8]) -> Vec<([u8; 4], usize, usize)> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < d.len() {
        let size = u32::from_be_bytes(d[i..i + 4].try_into().unwrap()) as usize;
        out.push((d[i + 4..i + 8].try_into().unwrap(), i, size));
        i += size;
    }
    out
}

fn chunk_offsets(d: &[u8]) -> Vec<u64> {
    if let Some(at) = d.windows(4).position(|w| w == b"stco") {
        let n = u32::from_be_bytes(d[at + 8..at + 12].try_into().unwrap()) as usize;
        (0..n)
            .map(|i| {
                u64::from(u32::from_be_bytes(
                    d[at + 12 + 4 * i..at + 16 + 4 * i].try_into().unwrap(),
                ))
            })
            .collect()
    } else {
        let at = d.windows(4).position(|w| w == b"co64").expect("co64");
        let n = u32::from_be_bytes(d[at + 8..at + 12].try_into().unwrap()) as usize;
        (0..n)
            .map(|i| u64::from_be_bytes(d[at + 12 + 8 * i..at + 20 + 8 * i].try_into().unwrap()))
            .collect()
    }
}

fn info(spec: &Mp4) -> Info {
    mp4::process(&spec.build()).expect("accepted").info
}

fn refused(spec: &Mp4) -> &'static str {
    code_of(mp4::process(&spec.build()))
}

#[test]
fn real_encoder_output_is_rewritten_without_metadata() {
    assert!(contains(CLIP, b"SECRET-TITLE"));
    assert!(contains(CLIP, b"Lavf"));
    assert!(contains(CLIP, b"elst"));
    let out = mp4::process(CLIP).expect("accepted");
    assert_eq!(out.info.width, 320);
    assert_eq!(out.info.height, 240);
    assert_eq!(out.info.rotation, 0);
    assert_eq!(out.info.duration_ms, 2000);
    assert!((out.info.frame_rate - 15.0).abs() < 0.01);
    assert!(out.info.codec.starts_with("avc1.4d"));
    let header_len = out.bytes.windows(4).position(|w| w == b"mdat").unwrap();
    for gone in [&b"SECRET-TITLE"[..], b"Lavf"] {
        assert!(!contains(&out.bytes, gone), "{gone:?}");
    }
    for gone in [&b"udta"[..], b"edts", b"elst", b"free", b"meta", b"skip"] {
        assert!(!contains(&out.bytes[..header_len], gone), "{gone:?}");
    }
    let kinds: Vec<[u8; 4]> = boxes(&out.bytes).into_iter().map(|b| b.0).collect();
    assert_eq!(kinds, vec![*b"ftyp", *b"moov", *b"mdat"]);
    assert_eq!(&out.bytes[8..12], b"isom");
    let mvhd = out.bytes.windows(4).position(|w| w == b"mvhd").unwrap();
    assert_eq!(&out.bytes[mvhd + 8..mvhd + 16], &[0; 8]);
    let old_mdat = CLIP.windows(4).position(|w| w == b"mdat").unwrap() + 4;
    let new_mdat = out.bytes.windows(4).position(|w| w == b"mdat").unwrap() + 4;
    assert_eq!(CLIP[old_mdat..], out.bytes[new_mdat..]);
    let first = chunk_offsets(&out.bytes)[0] as usize;
    let old_first = chunk_offsets(CLIP)[0] as usize;
    assert_eq!(first, new_mdat);
    assert_eq!(old_first, old_mdat);
    assert_eq!(mp4::process(&out.bytes).unwrap().bytes, out.bytes);
}

#[test]
fn synthetic_baseline_is_accepted() {
    let i = info(&Mp4::new());
    assert_eq!((i.width, i.height, i.rotation), (640, 360, 0));
    assert_eq!(i.duration_ms, 2000);
    assert!((i.frame_rate - 15.0).abs() < 0.01);
    assert_eq!(i.codec, "avc1.4d001f");
}

#[test]
fn chunk_offsets_follow_their_mdat_whatever_the_layout() {
    for spec in [
        Mp4 {
            moov_last: true,
            ..Mp4::new()
        },
        Mp4 {
            chunks: 3,
            ..Mp4::new()
        },
        Mp4 {
            chunks: 3,
            moov_last: true,
            ..Mp4::new()
        },
        Mp4 {
            chunks: 2,
            co64: true,
            moov_last: true,
            ..Mp4::new()
        },
        Mp4 {
            uuid: true,
            edts: true,
            udta: true,
            chunks: 5,
            ..Mp4::new()
        },
    ] {
        let src = spec.build();
        let out = mp4::process(&src).expect("accepted").bytes;
        let per = spec.samples() as usize / spec.chunks * spec.sample_size as usize;
        let offsets = chunk_offsets(&out);
        assert_eq!(offsets.len(), spec.chunks);
        for (c, off) in offsets.iter().enumerate() {
            let got = &out[*off as usize..*off as usize + per];
            let want: Vec<u8> = (0..per).map(|i| ((c * 7 + i) % 251) as u8).collect();
            assert_eq!(got, want.as_slice(), "chunk {c}");
        }
        let kinds: Vec<[u8; 4]> = boxes(&out).into_iter().map(|b| b.0).collect();
        assert_eq!(&kinds[..2], &[*b"ftyp", *b"moov"]);
        for gone in [
            &b"SECRET-UUID"[..],
            b"SECRET-UDTA",
            b"elst",
            b"udta",
            b"uuid",
            b"free",
        ] {
            assert!(!contains(&out, gone));
        }
    }
}

#[test]
fn rotation_matrices_are_reported_and_swap_the_display_size() {
    for (deg, w, h) in [
        (0, 640, 360),
        (90, 360, 640),
        (180, 640, 360),
        (270, 360, 640),
    ] {
        let i = info(&Mp4::new().rotated(deg));
        assert_eq!((i.rotation, i.width, i.height), (deg, w, h));
    }
    let mut mirrored = Mp4::new();
    mirrored.matrix = [-0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x4000_0000];
    assert_eq!(refused(&mirrored), "media_unsupported_format");
    let mut skew = Mp4::new();
    skew.matrix = [0x10000, 0x8000, 0, 0, 0x10000, 0, 0, 0, 0x4000_0000];
    assert_eq!(refused(&skew), "media_unsupported_format");
}

#[test]
fn extra_tracks_are_refused() {
    assert_eq!(
        refused(&Mp4 {
            audio: true,
            ..Mp4::new()
        }),
        "video_extra_tracks"
    );
    assert_eq!(
        refused(&Mp4 {
            second_video: true,
            ..Mp4::new()
        }),
        "video_extra_tracks"
    );
}

#[test]
fn unsupported_codecs_are_refused() {
    let cases = [
        (
            "hevc",
            Mp4 {
                sample_entry: *b"hvc1",
                ..Mp4::new()
            },
        ),
        (
            "av1",
            Mp4 {
                sample_entry: *b"av01",
                ..Mp4::new()
            },
        ),
        (
            "high 10",
            Mp4 {
                profile: 110,
                bit_depth: 10,
                ..Mp4::new()
            },
        ),
        (
            "high 10 flagged 8",
            Mp4 {
                profile: 110,
                ..Mp4::new()
            },
        ),
        (
            "high 4:2:2",
            Mp4 {
                profile: 100,
                chroma: 2,
                ..Mp4::new()
            },
        ),
        (
            "high 4:4:4",
            Mp4 {
                profile: 100,
                chroma: 3,
                ..Mp4::new()
            },
        ),
        (
            "high 10 bit",
            Mp4 {
                profile: 100,
                bit_depth: 10,
                ..Mp4::new()
            },
        ),
        (
            "extended",
            Mp4 {
                profile: 88,
                ..Mp4::new()
            },
        ),
        (
            "level 5.1",
            Mp4 {
                level: 51,
                ..Mp4::new()
            },
        ),
        (
            "pq hdr",
            Mp4 {
                hdr_transfer: Some(16),
                ..Mp4::new()
            },
        ),
        (
            "hlg hdr",
            Mp4 {
                hdr_transfer: Some(18),
                ..Mp4::new()
            },
        ),
    ];
    for (name, spec) in cases {
        assert_eq!(refused(&spec), "video_codec_unsupported", "{name}");
    }
    assert!(
        mp4::process(
            &Mp4 {
                profile: 100,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
    assert!(
        mp4::process(
            &Mp4 {
                profile: 66,
                level: 42,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
    assert!(
        mp4::process(
            &Mp4 {
                hdr_transfer: Some(1),
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
}

#[test]
fn definition_is_bounded_to_a_1920_by_1080_frame_in_either_orientation() {
    for (w, h) in [(1920, 1080), (1080, 1920), (1280, 720)] {
        assert!(
            mp4::process(
                &Mp4 {
                    width: w,
                    height: h,
                    ..Mp4::new()
                }
                .build()
            )
            .is_ok(),
            "{w}x{h}"
        );
    }
    for (w, h) in [
        (2560, 1440),
        (1921, 1080),
        (1081, 1920),
        (3840, 2160),
        (1100, 1100),
    ] {
        assert_eq!(
            refused(&Mp4 {
                width: w,
                height: h,
                ..Mp4::new()
            }),
            "media_dimensions_exceeded",
            "{w}x{h}"
        );
    }
}

#[test]
fn duration_frame_rate_and_bitrate_are_bounded() {
    assert_eq!(
        refused(&Mp4 {
            duration_ms: 31_000,
            ..Mp4::new()
        }),
        "video_too_long"
    );
    assert!(
        mp4::process(
            &Mp4 {
                duration_ms: 30_500,
                fps: 10,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
    assert_eq!(
        refused(&Mp4 {
            duration_ms: 30_501,
            fps: 10,
            ..Mp4::new()
        }),
        "video_too_long"
    );
    assert_eq!(
        refused(&Mp4 {
            duration_ms: 500,
            ..Mp4::new()
        }),
        "video_too_short"
    );
    assert!(
        mp4::process(
            &Mp4 {
                duration_ms: 1000,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
    assert!(
        mp4::process(
            &Mp4 {
                fps: 30,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
    assert_eq!(
        refused(&Mp4 {
            fps: 60,
            ..Mp4::new()
        }),
        "video_frame_rate_exceeded"
    );
    assert_eq!(
        refused(&Mp4 {
            duration_ms: 1000,
            fps: 10,
            sample_size: 60_000,
            ..Mp4::new()
        }),
        "video_bitrate_exceeded"
    );
    assert!(
        mp4::process(
            &Mp4 {
                duration_ms: 1000,
                fps: 10,
                sample_size: 45_000,
                ..Mp4::new()
            }
            .build()
        )
        .is_ok()
    );
}

#[test]
fn structural_problems_are_refused() {
    assert_eq!(
        refused(&Mp4 {
            fragmented: true,
            ..Mp4::new()
        }),
        "media_unsupported_format"
    );
    let good = Mp4::new().build();
    assert_eq!(
        code_of(mp4::process(b"not an mp4 file at all")),
        "media_unsupported_format"
    );
    assert_eq!(
        code_of(mp4::process(&good[..good.len() - 100])),
        "media_unsupported_format"
    );
    assert_eq!(code_of(mp4::process(&[])), "media_unsupported_format");
    let mut outside = good.clone();
    let at = outside.windows(4).position(|w| w == b"stco").unwrap();
    outside[at + 12..at + 16].copy_from_slice(&0x00FF_FFFFu32.to_be_bytes());
    assert_eq!(code_of(mp4::process(&outside)), "media_unsupported_format");
    let mut no_ftyp = good.clone();
    no_ftyp[4..8].copy_from_slice(b"wide");
    assert_eq!(code_of(mp4::process(&no_ftyp)), "media_unsupported_format");
    let mut huge = good.clone();
    huge.extend_from_slice(&[0; 16 * 1024 * 1024]);
    assert_eq!(code_of(mp4::process(&huge)), "media_too_large");
}
