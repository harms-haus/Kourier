//! Reads the title, description and picture that a web page offers for its preview card.
//! The page is hostile input: this only copies text out and never interprets it.

#[derive(Debug, Default, PartialEq)]
pub struct PageInfo {
    pub title: String,
    pub description: String,
    /// As written in the page, so it can be relative.
    pub image: String,
}

const TITLE_LEN: usize = 200;
const DESCRIPTION_LEN: usize = 300;

/// Tags by falling preference.
const TITLES: [&str; 2] = ["og:title", "twitter:title"];
const DESCRIPTIONS: [&str; 3] = ["og:description", "twitter:description", "description"];
const IMAGES: [&str; 4] = ["og:image:secure_url", "og:image", "og:image:url", "twitter:image"];

pub fn read(html: &str) -> PageInfo {
    let mut metas: Vec<(String, String)> = Vec::new();
    let mut title = String::new();
    let mut rest = html;
    while let Some(at) = rest.find('<') {
        rest = &rest[at + 1..];
        if let Some(comment) = rest.strip_prefix("!--") {
            rest = after(comment, "-->");
            continue;
        }
        let name: String =
            rest.chars().take_while(char::is_ascii_alphanumeric).collect::<String>().to_lowercase();
        if name.is_empty() {
            continue;
        }
        let (attributes, body) = attributes(&rest[name.len()..]);
        rest = body;
        match name.as_str() {
            "meta" => {
                let get = |key: &str| attributes.iter().find(|(k, _)| k == key).map(|(_, v)| v);
                if let (Some(key), Some(value)) = (get("property").or(get("name")), get("content")) {
                    metas.push((key.to_lowercase(), value.clone()));
                }
            }
            "title" if title.is_empty() => {
                // Without an end, the rest of the page is the title, and none of it is useful.
                let Some(end) = find_ignore_case(body, "</title") else { break };
                title = decode(&body[..end]);
                rest = &body[end..];
            }
            // Their text can look like tags.
            "script" | "style" => {
                rest = &body[find_ignore_case(body, &format!("</{name}")).unwrap_or(body.len())..];
            }
            _ => {}
        }
    }
    let first = |keys: &[&str]| {
        let found = |key: &&str| metas.iter().find(|(k, v)| k == key && !v.trim().is_empty());
        keys.iter().find_map(found).map(|(_, v)| v.clone()).unwrap_or_default()
    };
    let named = first(&TITLES);
    PageInfo {
        title: tidy(if named.is_empty() { &title } else { &named }, TITLE_LEN),
        description: tidy(&first(&DESCRIPTIONS), DESCRIPTION_LEN),
        image: first(&IMAGES).trim().to_owned(),
    }
}

fn after<'a>(text: &'a str, end: &str) -> &'a str {
    text.find(end).map_or("", |at| &text[at + end.len()..])
}

/// `needle` must be lower-case ASCII.
fn find_ignore_case(text: &str, needle: &str) -> Option<usize> {
    let found = |w: &[u8]| w.eq_ignore_ascii_case(needle.as_bytes());
    text.as_bytes().windows(needle.len()).position(found)
}

/// The attributes of a tag, and the text after it.
fn attributes(mut text: &str) -> (Vec<(String, String)>, &str) {
    let mut found = Vec::new();
    loop {
        text = text.trim_start_matches(|c: char| c.is_whitespace() || c == '/');
        if let Some(rest) = text.strip_prefix('>') {
            return (found, rest);
        }
        let end = text.find(|c: char| c.is_whitespace() || "=>/".contains(c)).unwrap_or(text.len());
        let key = text[..end].to_lowercase();
        text = text[end..].trim_start();
        let Some(value) = text.strip_prefix('=') else {
            if text.is_empty() {
                return (found, text);
            }
            continue;
        };
        let value = value.trim_start();
        let (raw, rest) = match value.chars().next() {
            Some(quote @ ('"' | '\'')) => {
                let value = &value[1..];
                value.split_once(quote).unwrap_or((value, ""))
            }
            _ => value.split_at(
                value.find(|c: char| c.is_whitespace() || c == '>').unwrap_or(value.len()),
            ),
        };
        found.push((key, decode(raw)));
        text = rest;
    }
}

/// Replaces the character references that titles use.
fn decode(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(at) = rest.find('&') {
        out.push_str(&rest[..at]);
        rest = &rest[at..];
        // Looking further would take minutes for a page full of `&`.
        let end = rest.bytes().skip(1).take(9).position(|b| b == b';');
        let reference = end.map(|end| &rest[1..=end]);
        match reference.and_then(|r| Some((r, character(r)?))) {
            Some((reference, c)) => {
                out.push(c);
                rest = &rest[reference.len() + 2..];
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out + rest
}

fn character(reference: &str) -> Option<char> {
    if let Some(number) = reference.strip_prefix('#') {
        let code = match number.strip_prefix(['x', 'X']) {
            Some(hex) => u32::from_str_radix(hex, 16),
            None => number.parse(),
        };
        return char::from_u32(code.ok()?);
    }
    Some(match reference {
        "amp" => '&',
        "lt" => '<',
        "gt" => '>',
        "quot" => '"',
        "apos" => '\'',
        "nbsp" => ' ',
        "ndash" => '\u{2013}',
        "mdash" => '\u{2014}',
        "lsquo" => '\u{2018}',
        "rsquo" => '\u{2019}',
        "ldquo" => '\u{201c}',
        "rdquo" => '\u{201d}',
        "hellip" => '\u{2026}',
        _ => return None,
    })
}

/// One line without control characters, cut to a length.
fn tidy(text: &str, limit: usize) -> String {
    // The second range can reverse text and so disguise it.
    let hidden = |c: &char| {
        (c.is_control() && !c.is_whitespace())
            || matches!(c, '\u{200e}' | '\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}')
    };
    let clean: String = text.chars().filter(|c| !hidden(c)).collect();
    let line = clean.split_whitespace().collect::<Vec<_>>().join(" ");
    if line.chars().count() <= limit {
        return line;
    }
    line.chars().take(limit).chain(['\u{2026}']).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn prefers_the_tags_made_for_previews() {
        let info = read(
            r#"<!DOCTYPE html><HTML><head><title>Plain</title>
            <meta name=description content='Plain text'>
            <meta property="og:title" content="Fish &amp; chips &#8211; &#x1F41F;"/>
            <META PROPERTY='og:image' CONTENT="/a.png?x=1&amp;y=2">"#,
        );
        assert_eq!(info.title, "Fish & chips \u{2013} \u{1F41F}");
        assert_eq!(info.description, "Plain text");
        assert_eq!(info.image, "/a.png?x=1&y=2");
    }

    #[test]
    fn falls_back_to_the_title() {
        assert_eq!(read("<title>\n  A\n  page </TITLE>").title, "A page");
        assert_eq!(read("<title>never closed"), PageInfo::default());
    }

    #[test]
    fn ignores_tags_inside_scripts_and_comments() {
        let html = r#"<!-- <title>no</title> --><script>"<title>no</title>"</script><title>yes</title>"#;
        assert_eq!(read(html).title, "yes");
    }

    #[test]
    fn hidden_characters_are_dropped_and_long_text_is_cut() {
        assert_eq!(read("<title>a\u{202e}b\u{0}c</title>").title, "abc");
        let long = read(&format!("<title>{}</title>", "é".repeat(500))).title;
        assert_eq!(long.chars().count(), TITLE_LEN + 1);
    }

    #[test]
    fn broken_pages_do_not_panic_or_hang() {
        let page = r#"<title>é&#xD800;&;</title><meta property="og:title" content="ü"><meta =x a='"#;
        for end in (0..=page.len()).filter(|&i| page.is_char_boundary(i)) {
            read(&page[..end]);
        }
        read(&"<meta ".repeat(20_000));
        read(&"<!--".repeat(20_000));
        read(&"<title>".repeat(70_000));
        read(&"<title></title>".repeat(30_000));
        let start = std::time::Instant::now();
        read(&format!("<title>{}</title>", "&".repeat(500_000)));
        read(&format!("<meta a='{}'>", "&é".repeat(160_000)));
        assert!(start.elapsed().as_secs() < 2, "{:?}", start.elapsed());
    }
}
