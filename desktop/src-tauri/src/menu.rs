use tauri::{
    menu::{Menu, MenuItem, Submenu},
    AppHandle, Manager, WebviewUrl, WebviewWindowBuilder,
};

pub const CHOOSER_PAGE: &str = "index.html?choose-instance";
pub const SWITCH_SERVER: &str = "switch-server";

pub fn build(app: &AppHandle) -> tauri::Result<Menu<tauri::Wry>> {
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
        app_menu.insert(&switch, 2)?;
        Ok(menu)
    }
    #[cfg(not(target_os = "macos"))]
    {
        let app_menu = Submenu::with_items(app, "Operately", true, &[&switch])?;
        Menu::with_items(app, &[&app_menu])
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
