//! Checks a GIF before Qt decodes it. This follows Qt's own reader, `qgifhandler.cpp`, so that
//! both see the same frames.
//!
//! A few hundred kilobytes can unpack to billions of pixels. Qt goes through all of them, also
//! those outside the picture, and does so for animations where the window waits for it.

/// The longest string of the compression. A sloppy file may end with one too many.
const SPARE: usize = 4096;

/// The size of the picture, when each frame lies inside it and unpacks to no more than its
/// own area. A file may end early.
pub fn size(data: &[u8]) -> Option<(u32, u32)> {
    let mut rest = Reader(data.get(6..)?);
    let (width, height) = (rest.number()?, rest.number()?);
    if let Some([flags, _, _]) = rest.take(3) {
        rest.skip_colors(*flags);
        if !frames_fit(&mut rest, width, height) {
            return None;
        }
    }
    Some((width as u32, height as u32))
}

fn frames_fit(rest: &mut Reader, width: usize, height: usize) -> bool {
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
            Some(b',') => match frame_fits(rest, width, height) {
                Some(true) => {}
                Some(false) => return false,
                None => return true, // The end
            },
            // The end, or something that makes Qt stop.
            _ => return true,
        }
    }
}

fn frame_fits(rest: &mut Reader, width: usize, height: usize) -> Option<bool> {
    let (left, top) = (rest.number()?, rest.number()?);
    let (across, down) = (rest.number()?, rest.number()?);
    let flags = rest.byte()?;
    rest.skip_colors(flags);
    let bits = rest.byte()?;
    let inside = left + across <= width && top + down <= height;
    Some(inside && bits <= 8 && unpacks_within(&rest.blocks(), bits.into(), across * down + SPARE))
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
                        if next == 1 << code_bits && next < lengths.len() {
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
    fn pack(pixels: usize) -> Vec<u8> {
        let (mut out, mut held, mut held_bits) = (vec![], 0usize, 0);
        let (mut next, mut code_bits, mut length, mut total) = (6, 3, 1, 1);
        let mut codes = vec![(4, 3), (0, 3)];
        while total < pixels {
            // Each string is one longer than the last. At the end, the longest again and again.
            codes.push((next.min(4095), code_bits));
            if next < 4096 {
                next += 1;
                length += 1;
                if next == 1 << code_bits && next < 4096 {
                    code_bits += 1;
                }
            }
            total += length;
        }
        codes.push((5, code_bits));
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
        let two = |(a, b): (u16, u16)| [a.to_le_bytes(), b.to_le_bytes()].concat();
        let mut file = [b"GIF89a".as_slice(), &two(canvas), b"\x80\0\0\0\0\0\xff\xff\xff"].concat();
        file.extend(b"!\xff\x0bNETSCAPE2.0\x03\x01\0\0\0");
        for _ in 0..2 {
            file.extend(b"!\xf9\x04\0\x05\0\0\0,");
            file.extend([two(at), two(frame), vec![0, 2]].concat());
            for block in pack(pixels).chunks(255) {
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

    #[test]
    fn frames_outside_the_picture_are_refused() {
        for (at, frame) in [((0, 0), (20_000, 20_000)), ((1, 0), (100, 80)), ((0, 1), (100, 80)), ((65_535, 0), (1, 1))] {
            assert_eq!(size(&gif((100, 80), at, frame, 10)), None, "{at:?} {frame:?}");
        }
    }

    /// Qt unpacks all of it, so this takes as long as a frame of that size would.
    #[test]
    fn more_data_than_the_frame_has_room_for_is_refused() {
        let file = gif((100, 100), (0, 0), (100, 100), 400_000_000);
        assert!(file.len() < 1 << 20);
        assert_eq!(size(&file), None);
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
