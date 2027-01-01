//! Checks a HEIC picture before Qt decodes it.
//!
//! The format is only a container, and its pictures can be of many types. HEVC is the one that
//! phones use, and the decoder limits how long it takes. It does not do so for the others: a JPEG
//! in here can have thousands of scans, and AV1 thousands of frames.

use super::{be32, is_reasonable};

/// What a photo holds: HEVC pictures, the ways to put them together, and facts about the photo.
const ITEMS: [&[u8]; 8] = [b"hvc1", b"grid", b"iden", b"tmap", b"Exif", b"mime", b"uri ", b"it35"];

/// The size of a picture that holds nothing else. There is one for each image and tile, and the
/// first unreasonable one counts.
pub fn size(data: &[u8]) -> Option<(u32, u32)> {
    let meta = photo_meta(data)?;
    let found = meta.windows(4).enumerate().filter(|(_, w)| w == b"ispe");
    let mut sizes = found.filter_map(|(at, _)| Some((be32(meta, at + 8)?, be32(meta, at + 12)?)));
    let first = sizes.next()?;
    Some([first].into_iter().chain(sizes).find(|&(w, h)| !is_reasonable(w, h)).unwrap_or(first))
}

pub fn is_photo(data: &[u8]) -> bool {
    photo_meta(data).is_some()
}

/// The `meta` box, when all items it lists are in `ITEMS`.
fn photo_meta(data: &[u8]) -> Option<&[u8]> {
    let meta = only_box(data, b"meta")?.get(4..)?;
    let list = only_box(meta, b"iinf")?;
    // The version decides how long the number of items is.
    let entries = list.get(if *list.first()? == 0 { 6 } else { 8 }..)?;
    boxes(entries).all(|entry| entry.is_some_and(|(kind, body)| kind == b"infe" && is_allowed(body))).then_some(meta)
}

fn is_allowed(entry: &[u8]) -> bool {
    let at = match entry.first() {
        Some(2) => 8,
        Some(3) => 10,
        _ => return false, // Has no type.
    };
    let Some((kind, rest)) = entry.get(at..).and_then(|e| e.split_at_checked(4)) else { return false };
    // A `mime` item can be a JPEG too.
    ITEMS.contains(&kind) && !(kind == b"mime" && rest.windows(6).any(|w| w == b"image/"))
}

/// The content of the box of this kind. With two of them, which one a decoder takes is anyone's
/// guess. `moov` is an image sequence and `mini` a short header, and both can hold other pictures.
fn only_box<'a>(data: &'a [u8], wanted: &[u8]) -> Option<&'a [u8]> {
    let mut found = None;
    for next in boxes(data) {
        let (kind, body) = next?;
        if kind == b"moov" || kind == b"mini" || kind == wanted && found.replace(body).is_some() {
            return None;
        }
    }
    found
}

/// The kind and content of each box. Ends with `None` where the data makes no sense.
fn boxes(mut rest: &[u8]) -> impl Iterator<Item = Option<(&[u8], &[u8])>> {
    std::iter::from_fn(move || {
        if rest.is_empty() {
            return None;
        }
        let next = next_box(rest);
        rest = next.map_or(&[], |(_, _, rest)| rest);
        Some(next.map(|(kind, body, _)| (kind, body)))
    })
}

/// The kind and content of the first box, and what follows it.
fn next_box(data: &[u8]) -> Option<(&[u8], &[u8], &[u8])> {
    let kind = data.get(4..8)?;
    let (head, len) = match be32(data, 0)? {
        0 => (8, data.len()), // Up to the end
        1 => (16, usize::try_from(u64::from(be32(data, 8)?) << 32 | u64::from(be32(data, 12)?)).ok()?),
        len => (8, len as usize),
    };
    Some((kind, data.get(head..len)?, &data[len..]))
}

#[cfg(test)]
pub mod tests {
    use super::super::{extension, opens_quickly};
    use super::*;

    fn a_box(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
        [&(body.len() as u32 + 8).to_be_bytes(), kind.as_slice(), body].concat()
    }

    /// An item: its type, and what follows that.
    type Item<'a> = (&'a [u8; 4], &'a [u8]);

    fn list(items: &[Item]) -> Vec<u8> {
        let entry = |(kind, rest): &Item| a_box(b"infe", &[b"\x02\0\0\0\0\x01\0\0", kind.as_slice(), rest].concat());
        let entries: Vec<u8> = items.iter().flat_map(entry).collect();
        a_box(b"iinf", &[b"\0\0\0\0", &(items.len() as u16).to_be_bytes()[..], &entries].concat())
    }

    fn meta(list: &[u8], sizes: &[(u32, u32)]) -> Vec<u8> {
        let ispe = |(w, h): &(u32, u32)| a_box(b"ispe", &[[0; 4], w.to_be_bytes(), h.to_be_bytes()].concat());
        let sizes: Vec<u8> = sizes.iter().flat_map(ispe).collect();
        a_box(b"meta", &[&[0; 4], list, &a_box(b"iprp", &a_box(b"ipco", &sizes))].concat())
    }

    fn file(boxes: &[Vec<u8>]) -> Vec<u8> {
        [a_box(b"ftyp", b"heic\0\0\0\0mif1heic"), boxes.concat()].concat()
    }

    fn holding(items: &[Item]) -> Vec<u8> {
        file(&[meta(&list(items), &[(4032, 3024), (512, 512)])])
    }

    pub fn photo(sizes: &[(u32, u32)]) -> Vec<u8> {
        file(&[meta(&list(&[(b"hvc1", b"\0")]), sizes)])
    }

    /// What the photos of iPhones and of Samsung and Xiaomi phones hold, and a few more that are harmless.
    #[test]
    fn photos_of_phones_are_fine() {
        let tiles = [(b"hvc1", b"\0".as_slice()); 48];
        let rest: [Item; 7] = [
            (b"grid", b"\0"),
            (b"iden", b"\0"),
            (b"tmap", b"\0"),
            (b"Exif", b"\0"),
            (b"mime", b"\0application/rdf+xml\0"),
            (b"uri ", b"\0urn:example\0"),
            (b"it35", b"\0"),
        ];
        assert_eq!(size(&holding(&[&tiles[..], &rest].concat())), Some((4032, 3024)));
    }

    #[test]
    fn refuses_all_other_kinds_of_pictures() {
        let others = [b"jpeg", b"av01", b"avc1", b"vvc1", b"j2k1", b"unci", b"mski", b"iovl", b"tili", b"lhv1", b"abcd"];
        let others = others.iter().map(|kind| (*kind, b"\0".as_slice()));
        for other in others.chain([(b"mime", b"\0image/jpeg\0".as_slice()), (b"mime", b"a name\0image/jpeg\0")]) {
            for items in [[(b"hvc1", b"\0".as_slice()), other], [other, (b"hvc1", b"\0")]] {
                assert_eq!(size(&holding(&items)), None, "{}", other.0.escape_ascii());
            }
        }
    }

    #[test]
    fn refuses_what_a_decoder_may_read_in_another_way() {
        let (sizes, hvc1) = ([(100, 100)], list(&[(b"hvc1", b"\0")]));
        let whole = meta(&hvc1, &sizes);
        assert!(size(&file(std::slice::from_ref(&whole))).is_some());
        let mut old_entry = hvc1.clone();
        old_entry[22] = 1;
        for bad in [
            file(&[]),
            file(&[meta(b"", &sizes)]),
            file(&[meta(&[&hvc1[..], &hvc1].concat(), &sizes)]),
            file(&[meta(&[&hvc1[..], b"\0\0\0\x09free"].concat(), &[])]),
            file(&[meta(&old_entry, &sizes)]),
            file(&[whole.clone(), whole.clone()]),
            file(&[whole.clone(), a_box(b"moov", b"")]),
            file(&[whole.clone(), a_box(b"mini", b"")]),
            file(&[a_box(b"free", &whole)]),
        ] {
            assert_eq!(size(&bad), None, "{}", bad.escape_ascii());
        }
    }

    #[test]
    fn each_size_counts_wherever_it_is() {
        assert_eq!(extension(&photo(&[(16, 32), (1, 200)])), None);
        let far = [a_box(b"free", &[0; 1 << 20]), meta(&list(&[(b"hvc1", b"\0")]), &[(1, 1500)])];
        assert_eq!(extension(&file(&far)), None);
    }

    /// The AV1 decoder makes room for the real picture, whatever size the file claims. This one
    /// claims 100 by 100 pixels and has 16000 by 16000.
    #[test]
    fn refuses_avif_under_any_name() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../tests/qml/files/tiles.avif");
        let mut file = std::fs::read(path).unwrap();
        for brand in [b"avif", b"avis", b"mif1", b"heic"] {
            file[8..12].copy_from_slice(brand);
            assert_eq!(extension(&file), None, "{}", brand.escape_ascii());
        }
    }

    #[test]
    fn files_of_the_user_follow_the_same_list() {
        let path = std::env::temp_dir().join(format!("kourier-heif-{}.png", std::process::id()));
        let avif = std::fs::read(concat!(env!("CARGO_MANIFEST_DIR"), "/../tests/qml/files/tiles.avif")).unwrap();
        for (data, quick) in [
            (photo(&[(16_320, 12_240)]), true),
            (holding(&[(b"jpeg", b"\0")]), false),
            (avif, false),
        ] {
            std::fs::write(&path, data).unwrap();
            assert_eq!(opens_quickly(&path).unwrap(), quick);
        }
        std::fs::remove_file(&path).unwrap();
    }

    #[test]
    fn cut_off_files_are_refused() {
        let whole = holding(&[(b"hvc1", b"\0"), (b"mime", b"\0application/rdf+xml\0")]);
        assert!(size(&whole).is_some());
        for end in 0..whole.len() {
            assert_eq!(size(&whole[..end]), None, "{end}");
        }
    }
}
