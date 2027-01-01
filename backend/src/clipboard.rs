//! What a paste means. Programs offer one thing in several formats, so this picks one.

/// Formats the phone network takes, the best one first. Screenshots and browsers offer PNG.
const PICTURES: [&str; 4] = ["image/png", "image/jpeg", "image/webp", "image/gif"];

#[derive(Debug, PartialEq, Eq)]
pub enum Paste {
    /// Files on this computer, which stay where they are.
    Files,
    /// A picture, in this format.
    Picture(&'static str),
    /// Only pictures of a kind that cannot be sent.
    Unsupported,
    /// Anything else. The text field knows what to do.
    Text,
}

fn picture(formats: &[String]) -> Option<&'static str> {
    PICTURES.into_iter().find(|known| formats.iter().any(|f| f == known))
}

/// Whether there may be something to add, from the formats alone.
pub fn may_hold_files(formats: &[String]) -> bool {
    picture(formats).is_some() || formats.iter().any(|f| f == "text/uri-list")
}

/// Text stays text: office programs add a picture of it. But browsers add the address to a copied
/// picture, so a picture wins when the text is nothing but an address and the HTML shows only a picture.
pub fn decide(
    formats: &[String],
    has_files: bool,
    text: impl FnOnce() -> String,
    html: impl FnOnce() -> String,
) -> Paste {
    if has_files {
        return Paste::Files;
    }
    let picture = match picture(formats) {
        Some(format) => Paste::Picture(format),
        None if formats.iter().any(|f| f.starts_with("image/")) => Paste::Unsupported,
        None => return Paste::Text,
    };
    let text = text();
    let text = text.trim();
    if text.is_empty() || (is_address(text) && shows_only_a_picture(&html())) {
        picture
    } else {
        Paste::Text
    }
}

fn is_address(text: &str) -> bool {
    let schemes = ["http://", "https://", "file://", "data:", "blob:"];
    !text.contains(char::is_whitespace) && schemes.iter().any(|s| text.starts_with(s))
}

/// Also true without any HTML.
fn shows_only_a_picture(html: &str) -> bool {
    let html = html.trim_matches(|c: char| c.is_whitespace() || c == '\0');
    let mut in_tag = false;
    let has_text = html.chars().any(|c| {
        match c {
            '<' => in_tag = true,
            '>' => in_tag = false,
            _ => return !in_tag && !c.is_whitespace(),
        }
        false
    });
    html.is_empty() || (!has_text && html.to_ascii_lowercase().contains("<img"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn decide(formats: &[&str], files: bool, text: &str, html: &str) -> Paste {
        let formats: Vec<String> = formats.iter().map(|f| f.to_string()).collect();
        super::decide(&formats, files, || text.into(), || html.into())
    }

    const PNG: Paste = Paste::Picture("image/png");
    const IMG: &str = r#"<meta charset="utf-8"><!--StartFragment--><img src="https://a.example/1.jpg" alt="A cat">"#;

    #[test]
    fn a_screenshot_is_a_picture() {
        assert_eq!(decide(&["image/png", "image/jpeg", "image/bmp"], false, "", ""), PNG);
        assert_eq!(decide(&["image/jpeg"], false, "", ""), Paste::Picture("image/jpeg"));
    }

    #[test]
    fn a_picture_copied_in_a_browser_is_a_picture() {
        assert_eq!(decide(&["text/html", "image/png"], false, "", IMG), PNG);
        let all = ["text/html", "text/plain", "image/png"];
        assert_eq!(decide(&all, false, "https://a.example/1.jpg\n", IMG), PNG);
        assert_eq!(decide(&["text/plain", "image/png"], false, "https://a.example/1.jpg", ""), PNG);
    }

    #[test]
    fn text_with_a_picture_of_it_is_text() {
        let all = ["text/plain", "text/html", "image/png"];
        assert_eq!(decide(&all, false, "Total 12", "<table><td>Total 12</table>"), Paste::Text);
        assert_eq!(decide(&all, false, "A cat", "<p>A cat<img src=x></p>"), Paste::Text);
        let link = "https://a.example/";
        assert_eq!(decide(&all, false, link, "<a href=x>https://a.example/</a>"), Paste::Text);
        assert_eq!(decide(&["text/plain"], false, link, ""), Paste::Text);
        assert_eq!(decide(&[], false, "", ""), Paste::Text);
    }

    #[test]
    fn files_come_before_what_else_is_offered() {
        let all = ["text/uri-list", "text/plain", "image/png"];
        assert_eq!(decide(&all, true, "/home/a/cat.png", ""), Paste::Files);
    }

    #[test]
    fn a_kind_nobody_can_send_is_not_offered() {
        assert_eq!(decide(&["image/x-icon"], false, "", ""), Paste::Unsupported);
        let may = |f: &str| may_hold_files(&[f.to_owned()]);
        assert_eq!(["image/x-icon", "text/plain", "image/png", "text/uri-list"].map(may), [false, false, true, true]);
    }
}
