//! Checks a JPEG before Qt decodes it.
//!
//! A progressive JPEG comes in several scans. Each makes the decoder go over the whole picture again,
//! also when it holds no data. So a few hundred kilobytes can keep it busy for minutes.

use super::be16;

/// Most pixels to go over in all scans together. The largest picture we take can have 20 scans, and a
/// smaller one more. libjpeg makes 10, or 18 with four colors. This takes Qt a few seconds at worst.
const MAX_SCANNED: u64 = 20 * super::MAX_PIXELS;
/// Even a tiny picture takes some time for each scan.
const LEAST_PIXELS: u64 = 1_000_000;

/// The size of the picture, when it does not have too many scans for that.
pub fn size(data: &[u8]) -> Option<(u32, u32)> {
    let (width, height, rest) = frame(data)?;
    let pixels = u64::from(width) * u64::from(height);
    has_at_most(MAX_SCANNED / pixels.max(LEAST_PIXELS), rest).then_some((width, height))
}

/// Walks the segments up to the frame header. Returns the size and what follows the marker. Decoders
/// skip what does not belong there, so anything odd ends the search.
fn frame(data: &[u8]) -> Option<(u32, u32, &[u8])> {
    let mut at = 2;
    loop {
        if *data.get(at)? != 0xff {
            return None;
        }
        match *data.get(at + 1)? {
            0xff => at += 1, // Padding
            // Not those with arithmetic coding, which is many times slower. Browsers refuse them too.
            0xc0..=0xc3 | 0xc5..=0xc7 => {
                return Some((be16(data, at + 7)?, be16(data, at + 5)?, &data[at + 2..]));
            }
            // Tables, application data and comments
            0xc4 | 0xdb..=0xfe => {
                let len = be16(data, at + 2)?;
                at += 2 + usize::try_from(len).ok().filter(|&len| len >= 2)?;
            }
            _ => return None,
        }
    }
}

/// Counts the scans up to the end of the picture. `data` starts after the marker of a segment. This finds
/// the markers as libjpeg does, which skips what is between them.
fn has_at_most(scans: u64, data: &[u8]) -> bool {
    let mut left = scans;
    let mut rest = after_segment(data);
    while let Some(at) = rest.iter().position(|&byte| byte == 0xff) {
        let Some((&marker, next)) = rest[at + 1..].split_first() else { break };
        if marker == 0xff {
            rest = &rest[at + 1..]; // Padding
            continue;
        }
        rest = next;
        match marker {
            // Inside the data of a scan. libjpeg steps over invalid ones there, so they have no length.
            0..=0xbf | 0xd0..=0xd7 => continue,
            0xd9 => break,
            0xda if left == 0 => return false,
            0xda => left -= 1,
            _ => {}
        }
        rest = after_segment(rest);
    }
    true
}

fn after_segment(data: &[u8]) -> &[u8] {
    let len = be16(data, 0).unwrap_or(0).max(2);
    data.get(len as usize..).unwrap_or_default()
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    const SCAN: &[u8] = b"\xff\xda\0\x08\x01\x01\0\x01\x3f\0";

    /// The start of a progressive picture, then `rest`.
    fn with(width: u16, height: u16, rest: &[u8]) -> Vec<u8> {
        let size = [height.to_be_bytes(), width.to_be_bytes()].concat();
        [b"\xff\xd8\xff\xe0\0\x04ab\xff\xc2\0\x0b\x08", &size[..], b"\x01\x01\x11\0", rest].concat()
    }

    pub(crate) fn jpeg(width: u16, height: u16, scans: usize) -> Vec<u8> {
        with(width, height, &[&SCAN.repeat(scans), b"\xff\xd9".as_slice()].concat())
    }

    #[test]
    fn a_large_picture_can_have_fewer_scans_than_a_small_one() {
        for (width, height, most) in [(8000, 8000, 20), (4000, 3000, 106), (1000, 1000, 1280), (10, 10, 1280)] {
            let size = Some((width.into(), height.into()));
            assert_eq!(super::size(&jpeg(width, height, most)), size, "{width} {height}");
            assert_eq!(super::size(&jpeg(width, height, most + 1)), None, "{width} {height}");
        }
    }

    #[test]
    fn only_real_scans_count() {
        let many = SCAN.repeat(30);
        let comment = [b"\xff\xfe", &(many.len() as u16 + 2).to_be_bytes()[..], &many].concat();
        let after_the_end = [SCAN, b"\xff\xd9", &many].concat();
        let data = [SCAN, &b"\xff\0\xda\xff\xd0\xda\xff\xff\0\xda".repeat(30)].concat();
        for rest in [comment, after_the_end, data] {
            assert_eq!(size(&with(8000, 8000, &rest)), Some((8000, 8000)));
        }
    }

    /// Places where the decoder still finds the next scan.
    #[test]
    fn no_scan_can_hide() {
        for between in [&b"\xff"[..], b"x\0y", b"\xff\0", b"\xff\x01", b"\xff\x33\x20\0", b"\xff\xd3", b"\xff\xfe\0\0", b"\xff\xfe\0\x03x", b"\xff\xff\0"] {
            let file = with(8000, 8000, &[SCAN, between].concat().repeat(21));
            assert_eq!(size(&file), None, "{}", between.escape_ascii());
        }
    }

    #[test]
    fn arithmetic_coding_is_refused() {
        let mut file = jpeg(10, 10, 1);
        assert!(size(&file).is_some());
        file[9] = 0xca;
        assert_eq!(size(&file), None);
    }

    #[test]
    fn broken_and_large_files_are_no_problem() {
        let file = jpeg(8000, 8000, 30);
        for end in 0..file.len() {
            size(&file[..end]);
        }
        let start = std::time::Instant::now();
        for filling in [&b"\xff\0"[..], b"\xff", b"\0", b"\xff\xfe\0\0"] {
            let file = with(8000, 8000, &filling.repeat((10 << 20) / filling.len()));
            assert!(size(&file).is_some());
        }
        assert!(start.elapsed().as_secs() < 10, "{:?}", start.elapsed());
    }
}
