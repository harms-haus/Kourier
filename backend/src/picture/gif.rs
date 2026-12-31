//! Checks a GIF before Qt decodes it. This follows Qt's own reader, `qgifhandler.cpp`, so that
//! both see the same frames.
//!
//! A few hundred kilobytes can unpack to billions of pixels. Qt goes through all of them, also
//! those outside the picture, and does so for animations where the window waits for it.

/// The longest string of the compression. A sloppy file may end with one too many.
const SPARE: usize = 4096;

/// Frames may reach outside the picture, where Qt draws nothing. They can always have this many
/// pixels, which take Qt about 10 ms, and more only if the picture itself has more.
const SMALL_FRAME: usize = 4_000_000;

/// The size of the picture, when no frame is much larger and each unpacks to no more than its
/// own area. A file may end early.
pub fn size(data: &[u8]) -> Option<(u32, u32)> {
    let mut rest = Reader(data.get(6..)?);
    let (width, height) = (rest.number()?, rest.number()?);
    if width == 0 || height == 0 {
        return None; // Qt would take the size from the first frame.
    }
    if let Some([flags, _, _]) = rest.take(3) {
        rest.skip_colors(*flags);
        if !frames_fit(&mut rest, SMALL_FRAME.max(width * height)) {
            return None;
        }
    }
    Some((width as u32, height as u32))
}

fn frames_fit(rest: &mut Reader, max_pixels: usize) -> bool {
    loop {
        match rest.byte() {
            Some(b'!') => {
                // Qt takes the first block of these two apart, and goes on even when it is empty.
                if matches!(rest.byte(), Some(0xf9 | 0xff)) {
                    let len = rest.byte().unwrap_or(0);
                    rest.take(len.into());
                }
                rest.blocks();
            }
            Some(b',') => match frame_fits(rest, max_pixels) {
                Some(true) => {}
                Some(false) => return false,
                None => return true, // The end
            },
            // The end, or something that makes Qt stop.
            _ => return true,
        }
    }
}

fn frame_fits(rest: &mut Reader, max_pixels: usize) -> Option<bool> {
    rest.take(4)?; // The position
    let pixels = rest.number()? * rest.number()?;
    let flags = rest.byte()?;
    rest.skip_colors(flags);
    let bits = rest.byte()?;
    Some(pixels <= max_pixels && bits <= 8 && unpacks_within(&rest.blocks(), bits.into(), pixels + SPARE))
}

/// Goes through the LZW codes and adds up the lengths of their strings, without making them.
fn unpacks_within(packed: &[u8], bits: usize, limit: usize) -> bool {
    let clear = 1 << bits;
    let end = clear + 1;
    let mut lengths = [1; 4096];
    let (mut next, mut code_bits, mut before) = (clear + 2, bits + 1, None);
    let (mut held, mut held_bits, mut total) = (0usize, 0, 0);
    for &byte in packed {
        held |= usize::from(byte) << held_bits;
        held_bits += 8;
        while held_bits >= code_bits {
            let code = held & ((1 << code_bits) - 1);
            held >>= code_bits;
            held_bits -= code_bits;
            if code == end {
                return true;
            }
            if code == clear {
                (next, code_bits, before) = (clear + 2, bits + 1, None);
                continue;
            }
            // The first code is a color. Later ones can also be the string that they add.
            let length = match before {
                None if code < clear => 1,
                Some(before) if code <= next => {
                    let longer: usize = lengths[before] + 1;
                    if next < lengths.len() {
                        lengths[next] = longer;
                        next += 1;
                        // With 0 or 1 color bits, `next` is past the limit from the start.
                        if next >= 1 << code_bits && code_bits < 12 {
                            code_bits += 1;
                        }
                    }
                    lengths[code]
                }
                _ => return false,
            };
            before = Some(code);
            total += length;
            if total > limit {
                return false;
            }
        }
    }
    true
}

struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    /// `None` when there is not enough left. Then nothing is left.
    fn take(&mut self, len: usize) -> Option<&'a [u8]> {
        let (taken, rest) = self.0.split_at_checked(len).unwrap_or((&[], &[]));
        self.0 = rest;
        (taken.len() == len).then_some(taken)
    }

    fn byte(&mut self) -> Option<u8> {
        self.take(1).map(|b| b[0])
    }

    fn number(&mut self) -> Option<usize> {
        self.take(2).map(|b| usize::from(b[0]) | usize::from(b[1]) << 8)
    }

    fn skip_colors(&mut self, flags: u8) {
        if flags & 0x80 != 0 {
            self.take(3 * (2 << (flags & 7)));
        }
    }

    /// The content of the blocks up to an empty one.
    fn blocks(&mut self) -> Vec<u8> {
        let mut all = Vec::new();
        while let Some(len) = self.byte().filter(|&len| len > 0) {
            let len = usize::from(len).min(self.0.len());
            all.extend_from_slice(self.take(len).unwrap_or_default());
        }
        all
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// One color, packed as tightly as the format allows.
    fn pack(pixels: usize, bits: usize) -> Vec<u8> {
        let clear = 1 << bits;
        let (mut out, mut held, mut held_bits) = (vec![], 0usize, 0);
        let (mut next, mut code_bits, mut length, mut total) = (clear + 2, bits + 1, 1, 1);
        let mut codes = vec![(clear, code_bits), (0, code_bits)];
        while total < pixels {
            // Each string is one longer than the last. At the end, the longest again and again.
            let code = next.min(4095);
            let fits = code < 1 << code_bits;
            codes.push((if fits { code } else { 0 }, code_bits));
            length = if !fits { 1 } else if next < 4096 { length + 1 } else { length };
            if next < 4096 {
                next += 1;
                if next >= 1 << code_bits && code_bits < 12 {
                    code_bits += 1;
                }
            }
            total += length;
        }
        codes.push((clear + 1, code_bits));
        for (code, bits) in codes {
            held |= code << held_bits;
            held_bits += bits;
            while held_bits >= 8 {
                out.push(held as u8);
                held >>= 8;
                held_bits -= 8;
            }
        }
        out.push(held as u8);
        out
    }

    /// Two frames at `left`, `top` with a size, and data for this many pixels each.
    pub(crate) fn gif(canvas: (u16, u16), at: (u16, u16), frame: (u16, u16), pixels: usize) -> Vec<u8> {
        gif_with_bits(canvas, at, frame, pixels, 2)
    }

    fn gif_with_bits(canvas: (u16, u16), at: (u16, u16), frame: (u16, u16), pixels: usize, bits: u8) -> Vec<u8> {
        let two = |(a, b): (u16, u16)| [a.to_le_bytes(), b.to_le_bytes()].concat();
        let mut file = [b"GIF89a".as_slice(), &two(canvas), b"\x80\0\0\0\0\0\xff\xff\xff"].concat();
        file.extend(b"!\xff\x0bNETSCAPE2.0\x03\x01\0\0\0");
        for _ in 0..2 {
            file.extend(b"!\xf9\x04\0\x05\0\0\0,");
            file.extend([two(at), two(frame), vec![0, bits]].concat());
            for block in pack(pixels, bits.into()).chunks(255) {
                file.push(block.len() as u8);
                file.extend(block);
            }
            file.push(0);
        }
        file.push(b';');
        file
    }

    #[test]
    fn ordinary_gifs_pass() {
        assert_eq!(size(&gif((100, 80), (0, 0), (100, 80), 8000)), Some((100, 80)));
        assert_eq!(size(&gif((100, 80), (90, 70), (10, 10), 100)), Some((100, 80)), "a part that changes");
        assert_eq!(size(&gif((1000, 1000), (0, 0), (1000, 1000), 1_000_000)), Some((1000, 1000)));
    }

    /// ImageMagick writes such files, and Qt shows them.
    #[test]
    fn frames_may_reach_outside_the_picture() {
        for (at, frame) in [((0, 0), (101, 81)), ((1, 0), (100, 80)), ((0, 1), (100, 80)), ((65_535, 0), (1, 1))] {
            let pixels = usize::from(frame.0) * usize::from(frame.1);
            assert_eq!(size(&gif((100, 80), at, frame, pixels)), Some((100, 80)), "{at:?} {frame:?}");
        }
    }

    #[test]
    fn huge_frames_are_refused() {
        for frame in [(20_000, 20_000), (2001, 2000), (65_535, 65_535)] {
            assert_eq!(size(&gif((100, 80), (0, 0), frame, 10)), None, "{frame:?}");
        }
    }

    /// Qt takes a missing size from the first frame.
    #[test]
    fn pictures_without_a_size_are_refused() {
        for canvas in [(0, 80), (100, 0)] {
            assert_eq!(size(&gif(canvas, (60_000, 0), (10, 10), 100)), None, "{canvas:?}");
        }
    }

    /// Qt unpacks all of it, so this takes as long as a frame of that size would.
    #[test]
    fn more_data_than_the_frame_has_room_for_is_refused() {
        for bits in 0..=8 {
            let file = gif_with_bits((100, 100), (0, 0), (100, 100), 400_000_000, bits);
            assert!(file.len() < 1 << 20);
            assert_eq!(size(&file), None, "{bits}");
            let file = gif_with_bits((100, 100), (0, 0), (100, 100), 10_000, bits);
            assert_eq!(size(&file), Some((100, 100)), "{bits}");
        }
    }

    /// A second frame must not hide behind blocks that Qt reads in another way.
    #[test]
    fn an_empty_control_block_hides_nothing() {
        let good = gif((100, 80), (0, 0), (100, 80), 8000);
        let bad = gif((100, 80), (0, 0), (20_000, 20_000), 10);
        let frame = &bad[bad.iter().position(|&b| b == b',').unwrap()..];
        for label in [0xf9, 0xff, 0xfe] {
            // Qt sees the end of the blocks at the second zero for the first two.
            let zeros: &[u8] = if label == 0xfe { &[0] } else { &[0, 0] };
            let file = [&good[..good.len() - 1], &[b'!', label], zeros, frame].concat();
            assert_eq!(size(&file), None, "{label:x}");
        }
    }

    #[test]
    fn cut_off_files_do_not_panic() {
        let file = gif((100, 80), (0, 0), (100, 80), 8000);
        for end in 0..file.len() {
            assert_eq!(size(&file[..end]), (end >= 10).then_some((100, 80)), "{end}");
        }
    }
}
