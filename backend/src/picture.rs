//! Judges pictures before Qt decodes them.

pub mod gif;
mod jpeg;

use std::fs::File;
use std::io::{self, Read};
use std::path::Path;

/// Refuses files that Qt could need a lot of memory for. Qt reads the size by itself and may
/// disagree with us, so the QML has its own protection in `SafeImage.qml`.
const MAX_RATIO: u32 = 20;
const MAX_PIXELS: u64 = 64_000_000;
/// No file to send is larger.
const MAX_READ: u64 = 100 << 20;

/// The extension for a picture that Qt can show without using too much memory. The type a
/// sender claims does not count.
pub fn extension(data: &[u8]) -> Option<&'static str> {
    let brand = data.get(4..12).unwrap_or_default();
    let (extension, size) = match data {
        [0x89, b'P', b'N', b'G', ..] => ("png", png_size(data)),
        [0xff, 0xd8, 0xff, ..] => ("jpg", jpeg::size(data)),
        [b'G', b'I', b'F', b'8', ..] => ("gif", gif::size(data)),
        [b'R', b'I', b'F', b'F', _, _, _, _, b'W', b'E', b'B', b'P', ..] => ("webp", webp(data)),
        _ if [b"ftypheic", b"ftypheix", b"ftypmif1"].iter().any(|b| *b == brand) => ("heic", heif(data)),
        _ => return None,
    };
    size.filter(|&(w, h)| is_reasonable(w, h)).map(|_| extension)
}

/// Whether Qt can open a file of the user without being busy for long. Their own files may have any size
/// and type. Of the types that Qt knows, only a JPEG can be small and slow.
pub fn opens_quickly(file: &Path) -> io::Result<bool> {
    let mut file = File::open(file)?;
    let mut data = Vec::new();
    file.by_ref().take(2).read_to_end(&mut data)?;
    if data != [0xff, 0xd8] {
        return Ok(true);
    }
    file.take(MAX_READ).read_to_end(&mut data)?;
    Ok(jpeg::size(&data).is_some())
}

fn is_reasonable(width: u32, height: u32) -> bool {
    let (short, long) = (width.min(height), width.max(height));
    short > 0 && long / short <= MAX_RATIO && u64::from(width) * u64::from(height) <= MAX_PIXELS
}

fn be32(data: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(data.get(at..at + 4)?.try_into().ok()?))
}

fn be16(data: &[u8], at: usize) -> Option<u32> {
    Some(u16::from_be_bytes(data.get(at..at + 2)?.try_into().ok()?).into())
}

fn le(data: &[u8], at: usize, len: usize) -> Option<u32> {
    Some(data.get(at..at + len)?.iter().rev().fold(0, |n, &b| n << 8 | u32::from(b)))
}

/// The size chunk has to come first, as the format demands.
fn png_size(data: &[u8]) -> Option<(u32, u32)> {
    let starts_well = data.starts_with(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR");
    starts_well.then_some((be32(data, 16)?, be32(data, 20)?))
}

fn webp(data: &[u8]) -> Option<(u32, u32)> {
    match data.get(12..16)? {
        b"VP8 " => Some((le(data, 26, 2)? & 0x3fff, le(data, 28, 2)? & 0x3fff)),
        b"VP8L" => {
            let bits = le(data, 21, 4)?;
            Some(((bits & 0x3fff) + 1, (bits >> 14 & 0x3fff) + 1))
        }
        b"VP8X" => Some((le(data, 24, 3)? + 1, le(data, 27, 3)? + 1)),
        _ => None,
    }
}

/// The `meta` box lists a size for each image and tile. The first unreasonable one counts.
///
/// Refuses AVIF, whatever it calls itself. Its decoder makes room for the size in the AV1 data,
/// which can be far more than the size listed here, and does so before Qt's limit applies.
fn heif(data: &[u8]) -> Option<(u32, u32)> {
    let (mut rest, mut meta) = (data, None);
    while !rest.is_empty() {
        let (kind, body, next) = heif_box(rest)?;
        if kind == b"moov" || kind == b"mini" {
            return None; // An image sequence or a short header, which can hold AV1 outside `meta`.
        }
        if kind == b"meta" && meta.replace(body).is_some() {
            return None; // Which one a decoder takes is anyone's guess.
        }
        rest = next;
    }
    let meta = meta?;
    if meta.windows(4).any(|w| w == b"av01") {
        return None;
    }
    let found = meta.windows(4).enumerate().filter(|(_, w)| w == b"ispe");
    let mut sizes = found.filter_map(|(at, _)| Some((be32(meta, at + 8)?, be32(meta, at + 12)?)));
    let first = sizes.next()?;
    Some([first].into_iter().chain(sizes).find(|&(w, h)| !is_reasonable(w, h)).unwrap_or(first))
}

/// The kind and content of the first box, and what follows it.
fn heif_box(data: &[u8]) -> Option<(&[u8], &[u8], &[u8])> {
    let kind = data.get(4..8)?;
    let (head, len) = match be32(data, 0)? {
        0 => (8, data.len()), // Up to the end
        1 => (16, usize::try_from(u64::from(be32(data, 8)?) << 32 | u64::from(be32(data, 12)?)).ok()?),
        len => (8, len as usize),
    };
    Some((kind, data.get(head..len)?, &data[len..]))
}

/// The start of a PNG file.
#[cfg(test)]
pub fn png(width: u32, height: u32) -> Vec<u8> {
    [b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR".as_slice(), &width.to_be_bytes(), &height.to_be_bytes()].concat()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn knows_each_format() {
        let jpeg = b"\xff\xd8\xff\xe0\0\x04ab\xff\xc4\0\x03x\xff\xc2\0\x11\x08\0\x10\0\x20rest";
        assert_eq!(super::jpeg::size(jpeg), Some((32, 16)));
        assert_eq!(extension(jpeg), Some("jpg"));
        assert_eq!(extension(b"GIF89a\x10\0\x20\0"), Some("gif"));
        assert_eq!(extension(&png(10, 10)), Some("png"));
        let webp = |kind: &[u8], rest: &[u8]| [b"RIFF\0\0\0\0WEBP", kind, b"\0\0\0\0", rest].concat();
        assert_eq!(super::webp(&webp(b"VP8X", b"\0\0\0\0\x0f\0\0\x1f\0\0")), Some((16, 32)));
        assert_eq!(super::webp(&webp(b"VP8L", b"\x2f\x0f\xc0\x07\0")), Some((16, 32)));
        assert_eq!(super::webp(&webp(b"VP8 ", b"\0\0\0\x9d\x01\x2a\x10\0\x20\0")), Some((16, 32)));
        let ispe = |w: u8, h: u8| [b"ispe\0\0\0\0\0\0\0".as_slice(), &[w], b"\0\0\0", &[h]].concat();
        let heic = |sizes: &[Vec<u8>]| heif_file(&[(b"meta", sizes.concat())]);
        assert_eq!(extension(&heic(&[ispe(16, 32)])), Some("heic"));
        assert_eq!(extension(&heic(&[ispe(16, 32), ispe(1, 200)])), None);
    }

    fn heif_file(boxes: &[(&[u8; 4], Vec<u8>)]) -> Vec<u8> {
        let mut file = b"\0\0\0\x10ftypheic\0\0\0\0".to_vec();
        for (kind, body) in boxes {
            file.extend((body.len() as u32 + 8).to_be_bytes());
            file.extend(*kind);
            file.extend(body);
        }
        file
    }

    /// Files in which Qt finds another size than a quick look does. All are 1 by 1500.
    #[test]
    fn a_size_in_the_wrong_place_does_not_count() {
        for file in ["chunk-before-ihdr.png", "marker-zero.jpg"] {
            let path = format!("{}/../tests/qml/files/{file}", env!("CARGO_MANIFEST_DIR"));
            assert_eq!(extension(&std::fs::read(path).unwrap()), None, "{file}");
        }
        let ispe = |w: u32, h: u32| [b"ispe\0\0\0\0".as_slice(), &w.to_be_bytes(), &h.to_be_bytes()].concat();
        let padded = [ispe(100, 100), vec![0; 1 << 20]].concat();
        assert_eq!(extension(&heif_file(&[(b"free", padded), (b"meta", ispe(1, 1500))])), None);
        assert_eq!(extension(&heif_file(&[(b"free", ispe(100, 100))])), None);
        let twice = [(b"meta", ispe(100, 100)), (b"meta", ispe(100, 100))];
        assert_eq!(extension(&heif_file(&twice)), None);
        let whole = heif_file(&[(b"meta", ispe(100, 100))]);
        assert_eq!(extension(&whole), Some("heic"));
        assert_eq!(extension(&whole[..whole.len() - 1]), None);
    }

    /// Their decoder makes room for the real picture, whatever size the file claims. This one
    /// claims 100 by 100 pixels and has 16000 by 16000.
    #[test]
    fn refuses_avif_under_any_name() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../tests/qml/files/tiles.avif");
        let mut file = std::fs::read(path).unwrap();
        for brand in [b"avif", b"avis", b"mif1", b"heic"] {
            file[8..12].copy_from_slice(brand);
            assert_eq!(extension(&file), None, "{}", brand.escape_ascii());
        }
        let ispe = b"ispe\0\0\0\0\0\0\0\x10\0\0\0\x10".to_vec();
        for sequence in [b"moov", b"mini"] {
            assert_eq!(extension(&heif_file(&[(b"meta", ispe.clone()), (sequence, vec![])])), None);
        }
    }

    #[test]
    fn slow_files_of_the_user_are_found_by_their_content() {
        let path = std::env::temp_dir().join(format!("kourier-slow-{}.png", std::process::id()));
        for (data, quick) in [
            (jpeg::tests::jpeg(8000, 8000, 21), false),
            (jpeg::tests::jpeg(12_000, 9000, 10), true),
            (png(60_000, 60_000), true),
            (vec![], true),
        ] {
            std::fs::write(&path, data).unwrap();
            assert_eq!(opens_quickly(&path).unwrap(), quick);
        }
        std::fs::remove_file(&path).unwrap();
        assert!(opens_quickly(&path).is_err());
    }

    #[test]
    fn refuses_what_is_no_picture_or_would_fill_the_memory() {
        for bad in [jpeg::tests::jpeg(8000, 8000, 21), png(1, 1500), png(1500, 1), png(0, 5), png(60_000, 60_000), vec![], b"<svg>".to_vec()] {
            assert_eq!(extension(&bad), None);
        }
        assert_eq!(extension(&png(1080, 20_000)), Some("png"), "a long screenshot is fine");
    }

    #[test]
    fn cut_off_files_do_not_panic() {
        for whole in [png(9, 9), b"\xff\xd8\xff\xe0\0\0\xff\xc0\0\x11\x08\0\x10\0\x20".to_vec(), b"RIFF\0\0\0\0WEBPVP8X\0\0".to_vec(), b"\0\0\0\x18ftypheicispe\0\0".to_vec()] {
            for end in 0..=whole.len() {
                extension(&whole[..end]);
            }
        }
    }
}
