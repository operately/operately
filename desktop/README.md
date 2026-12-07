# Operately Desktop

Operately Desktop uses Tauri and the operating system’s webview to display the workspace served by Operately Cloud or a self-hosted server. Self-hosted installations need the [desktop sign-in routes](https://github.com/operately/operately/pull/5892).

## Install a development build

Sign in to GitHub, open a successful **Desktop builds** run for the branch you want to test, and scroll to **Artifacts**. Test artifacts are retained for 14 days. Download the ZIP for your platform and extract it. [Desktop builds on GitHub Actions](https://github.com/operately/operately/actions/workflows/desktop.yml).

| Platform | Artifact | Installation |
| --- | --- | --- |
| macOS, Intel or Apple silicon | `Operately-macOS-universal` | Open the DMG, drag Operately to Applications, and launch it. |
| Windows x64 | `Operately-Windows-x64` | Run the extracted installer, then open Operately from Start. |
| Linux x64 | `Operately-Linux-x64` | In the extracted directory containing your distribution’s package, run `sudo apt install ./*.deb`, `sudo dnf install ./*.rpm`, or `sudo pacman -U ./*.pkg.tar.zst`. Open Operately from your app launcher. |

The builds use development signing settings. macOS can prompt for approval because the app is unnotarized, and Windows can show an unknown publisher. To update, install a newer build for your platform.

## Connect and switch servers

1. Choose **Continue with Operately Cloud**, or select **Use a custom URL** and enter your server’s origin. Use HTTPS for a remote server. HTTP works on loopback for development.
2. Choose **Sign in with your browser**, or **Create an account** if the server allows signup. Sign in and approve the account shown. Return to the desktop window to use your workspace.
3. Quit and relaunch to reopen the saved server. To choose another, open **Operately → Switch server…**. Closing the chooser keeps the current workspace open. You can also start the executable with `--choose-instance`.

## Switch accounts

Open your avatar menu and choose **Add another account**. Approve the account in your browser. If the browser shows a different email, you can sign out in the browser and choose another identity. The desktop keeps its current account while you do this.

After approval, open the avatar menu and select an email to switch. The checkmark marks the active account. **Sign out of this account** removes that account from this device. Accounts are saved separately for each server. The company picker and narrow navigation also have a **Switch account** action.

## Share a page

Open the page you want to share and choose **Operately → Copy link**. You can also press **⌘L** on macOS or **Ctrl+L** on Windows and Linux. Paste the link into a message to share the same page, including the selected task or comment when its ID is in the URL.

## Develop and build locally

Install Node.js, stable Rust, and the [Tauri prerequisites for your OS](https://v2.tauri.app/start/prerequisites/). Run the following on the host from the repository root:

```sh
cd desktop
npm ci
npm run dev
```

To use a local server, start Phoenix with `make dev.server` in another terminal at the repository root and enter `http://localhost:4000` in the chooser. [Development environment setup](../docs/dev-env.md).

The launcher lives in `desktop/launcher/`. Native window management and the browser sign-in callback live in `desktop/src-tauri/src/`. The browser sends approval to a temporary loopback listener. The server binds approval to the initiating webview, expires it after two minutes, and exchanges it for a persistent Phoenix session.

From `desktop/`, run the native tests and build a local installer:

```sh
node prepare.mjs
cargo test --locked --manifest-path src-tauri/Cargo.toml
npm run build
```

Local bundles appear under `src-tauri/target/release/bundle/` by default. To request installers for testing, open **Actions → Desktop builds → Run workflow**, select the branch, and click **Run workflow**. This requires repository write access and the workflow on the default branch. The [desktop workflow](../.github/workflows/desktop.yml) runs the Rust tests on native runners and packages all three platforms, including the Arch archive.

## Smoke test

1. Launch with a fresh profile and sign in. Check that the account you approved in the browser opens in the desktop window.
2. Paste a clipboard image into a test task, save it, and reopen it.
3. Quit and relaunch. Check that the workspace, session, and saved image are available.
4. Use **Switch server…** to try an unavailable server. Close the chooser and verify that your working workspace is still open and the next launch uses the previous server.
5. Open a task within a milestone. Copy the link using the menu and the shortcut. Paste each into a signed-in browser and check that it opens the same task.
6. Switch to a second working server and relaunch to check the new selection. Sign out and confirm the app offers browser sign-in again.
