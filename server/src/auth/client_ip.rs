use std::fmt;
use std::net::{IpAddr, Ipv6Addr};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Cidr {
    net: IpAddr,
    prefix: u8,
}

pub fn normalize(ip: IpAddr) -> IpAddr {
    match ip {
        IpAddr::V6(v6) => v6.to_ipv4_mapped().map_or(IpAddr::V6(v6), IpAddr::V4),
        v4 => v4,
    }
}

fn mask_v6(ip: Ipv6Addr, prefix: u8) -> Ipv6Addr {
    let mask = if prefix == 0 {
        0
    } else {
        u128::MAX << (128 - u32::from(prefix))
    };
    Ipv6Addr::from(u128::from(ip) & mask)
}

impl Cidr {
    fn parse(s: &str) -> Result<Self, String> {
        let bad = || format!("invalid CIDR: {s}");
        let (addr, prefix) = match s.split_once('/') {
            Some((a, p)) => (a, Some(p.parse::<u8>().map_err(|_| bad())?)),
            None => (s, None),
        };
        let ip = normalize(addr.parse::<IpAddr>().map_err(|_| bad())?);
        let max = if ip.is_ipv4() { 32 } else { 128 };
        let prefix = match (prefix, s.contains("::ffff:"), ip) {
            (Some(p), true, IpAddr::V4(_)) if (96..=128).contains(&p) => p - 96,
            (Some(p), _, _) => p,
            (None, ..) => max,
        };
        if prefix > max {
            return Err(bad());
        }
        let net = match ip {
            IpAddr::V4(v4) => {
                let mask = if prefix == 0 {
                    0
                } else {
                    u32::MAX << (32 - u32::from(prefix))
                };
                IpAddr::V4((u32::from(v4) & mask).into())
            }
            IpAddr::V6(v6) => IpAddr::V6(mask_v6(v6, prefix)),
        };
        Ok(Self { net, prefix })
    }

    fn contains(&self, ip: IpAddr) -> bool {
        match (self.net, normalize(ip)) {
            (IpAddr::V4(n), IpAddr::V4(a)) => {
                let mask = if self.prefix == 0 {
                    0
                } else {
                    u32::MAX << (32 - u32::from(self.prefix))
                };
                u32::from(n) == u32::from(a) & mask
            }
            (IpAddr::V6(n), IpAddr::V6(a)) => n == mask_v6(a, self.prefix),
            _ => false,
        }
    }
}

impl fmt::Display for Cidr {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}/{}", self.net, self.prefix)
    }
}

#[derive(Clone, Debug, Default)]
pub struct ClientIpPolicy {
    trusted: Vec<Cidr>,
    header: Option<String>,
}

impl ClientIpPolicy {
    pub fn parse(trusted: &[String], header: Option<&str>) -> Result<Self, String> {
        let trusted = trusted
            .iter()
            .map(|s| s.trim())
            .filter(|s| !s.is_empty())
            .map(Cidr::parse)
            .collect::<Result<Vec<_>, _>>()?;
        let header = header.map(str::trim).filter(|h| !h.is_empty());
        if let Some(h) = header
            && axum::http::HeaderName::from_bytes(h.as_bytes()).is_err()
        {
            return Err(format!("invalid CLIENT_IP_HEADER: {h}"));
        }
        Ok(Self {
            trusted,
            header: header.map(str::to_ascii_lowercase),
        })
    }

    pub fn lenient(trusted: &[String], header: Option<&str>) -> Self {
        Self::parse(trusted, header).unwrap_or_default()
    }

    pub fn header(&self) -> Option<&str> {
        self.header.as_deref()
    }

    pub fn describe(&self) -> String {
        let list: Vec<String> = self.trusted.iter().map(Cidr::to_string).collect();
        format!(
            "trusted_proxies=[{}] client_ip_header={}",
            list.join(","),
            self.header.as_deref().unwrap_or("none")
        )
    }

    fn is_trusted(&self, ip: IpAddr) -> bool {
        self.trusted.iter().any(|c| c.contains(ip))
    }
}

fn parse_hop(s: &str) -> Option<IpAddr> {
    let s = s.trim();
    s.parse::<IpAddr>()
        .ok()
        .or_else(|| s.parse::<std::net::SocketAddr>().ok().map(|a| a.ip()))
        .or_else(|| {
            s.strip_prefix('[')
                .and_then(|r| r.strip_suffix(']'))
                .and_then(|r| r.parse().ok())
        })
        .map(normalize)
}

pub fn bucket(ip: IpAddr) -> IpAddr {
    match normalize(ip) {
        IpAddr::V6(v6) => IpAddr::V6(mask_v6(v6, 64)),
        v4 => v4,
    }
}

pub fn resolve_client(
    policy: &ClientIpPolicy,
    peer: Option<IpAddr>,
    forwarded_for: &[&str],
    client_header: Option<&str>,
) -> Option<IpAddr> {
    let peer = normalize(peer?);
    let mut current = peer;
    if policy.is_trusted(current) {
        let hops: Vec<&str> = forwarded_for
            .iter()
            .flat_map(|v| v.split(','))
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .collect();
        let mut chain_trusted = true;
        for raw in hops.iter().rev() {
            let Some(hop) = parse_hop(raw) else {
                chain_trusted = false;
                break;
            };
            current = hop;
            if !policy.is_trusted(hop) {
                chain_trusted = false;
                break;
            }
        }
        if chain_trusted && let Some(ip) = client_header.and_then(parse_hop) {
            current = ip;
        }
    }
    Some(bucket(current))
}

#[cfg(test)]
mod tests {
    use super::*;

    const CF_HOST: &str = "192.0.2.10";
    const TRAEFIK: &str = "198.51.100.2";
    const VISITOR: &str = "203.0.113.7";
    const OTHER: &str = "203.0.113.8";

    fn policy(header: Option<&str>) -> ClientIpPolicy {
        ClientIpPolicy::parse(
            &["192.0.2.10".to_string(), "198.51.100.0/24".to_string()],
            header,
        )
        .expect("policy")
    }

    fn ip(s: &str) -> IpAddr {
        s.parse().expect("ip")
    }

    fn resolve(
        p: &ClientIpPolicy,
        peer: &str,
        xff: &[&str],
        header: Option<&str>,
    ) -> Option<IpAddr> {
        resolve_client(p, Some(ip(peer)), xff, header)
    }

    #[test]
    fn default_policy_uses_the_socket_peer_and_ignores_every_header() {
        let p = ClientIpPolicy::default();
        assert_eq!(
            resolve(&p, TRAEFIK, &[VISITOR], Some(OTHER)),
            Some(ip(TRAEFIK))
        );
        assert_eq!(resolve(&p, VISITOR, &[OTHER], None), Some(ip(VISITOR)));
    }

    #[test]
    fn tunnel_path_reads_the_client_header_and_ignores_a_forged_forwarded_for() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&p, TRAEFIK, &[CF_HOST], Some(VISITOR)),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &["198.18.0.1", CF_HOST], Some(VISITOR)),
            Some(ip("198.18.0.1"))
        );
    }

    #[test]
    fn tunnel_path_without_a_client_header_falls_back_to_the_tunnel_host() {
        let p = policy(None);
        assert_eq!(resolve(&p, TRAEFIK, &[CF_HOST], None), Some(ip(CF_HOST)));
        let p = policy(Some("cf-connecting-ip"));
        assert_eq!(resolve(&p, TRAEFIK, &[CF_HOST], None), Some(ip(CF_HOST)));
    }

    #[test]
    fn direct_path_ignores_a_forged_client_header() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&p, TRAEFIK, &[VISITOR], Some(OTHER)),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, VISITOR, &[], Some(OTHER)),
            Some(ip(VISITOR)),
            "untrusted peer"
        );
    }

    #[test]
    fn direct_path_with_a_forged_forwarded_for_keeps_the_rightmost_untrusted_hop() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&p, TRAEFIK, &[OTHER, VISITOR], Some(OTHER)),
            Some(ip(VISITOR))
        );
    }

    #[test]
    fn untrusted_peer_cannot_escape_its_bucket() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&p, VISITOR, &[OTHER, CF_HOST], Some(OTHER)),
            Some(ip(VISITOR))
        );
    }

    #[test]
    fn peer_that_is_a_trusted_proxy_without_headers_is_its_own_client() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(resolve(&p, TRAEFIK, &[], None), Some(ip(TRAEFIK)));
        assert_eq!(resolve(&p, CF_HOST, &[], Some(VISITOR)), Some(ip(VISITOR)));
    }

    #[test]
    fn malformed_headers_never_widen_the_result() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&p, TRAEFIK, &["not-an-ip"], Some(VISITOR)),
            Some(ip(TRAEFIK))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &[VISITOR, "garbage"], None),
            Some(ip(TRAEFIK))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &[CF_HOST], Some("garbage")),
            Some(ip(CF_HOST))
        );
        assert_eq!(resolve(&p, TRAEFIK, &[""], None), Some(ip(TRAEFIK)));
        assert_eq!(resolve(&p, TRAEFIK, &[" , ,"], None), Some(ip(TRAEFIK)));
    }

    #[test]
    fn multiple_forwarded_for_headers_are_read_as_one_list() {
        let p = policy(None);
        assert_eq!(
            resolve(
                &p,
                TRAEFIK,
                &["198.18.0.1", &format!("{VISITOR}, {CF_HOST}")],
                None
            ),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &[&format!("{VISITOR},{OTHER}"), CF_HOST], None),
            Some(ip(OTHER))
        );
    }

    #[test]
    fn hops_with_ports_and_brackets_are_accepted() {
        let p = policy(None);
        assert_eq!(
            resolve(&p, TRAEFIK, &["203.0.113.7:5000"], None),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &["[2001:db8::1]:5000"], None),
            Some(ip("2001:db8::"))
        );
        assert_eq!(
            resolve(&p, TRAEFIK, &["[2001:db8::1]"], None),
            Some(ip("2001:db8::"))
        );
    }

    #[test]
    fn ipv6_visitors_share_a_bucket_per_slash_64() {
        let p = ClientIpPolicy::default();
        let a = resolve(&p, "2001:db8:1:2:aaaa::1", &[], None);
        let b = resolve(&p, "2001:db8:1:2:bbbb::2", &[], None);
        let c = resolve(&p, "2001:db8:1:3::1", &[], None);
        assert_eq!(a, b);
        assert_eq!(a, Some(ip("2001:db8:1:2::")));
        assert_ne!(a, c);
    }

    #[test]
    fn ipv4_stays_exact() {
        let p = ClientIpPolicy::default();
        assert_ne!(
            resolve(&p, "203.0.113.7", &[], None),
            resolve(&p, "203.0.113.8", &[], None)
        );
    }

    #[test]
    fn ipv4_mapped_addresses_are_normalised() {
        let p = policy(Some("CF-Connecting-IP"));
        assert_eq!(
            resolve(&ClientIpPolicy::default(), "::ffff:203.0.113.7", &[], None),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, "::ffff:198.51.100.2", &[VISITOR], None),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(
                &p,
                TRAEFIK,
                &["::ffff:192.0.2.10"],
                Some("::ffff:203.0.113.7")
            ),
            Some(ip(VISITOR))
        );
    }

    #[test]
    fn ipv6_trusted_proxy_ranges_work() {
        let p = ClientIpPolicy::parse(&["2001:db8:ffff::/48".to_string()], None).expect("policy");
        assert_eq!(
            resolve(&p, "2001:db8:ffff:1::5", &[VISITOR], None),
            Some(ip(VISITOR))
        );
        assert_eq!(
            resolve(&p, "2001:db8:fffe::5", &[VISITOR], None),
            Some(ip("2001:db8:fffe::"))
        );
    }

    #[test]
    fn missing_peer_resolves_to_nothing() {
        assert_eq!(
            resolve_client(&ClientIpPolicy::default(), None, &[VISITOR], None),
            None
        );
    }

    #[test]
    fn cidr_parsing_rejects_garbage_and_accepts_empty_entries() {
        for bad in [
            "nope",
            "192.0.2.0/33",
            "2001:db8::/129",
            "192.0.2.0/x",
            "/8",
        ] {
            assert!(
                ClientIpPolicy::parse(&[bad.to_string()], None).is_err(),
                "{bad}"
            );
        }
        let p = ClientIpPolicy::parse(&[String::new(), " 192.0.2.0/24 ".to_string()], Some(" "))
            .expect("policy");
        assert_eq!(p.header(), None);
        assert!(p.is_trusted(ip("192.0.2.99")));
        assert!(!p.is_trusted(ip("192.0.3.1")));
        assert!(ClientIpPolicy::parse(&[], Some("bad header")).is_err());
        assert!(ClientIpPolicy::parse(&["0.0.0.0/0".to_string()], None).is_ok());
    }
}
