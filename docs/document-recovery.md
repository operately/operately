# Document recovery

When you edit a document in Docs & Files, the editor saves your title and rich text privately. Use **Save Changes** or **Publish Now** when you want to update the shared document. Autosave does not send notifications or create versions.

## Recovering work

Open the same document for editing with the same account. Each existing document has its own private copy of your edits.

For an unfinished new document, choose **New Document** anywhere in the same resource hub. You have one unfinished copy per space, project, or goal hub. If you start in folder A and restore in folder B, the document is created in folder B when you save it.

If you have unsaved edits, the editor asks whether to restore them and shows when they were last autosaved. Closing the tab without choosing keeps the copy for later.

- **Restore my edits** loads your private copy into the editor. If someone changed the shared document, review your edits before saving.
- **Discard my edits** opens the current document or a blank new document. A successful save or discard clears the corresponding copy. If cleanup fails, the editor may offer it again.
- If another tab or browser autosaved different edits, compare the times shown for this browser and the server before choosing which edits to keep. If the shared document also changed, the editor asks separately before restoring the server copy.

To continue on another device, allow a few seconds for autosave while connected. If your edits are saved only in this browser, reconnect in the same browser profile. The editor retries while open. If autosave is unavailable, copy your work elsewhere before leaving.

## Storage

The editor writes pending changes to browser storage, then sends the latest snapshot to the server about every two seconds during continuous typing. Acknowledged snapshots are removed from browser storage. Anyone with access to a shared browser profile can read local storage. Use separate profiles on shared devices.

Server copies belong to one person and either an existing document or a resource hub. The server checks edit or create access on each request and accepts up to 4 MiB per copy. A stale revision cannot overwrite or delete a newer copy. Copies persist until replaced, cleared or removed through a cascading database deletion. Account for these copies when setting database backup and retention policies.

Pending uploads and notification recipients are outside the snapshot. Legacy local rich-text drafts have no reliable account identifier, so the editor leaves those entries untouched.
