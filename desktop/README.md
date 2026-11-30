# Operately desktop

The Tauri desktop client connects to an Operately server that includes the [desktop sign-in routes](https://github.com/operately/operately/pull/5892). On first launch, choose **Continue with Operately Cloud** or **Use a custom URL**. Later launches open the saved instance automatically. Open **Operately → Switch server…** to choose another server. Closing the chooser keeps the current workspace open. You can also start the executable with `--choose-instance`. Custom addresses accept HTTPS, or HTTP on loopback for local development.

## Run locally

Install the [Tauri prerequisites](https://v2.tauri.app/start/prerequisites/) for your operating system, Rust stable, and Node.js. From this directory:

```sh
npm ci
npm run dev
```

For a local Operately instance, run the server with `make dev.server` from the repo root and enter `http://localhost:4000` under **Use a custom URL**. Choose **Sign in with your browser**, sign in using the methods enabled on the instance, and confirm the account. The browser returns approval through a temporary loopback listener. The server binds approval to the initiating webview and exchanges it for a persistent Phoenix session. An unused approval expires after two minutes.

## Check the milestone

1. Start the client on a fresh profile. Choose an instance, sign in through the default browser, and confirm that the desktop window opens your company.
2. Open a task, paste a clipboard image into its description, and save. Reopen the task and check that the image loads.
3. Quit the app. Relaunch it. Check that the remembered instance opens automatically and you can reopen the task without signing in again.
4. Sign out in the app, quit, and relaunch. The app should request sign-in again.

## Build

`npm run build` creates native bundles under `src-tauri/target/release/bundle/`. The **Desktop builds** GitHub Actions workflow tests and packages a universal macOS DMG, a Windows x64 NSIS installer, and Linux x64 packages for Debian/Ubuntu, Fedora, and Arch on native runners. The Linux packages use the system WebKitGTK runtime for the editor and clipboard. Download the installers from that run's artifacts. These are development builds without production signing, notarization, or automatic updates.
