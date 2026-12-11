use std::{
    fs,
    path::PathBuf,
    sync::Mutex,
    time::{Duration, Instant},
};

use tauri::{AppHandle, Emitter, EventTarget, Manager, Url};
use tauri_plugin_deep_link::DeepLinkExt;

use crate::{connect_workspace, instance_url};

const CLOUD_ORIGIN: &str = "https://app.operately.com";
const TRUSTED_INSTANCE_FILE: &str = "deep-link-instance";

#[derive(Default)]
pub struct State {
    pub workspace: tokio::sync::Mutex<()>,
    last_link: Mutex<Option<(Url, Instant)>>,
    pending_approval: Mutex<Option<WorkspaceLink>>,
}

#[derive(Debug)]
struct WorkspaceLink {
    instance: Url,
    destination: Url,
}

impl WorkspaceLink {
    fn parse(link: &Url) -> Option<Self> {
        if link.scheme() != "operately"
            || link.host_str() != Some("open")
            || link.port().is_some()
            || !link.username().is_empty()
            || link.password().is_some()
            || !matches!(link.path(), "" | "/")
            || link.fragment().is_some()
        {
            return None;
        }

        let (mut origin, mut destination, mut recipient) = (None, None, None);
        for (key, value) in link.query_pairs() {
            let field = match key.as_ref() {
                "origin" => &mut origin,
                "destination" => &mut destination,
                "recipient" => &mut recipient,
                _ => return None,
            };
            if field.replace(value).is_some() {
                return None;
            }
        }

        let instance = instance_url(origin?.as_ref()).ok()?;
        let path = destination?;
        if !path.starts_with('/')
            || path.starts_with("//")
            || path.len() > 4096
            || path
                .bytes()
                .any(|byte| byte <= b' ' || byte == b'\\' || byte == 127)
        {
            return None;
        }
        let mut destination = instance.join("/desktop/open").ok()?;
        destination
            .query_pairs_mut()
            .append_pair("destination", path.as_ref());
        if let Some(recipient) = recipient {
            if recipient.is_empty() || recipient.len() > 512 {
                return None;
            }
            destination
                .query_pairs_mut()
                .append_pair("recipient", recipient.as_ref());
        }

        Some(Self {
            instance,
            destination,
        })
    }
}

pub fn listen(app: &AppHandle) -> tauri_plugin_deep_link::Result<()> {
    let running_app = app.clone();
    app.deep_link()
        .on_open_url(move |event| receive(&running_app, event.urls()));
    if let Some(urls) = app.deep_link().get_current()? {
        receive(app, urls);
    }
    Ok(())
}

fn receive(app: &AppHandle, urls: Vec<Url>) {
    let state = app.state::<State>();
    for link in urls {
        let Some(workspace_link) = WorkspaceLink::parse(&link) else {
            continue;
        };

        {
            let mut last = state.last_link.lock().expect("deep link state");
            if last
                .as_ref()
                .is_some_and(|(url, when)| *url == link && when.elapsed() < Duration::from_secs(1))
            {
                continue;
            }
            *last = Some((link, Instant::now()));
        }

        let app = app.clone();
        tauri::async_runtime::spawn(async move {
            open(&app, workspace_link).await;
        });
    }
}

async fn open(app: &AppHandle, link: WorkspaceLink) {
    let state = app.state::<State>();
    let _workspace = state.workspace.lock().await;
    let existing = app.webview_windows().into_values().find(|window| {
        window.label().starts_with("workspace-")
            && window
                .url()
                .is_ok_and(|url| url.origin() == link.instance.origin())
    });
    if let Some(window) = existing {
        let _ = window.navigate(link.destination);
        let _ = window.show();
        let _ = window.unminimize();
        let _ = window.set_focus();
        return;
    }
    if !trusted_instance(app, &link.instance) {
        let instance = link.instance.as_str().to_owned();
        *state.pending_approval.lock().expect("pending desktop link") = Some(link);
        let _ = crate::menu::show_chooser(app);
        let _ = app.emit_to(
            EventTarget::webview_window("launcher"),
            "desktop-link-approval-requested",
            instance,
        );
        return;
    }
    if connect_workspace(app, &link.instance, link.destination, None)
        .await
        .is_ok()
    {
        if let Some(launcher) = app.get_webview_window("launcher") {
            let _ = launcher.close();
        }
    }
}

#[tauri::command]
pub fn pending_link_instance(app: AppHandle) -> Option<String> {
    app.state::<State>()
        .pending_approval
        .lock()
        .expect("pending desktop link")
        .as_ref()
        .map(|link| link.instance.as_str().to_owned())
}

pub fn approved_destination(app: &AppHandle, instance: &Url) -> Option<Url> {
    app.state::<State>()
        .pending_approval
        .lock()
        .expect("pending desktop link")
        .as_ref()
        .filter(|link| link.instance == *instance)
        .map(|link| link.destination.clone())
}

pub fn complete_approval(app: &AppHandle, destination: &Url) {
    let state = app.state::<State>();
    let mut pending = state.pending_approval.lock().expect("pending desktop link");
    if pending
        .as_ref()
        .is_some_and(|link| link.destination == *destination)
    {
        pending.take();
    }
}

pub fn remember_instance(app: &AppHandle, instance: &Url) -> std::io::Result<()> {
    let path =
        trust_file(app).ok_or_else(|| std::io::Error::other("app data directory unavailable"))?;
    fs::create_dir_all(path.parent().expect("instance file parent"))?;
    fs::write(path, instance.as_str())
}

fn trusted_instance(app: &AppHandle, instance: &Url) -> bool {
    let cloud = instance_url(CLOUD_ORIGIN).expect("valid cloud origin");
    let saved = trust_file(app).and_then(|path| fs::read_to_string(path).ok());
    cloud.origin() == instance.origin()
        || saved
            .as_deref()
            .and_then(|url| instance_url(url).ok())
            .as_ref()
            == Some(instance)
}

fn trust_file(app: &AppHandle) -> Option<PathBuf> {
    app.path()
        .app_data_dir()
        .ok()
        .map(|directory| directory.join(TRUSTED_INSTANCE_FILE))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preserves_the_destination_and_recipient_without_changing_the_instance() {
        let mut link = Url::parse("operately://open").unwrap();
        link.query_pairs_mut()
            .append_pair("origin", CLOUD_ORIGIN)
            .append_pair(
                "destination",
                "/company/tasks/one?tab=activity&taskId=selected#comment-123",
            )
            .append_pair("recipient", "opaque");
        let link = WorkspaceLink::parse(&link).unwrap();
        assert_eq!(link.destination.path(), "/desktop/open");
        assert_eq!(link.destination.origin(), link.instance.origin());
        let mut fields = link.destination.query_pairs();
        assert_eq!(
            fields.next().unwrap().1,
            "/company/tasks/one?tab=activity&taskId=selected#comment-123"
        );
        assert_eq!(fields.next().unwrap().1, "opaque");
    }

    #[test]
    fn rejects_ambiguous_arguments_and_external_destinations() {
        for link in [
            "operately://open?origin=https://work.example&destination=//elsewhere.example",
            "operately://open?origin=https://work.example&destination=/page&destination=/other",
            "operately://open?origin=https://work.example&destination=/page&unexpected=1",
            "operately://open?origin=http://work.example&destination=/page",
            "operately://user@open?origin=https://work.example&destination=/page",
        ] {
            assert!(
                WorkspaceLink::parse(&Url::parse(link).unwrap()).is_none(),
                "{link}"
            );
        }
    }
}
