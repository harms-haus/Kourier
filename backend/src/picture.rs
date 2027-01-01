//! Judges pictures before Qt decodes them.

pub mod gif;
mod heif;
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
        _ if [b"ftypheic", b"ftypheix", b"ftypmif1"].iter().any(|b| *b == brand) => ("heic", heif::size(data)),
        _ => return None,
    };
    size.filter(|&(w, h)| is_reasonable(w, h)).map(|_| extension)
}

/// Whether Qt can open a file of the user without being busy for long. Their own files may have any size
/// and type. Of the types that Qt knows, a JPEG can be small and slow, and so can HEIC and AVIF.
pub fn opens_quickly(file: &Path) -> io::Result<bool> {
    let mut file = File::open(file)?;
    let mut data = Vec::new();
    file.by_ref().take(8).read_to_end(&mut data)?;
    let check: fn(&[u8]) -> bool = match data[..] {
        [0xff, 0xd8, ..] => |data| jpeg::size(data).is_some(),
        [_, _, _, _, b'f', b't', b'y', b'p'] => heif::is_photo,
        _ => return Ok(true),
    };
    file.take(MAX_READ).read_to_end(&mut data)?;
    Ok(check(&data))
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
        assert_eq!(extension(&heif::tests::photo(&[(16, 32)])), Some("heic"));
    }

    /// Files in which Qt finds another size than a quick look does. All are 1 by 1500.
    #[test]
    fn a_size_in_the_wrong_place_does_not_count() {
        for file in ["chunk-before-ihdr.png", "marker-zero.jpg"] {
            let path = format!("{}/../tests/qml/files/{file}", env!("CARGO_MANIFEST_DIR"));
            assert_eq!(extension(&std::fs::read(path).unwrap()), None, "{file}");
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
