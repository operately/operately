use std::io;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tauri::{Url, WebviewWindow};
use tiny_http::{Header, Method, Response, Server};

const LOGIN_TIMEOUT: Duration = Duration::from_secs(900);

fn valid_token(value: &str) -> bool {
    value.len() == 43
        && value
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, b'-' | b'_'))
}

// A second attempt supersedes an outstanding browser tab, including after a page reload.
pub fn start(window: WebviewWindow, url: Url, attempts: Arc<AtomicUsize>) {
    let attempt = attempts.fetch_add(1, Ordering::SeqCst) + 1;
    std::thread::spawn(move || {
        let is_current = || attempts.load(Ordering::SeqCst) == attempt;
        let result = receive_approval(&url, is_current, |authorize| {
            open::that_detached(authorize.as_str())
        });
        if !is_current() {
            return;
        }
        let mut finish = url.join("/desktop/finish").expect("instance URL");
        if let Ok(code) = result {
            finish.query_pairs_mut().append_pair("code", &code);
        }
        let _ = window.navigate(finish);
        let _ = window.set_focus();
    });
}

fn receive_approval(
    url: &Url,
    is_current: impl Fn() -> bool,
    open_browser: impl FnOnce(&Url) -> io::Result<()>,
) -> io::Result<String> {
    let challenge = url
        .query_pairs()
        .find(|(name, _)| name == "challenge")
        .map(|(_, value)| value.into_owned())
        .filter(|value| valid_token(value))
        .ok_or_else(|| io::Error::other("invalid login challenge"))?;
    let listener = Server::http(("127.0.0.1", 0)).map_err(io::Error::other)?;
    let port = listener.server_addr().to_ip().expect("TCP listener").port();
    let mut authorize = url.join("/desktop/authorize").expect("instance URL");
    authorize
        .query_pairs_mut()
        .append_pair("challenge", &challenge)
        .append_pair("port", &port.to_string());
    if url
        .query_pairs()
        .any(|(key, value)| key == "intent" && value == "signup")
    {
        authorize.query_pairs_mut().append_pair("intent", "signup");
    }
    if let Some((_, recipient)) = url.query_pairs().find(|(key, _)| key == "recipient") {
        authorize
            .query_pairs_mut()
            .append_pair("recipient", &recipient);
    }
    open_browser(&authorize)?;

    let callback = format!("/operately/{challenge}?code=");
    let done = url.join("/desktop/done").expect("instance URL");
    let deadline = Instant::now() + LOGIN_TIMEOUT;
    while is_current() && Instant::now() < deadline {
        let Some(request) = listener.recv_timeout(Duration::from_secs(1))? else {
            continue;
        };
        let code = request
            .url()
            .strip_prefix(&callback)
            .filter(|value| valid_token(value));
        if request.method() != &Method::Get || code.is_none() {
            request.respond(Response::empty(404))?;
            continue;
        }
        let code = code.expect("validated callback").to_owned();
        let redirect = Response::empty(303)
            .with_header(Header::from_bytes("Location", done.as_str()).expect("URL header"))
            .with_header(Header::from_bytes("Referrer-Policy", "no-referrer").unwrap())
            .with_header(Header::from_bytes("Cache-Control", "no-store").unwrap());
        request.respond(redirect)?;
        return Ok(code);
    }
    Err(io::Error::new(
        io::ErrorKind::TimedOut,
        "browser sign-in expired",
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    use std::net::TcpStream;

    #[test]
    fn browser_approval_returns_to_the_selected_instance() {
        let challenge = "a".repeat(43);
        let code = "b".repeat(43);
        let start = Url::parse(&format!(
            "https://work.example/desktop/browser?challenge={challenge}&intent=signup&recipient=opaque-reference"
        ))
        .unwrap();
        let mut pending_browser = None;
        let returned = receive_approval(&start, || true, |authorize| {
            assert_eq!(authorize.origin(), start.origin());
            assert_eq!(authorize.path(), "/desktop/authorize");
            assert!(authorize.query_pairs().any(|(k, v)| k == "intent" && v == "signup"));
            assert!(authorize.query_pairs().any(|(k, v)| k == "recipient" && v == "opaque-reference"));
            let port: u16 = authorize.query_pairs().find(|(name, _)| name == "port").unwrap().1.parse().unwrap();
            let mut browser = TcpStream::connect(("127.0.0.1", port))?;
            browser.set_read_timeout(Some(Duration::from_secs(5)))?;
            write!(browser, "GET /operately/{challenge}?code={code} HTTP/1.0\r\nHost: 127.0.0.1:{port}\r\n\r\n")?;
            pending_browser = Some(browser);
            Ok(())
        }).unwrap();
        assert_eq!(returned, code);
        let mut response = String::new();
        std::io::Read::read_to_string(&mut pending_browser.unwrap(), &mut response).unwrap();
        assert!(response.contains("Location: https://work.example/desktop/done"));
    }
}
