#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod browser_login;
mod menu;

use std::sync::{
    atomic::{AtomicUsize, Ordering},
    Arc,
};
use tauri::{
    webview::{NewWindowResponse, PageLoadEvent},
    Listener, Manager, Url, WebviewUrl, WebviewWindow, WebviewWindowBuilder,
};

fn instance_url(input: &str) -> Result<Url, &'static str> {
    let url = Url::parse(input.trim()).map_err(|_| "invalid_url")?;
    let loopback = matches!(url.host_str(), Some("localhost" | "127.0.0.1" | "[::1]"));
    let secure = url.scheme() == "https" || (url.scheme() == "http" && loopback);
    if !secure
        || url.host().is_none()
        || !url.username().is_empty()
        || url.password().is_some()
        || url.path() != "/"
        || url.query().is_some()
        || url.fragment().is_some()
    {
        return Err("invalid_url");
    }
    Ok(url)
}

fn open_link(url: &Url) {
    if matches!(url.scheme(), "http" | "https")
        && url.username().is_empty()
        && url.password().is_none()
    {
        let _ = open::that_detached(url.as_str());
    }
}

// A finished load can also be a webview network error or an HTTP error page.
fn check_workspace_document(window: &WebviewWindow, loaded: &tokio::sync::mpsc::Sender<bool>) {
    let reply = loaded.clone();
    let check = window.eval_with_callback(
        r#"Boolean(document.querySelector('a[href^="/desktop/browser?"]') || window.appConfig?.account?.id)"#,
        move |value| {
            let _ = reply.try_send(value == "true");
        },
    );
    if check.is_err() {
        let _ = loaded.try_send(false);
    }
}

#[tauri::command]
async fn connect(launcher: WebviewWindow, address: String) -> Result<(), &'static str> {
    let app = launcher.app_handle();
    let instance = instance_url(&address)?;
    let start = instance.join("/desktop").expect("instance URL");
    let origin = instance.origin();
    let navigation_app = app.clone();
    let attempts = Arc::new(AtomicUsize::new(0));

    static NEXT_WORKSPACE: AtomicUsize = AtomicUsize::new(0);
    let previous = app
        .webview_windows()
        .into_values()
        .find(|w| w.label().starts_with("workspace-") && w.is_visible().unwrap_or(false));
    let label = format!(
        "workspace-{}",
        NEXT_WORKSPACE.fetch_add(1, Ordering::Relaxed)
    );
    let navigation_label = label.clone();
    let login_attempts = attempts.clone();
    let (loaded, mut result) = tokio::sync::mpsc::channel(1);
    let canceled = loaded.clone();
    let listener = launcher.once("tauri://destroyed", move |_| {
        let _ = canceled.try_send(false);
    });
    let expected_origin = origin.clone();
    let candidate = WebviewWindowBuilder::new(app, label, WebviewUrl::External(start.clone()))
        .visible(false)
        .on_page_load(move |window, page| {
            if page.event() == PageLoadEvent::Finished && window.is_focused().unwrap_or(false) {
                menu::update_copy_link(window.app_handle());
            }
            if loaded.is_closed()
                || page.event() != PageLoadEvent::Finished
                || page.url().origin() != expected_origin
            {
                return;
            }
            check_workspace_document(&window, &loaded);
        })
        .title("Operately")
        .inner_size(1200.0, 850.0)
        .disable_drag_drop_handler()
        .on_navigation(move |url| {
            if url.origin() != origin {
                open_link(url);
                return false;
            }
            match url.path() {
                "/desktop/browser" => {
                    if let Some(window) = navigation_app.get_webview_window(&navigation_label) {
                        browser_login::start(window, url.clone(), attempts.clone());
                    }
                    false
                }
                "/log_in" | "/accounts/auth/google" => {
                    if let Some(window) = navigation_app.get_webview_window(&navigation_label) {
                        let target = start.clone();
                        tauri::async_runtime::spawn(async move {
                            let _ = window.navigate(target);
                        });
                    }
                    false
                }
                _ => {
                    attempts.fetch_add(1, Ordering::SeqCst);
                    true
                }
            }
        })
        .on_new_window(|url, _| {
            open_link(&url);
            NewWindowResponse::Deny
        })
        .build();
    let ready = candidate.is_ok()
        && matches!(
            tokio::time::timeout(std::time::Duration::from_secs(20), result.recv()).await,
            Ok(Some(true))
        );
    launcher.unlisten(listener);
    let window = candidate.map_err(|_| "window_failed")?;
    if !ready || window.show().is_err() {
        let _ = window.destroy();
        return Err("window_failed");
    }
    let _ = window.set_focus();
    window.on_window_event(move |event| {
        if matches!(event, tauri::WindowEvent::Destroyed) {
            login_attempts.fetch_add(1, Ordering::SeqCst);
        }
    });
    if let Some(previous) = previous {
        if previous.destroy().is_err() && app.get_webview_window(previous.label()).is_some() {
            let _ = window.destroy();
            return Err("window_failed");
        }
    }
    Ok(())
}

fn main() {
    let mut context = tauri::generate_context!();
    if std::env::args_os().any(|arg| arg == "--choose-instance") {
        if let Some(launcher) = context
            .config_mut()
            .app
            .windows
            .iter_mut()
            .find(|window| window.label == "launcher")
        {
            launcher.url = WebviewUrl::App(menu::CHOOSER_PAGE.into());
        }
    }

    tauri::Builder::default()
        .plugin(tauri_plugin_clipboard_manager::init())
        .menu(menu::build)
        .on_window_event(|window, event| {
            if matches!(event, tauri::WindowEvent::Focused(true)) {
                menu::update_copy_link(window.app_handle());
            }
        })
        .on_menu_event(|app, event| {
            if event.id() == menu::COPY_LINK {
                menu::copy_link(app);
            } else if event.id() == menu::SWITCH_SERVER {
                // WebView2 window creation must run outside its UI event handler.
                let app = app.clone();
                tauri::async_runtime::spawn(async move {
                    if let Err(error) = menu::show_chooser(&app) {
                        eprintln!("Could not open the server chooser: {error}");
                    }
                });
            }
        })
        .invoke_handler(tauri::generate_handler![connect])
        .run(context)
        .expect("desktop runtime failed");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_instance_origins_and_loopback_development_servers() {
        for address in [
            "https://app.operately.com",
            "https://work.example:8443/",
            "http://localhost:4000",
            "http://[::1]:4000",
        ] {
            assert!(instance_url(address).is_ok(), "{address}");
        }
        for address in [
            "http://work.example",
            "https://user@work.example",
            "https://work.example/path",
            "file:///tmp/index",
            "https://work.example/?redirect=elsewhere",
        ] {
            assert!(instance_url(address).is_err(), "{address}");
        }
    }
}
