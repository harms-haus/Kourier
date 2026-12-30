use std::path::{Path, PathBuf};

use chrono::{Datelike, Local, Timelike};
use cxx_qt_lib::{QString, QUrl};
use kourier_backend::model::Conversation;

/// The URL QML needs to show a file.
pub fn file_url(path: &Path) -> QString {
    QUrl::from_local_file(&QString::from(path.to_string_lossy().as_ref())).to_qstring()
}

/// The path of a `file:` URL. Other URLs have none.
pub fn local_path(url: &QString) -> Option<PathBuf> {
    let path = QUrl::from(url).to_local_file()?.to_string();
    (!path.is_empty()).then(|| path.into())
}

pub fn filter_items(items: &[Conversation], filter_text: &str) -> Vec<Conversation> {
    let needle = filter_text.trim().to_lowercase();
    if needle.is_empty() {
        return items.to_vec();
    }
    items
        .iter()
        .filter(|item| {
            let name = item.name.to_lowercase();
            let preview = item.preview.to_lowercase();
            name.contains(&needle) || preview.contains(&needle)
        })
        .cloned()
        .collect()
}

pub fn format_human_timestamp(timestamp_micros: i64) -> String {
    if timestamp_micros <= 0 {
        return String::new();
    }
    let timestamp_millis = timestamp_micros / 1000;
    let utc = chrono::DateTime::<chrono::Utc>::from_timestamp_millis(timestamp_millis);
    let Some(utc_time) = utc else {
        return String::new();
    };
    let time = utc_time.with_timezone(&Local);
    let now = Local::now();
    let delta = now.signed_duration_since(time);
    let delta_secs = delta.num_seconds();

    if delta_secs < 60 {
        return "Now".to_string();
    }
    if delta_secs < 3600 {
        let minutes = (delta_secs / 60).max(1);
        return format!("{minutes}m ago");
    }
    let same_day = now.date_naive() == time.date_naive();
    if same_day {
        return format!("{:02}:{:02}", time.hour(), time.minute());
    }
    if now.year() == time.year() {
        let day = time.day();
        let month = match time.month() {
            1 => "Jan",
            2 => "Feb",
            3 => "Mar",
            4 => "Apr",
            5 => "May",
            6 => "Jun",
            7 => "Jul",
            8 => "Aug",
            9 => "Sep",
            10 => "Oct",
            11 => "Nov",
            _ => "Dec",
        };
        return format!("{day} {month}");
    }
    let year = (time.year() % 100).abs();
    format!("{}/{:02}/{:02}", time.day(), time.month(), year)
}

pub fn format_human_message_time(timestamp_micros: i64) -> String {
    if timestamp_micros <= 0 {
        return String::new();
    }
    let timestamp_millis = timestamp_micros / 1000;
    let utc = chrono::DateTime::<chrono::Utc>::from_timestamp_millis(timestamp_millis);
    let Some(utc_time) = utc else {
        return String::new();
    };
    let time = utc_time.with_timezone(&Local);
    format!("{:02}:{:02}", time.hour(), time.minute())
}

pub fn format_section_date(timestamp_micros: i64) -> String {
    if timestamp_micros <= 0 {
        return String::new();
    }
    let timestamp_millis = timestamp_micros / 1000;
    let utc = chrono::DateTime::<chrono::Utc>::from_timestamp_millis(timestamp_millis);
    let Some(utc_time) = utc else {
        return String::new();
    };
    let time = utc_time.with_timezone(&Local);
    let now = Local::now();

    if now.date_naive() == time.date_naive() {
        return "Today".to_string();
    }
    let yesterday = now.date_naive() - chrono::Duration::days(1);
    if yesterday == time.date_naive() {
        return "Yesterday".to_string();
    }
    let day = time.day();
    let month = match time.month() {
        1 => "January",
        2 => "February",
        3 => "March",
        4 => "April",
        5 => "May",
        6 => "June",
        7 => "July",
        8 => "August",
        9 => "September",
        10 => "October",
        11 => "November",
        _ => "December",
    };
    if now.year() == time.year() {
        format!("{day} {month}")
    } else {
        format!("{day} {month} {}", time.year())
    }
}
