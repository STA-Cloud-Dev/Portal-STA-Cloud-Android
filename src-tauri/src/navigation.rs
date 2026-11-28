use url::Url;

pub const PORTAL_URL: &str = "https://portal.stacloud.eu.cc/";

#[derive(Debug, PartialEq, Eq)]
pub enum Destination {
    Portal,
    External,
    Blocked,
}

pub fn classify(url: &Url) -> Destination {
    if !url.username().is_empty() || url.password().is_some() {
        return Destination::Blocked;
    }
    if url.scheme() == "https"
        && url.host_str() == Some("portal.stacloud.eu.cc")
        && url.port_or_known_default() == Some(443)
    {
        Destination::Portal
    } else if matches!(url.scheme(), "https" | "http" | "mailto" | "tel") {
        Destination::External
    } else {
        Destination::Blocked
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_exact_https_origin_stays_in_app() {
        for value in [
            PORTAL_URL,
            "https://portal.stacloud.eu.cc/auth/login",
            "https://portal.stacloud.eu.cc:443/server/abc",
        ] {
            assert_eq!(classify(&Url::parse(value).unwrap()), Destination::Portal);
        }
        for value in [
            "https://portal.stacloud.eu.cc.attacker.test/",
            "https://other.test/",
            "http://portal.stacloud.eu.cc/",
            "https://portal.stacloud.eu.cc:8443/",
        ] {
            assert_eq!(classify(&Url::parse(value).unwrap()), Destination::External);
        }
    }

    #[test]
    fn rejects_credentials_and_executable_or_local_schemes() {
        for value in [
            "https://user:pass@portal.stacloud.eu.cc/",
            "javascript:alert(1)",
            "file:///etc/passwd",
            "intent://anything",
            "data:text/html,test",
            "https://portal.stacloud.eu.cc@attacker.test/",
        ] {
            assert_eq!(classify(&Url::parse(value).unwrap()), Destination::Blocked);
        }
    }
}
