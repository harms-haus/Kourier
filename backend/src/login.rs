//! What a login consists of, and its stored form.

use gmessages_proto::{Config, Session};
use serde::{Deserialize, Serialize};

/// Headers of the browser that signed in. Later requests keep using them, because the
/// login was tested that way.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Browser {
    pub user_agent: String,
    #[serde(default)]
    pub sec_ch_ua: String,
    #[serde(default)]
    pub sec_ch_ua_mobile: String,
    #[serde(default)]
    pub sec_ch_ua_platform: String,
}

impl Browser {
    pub fn config(&self) -> Config {
        let mut config = Config::with_device_name("Kourier");
        if !self.user_agent.is_empty() {
            config.user_agent = self.user_agent.clone();
            config.sec_ch_ua = self.sec_ch_ua.clone();
            config.sec_ch_ua_mobile = self.sec_ch_ua_mobile.clone();
            config.sec_ch_ua_platform = self.sec_ch_ua_platform.clone();
        }
        config
    }
}

/// A paired session and the browser it belongs to.
#[derive(Clone, PartialEq, Serialize, Deserialize)]
pub struct Login {
    pub session: Session,
    pub browser: Browser,
}

impl Login {
    pub fn to_json(&self) -> String {
        serde_json::to_string(self).expect("a login serializes")
    }

    /// The error never quotes the input, which holds cookies.
    pub fn from_json(json: &str) -> Result<Self, String> {
        serde_json::from_str(json).map_err(|e| {
            format!("the saved login is damaged (line {}, column {})", e.line(), e.column())
        })
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use gmessages_proto::{SessionParts, crypto::RefreshKey};

    pub fn sample() -> Login {
        let parts = SessionParts {
            aes_key: vec![1; 32],
            hmac_key: vec![2; 32],
            token: vec![3; 200],
            cookies: [("SID".to_owned(), "secret-cookie".to_owned())].into(),
            ..Default::default()
        };
        Login {
            session: Session::from_parts_with_key(parts, RefreshKey::generate()).unwrap(),
            browser: Browser { user_agent: "UA".into(), ..Default::default() },
        }
    }

    #[test]
    fn round_trip() {
        let login = sample();
        assert!(Login::from_json(&login.to_json()).unwrap() == login);
    }

    #[test]
    fn damaged_login_is_not_quoted() {
        let json = r#"{"session":"secret-cookie"}"#;
        assert!(!Login::from_json(json).err().unwrap().contains("secret"));
    }

    #[test]
    fn signed_in_browser_replaces_every_default_header() {
        let config = sample().browser.config();
        assert_eq!((config.user_agent.as_str(), config.sec_ch_ua.as_str()), ("UA", ""));
        assert_eq!(Browser::default().config().user_agent, Config::default().user_agent);
    }
}
