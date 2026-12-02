use tauri::{
    menu::{Menu, MenuItem},
    AppHandle, Manager, Url, WebviewUrl, WebviewWindowBuilder,
};
use tauri_plugin_clipboard_manager::ClipboardExt;

pub const COPY_LINK: &str = "copy-link";
pub const CHOOSER_PAGE: &str = "index.html?choose-instance";
pub const SWITCH_SERVER: &str = "switch-server";

pub fn build(app: &AppHandle) -> tauri::Result<Menu<tauri::Wry>> {
    let copy = MenuItem::with_id(
        app,
        COPY_LINK,
        include_str!("../../dist/copy-link.txt").trim(),
        false,
        Some("CmdOrCtrl+L"),
    )?;
    app.manage(copy.clone());
    let switch = MenuItem::with_id(
        app,
        SWITCH_SERVER,
        include_str!("../../dist/switch-server.txt").trim(),
        true,
        None::<&str>,
    )?;

    #[cfg(target_os = "macos")]
    {
        let menu = Menu::default(app)?;
        // The first submenu is the standard macOS application menu.
        let items = menu.items()?;
        let app_menu = items
            .first()
            .and_then(|item| item.as_submenu())
            .expect("default macOS application menu");
        app_menu.insert_items(&[&copy, &switch], 2)?;
        Ok(menu)
    }
    #[cfg(not(target_os = "macos"))]
    {
        let app_menu = tauri::menu::Submenu::with_items(app, "Operately", true, &[&copy, &switch])?;
        Menu::with_items(app, &[&app_menu])
    }
}

fn shareable(url: &Url) -> bool {
    matches!(url.scheme(), "http" | "https")
        && url.username().is_empty()
        && url.password().is_none()
        && url.path() != "/desktop"
        && !url.path().starts_with("/desktop/")
}

fn focused_workspace_link(app: &AppHandle) -> Option<Url> {
    app.webview_windows()
        .into_values()
        .find(|window| {
            window.label().starts_with("workspace-") && window.is_focused().unwrap_or(false)
        })?
        .url()
        .ok()
        .filter(shareable)
}

pub fn update_copy_link(app: &AppHandle) {
    if let Some(item) = app.try_state::<MenuItem<tauri::Wry>>() {
        let _ = item.set_enabled(focused_workspace_link(app).is_some());
    }
}

pub fn copy_link(app: &AppHandle) {
    if let Some(url) = focused_workspace_link(app) {
        if let Err(error) = app.clipboard().write_text(url.as_str()) {
            eprintln!("Could not copy the current link: {error}");
        }
    }
}

pub fn show_chooser(app: &AppHandle) -> tauri::Result<()> {
    if let Some(window) = app.get_webview_window("launcher") {
        window.unminimize()?;
        return window.set_focus();
    }
    let mut config = app
        .config()
        .app
        .windows
        .iter()
        .find(|w| w.label == "launcher")
        .expect("bundled launcher configuration")
        .clone();
    config.url = WebviewUrl::App(CHOOSER_PAGE.into());
    WebviewWindowBuilder::from_config(app, &config)?
        .build()?
        .set_focus()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn allows_workspace_links_and_excludes_desktop_sign_in() {
        for address in [
            "https://app.operately.com/acme/milestones/qa?taskId=example#comment",
            "http://localhost:4000/acme/docs/spec",
        ] {
            assert!(shareable(&Url::parse(address).unwrap()));
        }
        for address in [
            "https://app.operately.com/desktop",
            "https://app.operately.com/desktop/finish?code=private",
            "tauri://localhost/index.html",
            "https://user:password@work.example/acme",
        ] {
            assert!(!shareable(&Url::parse(address).unwrap()));
        }
    }
}
