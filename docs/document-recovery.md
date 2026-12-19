# Document recovery

When you edit a document in Docs & Files, the editor saves your title and rich text privately. Use **Save Changes** or **Publish Now** when you want to update the shared document. Autosave does not send notifications or create versions.

![The editor shows Private copy saved above the title](images/document-recovery.png)

## Recovering work

- Wait for **Private copy saved** before moving to another device. Open the same editor with the same account to continue.
- For an unfinished new document, choose New Document in the same folder or hub. Each destination has one private copy per person.
- If only the browser copy is available, stay in the same browser profile and reconnect. The editor retries while open. If autosave is unavailable, copy your work elsewhere before leaving.
- When the browser and server hold different edits, the editor identifies which copy you are reviewing. Discarding the browser copy keeps the server copy. If the shared document also changed, you get a separate choice about the server copy.
- If the document changed, review the shared version before choosing whether to restore your edits. Restoring replaces the text in your editor. Other people see changes only after you explicitly save.
- A successful save or explicit discard clears the corresponding copy. A failed cleanup request can leave an older copy available on the next visit.

## Storage

The editor writes pending changes to browser storage, then sends the latest snapshot to the server about every two seconds during continuous typing. Acknowledged snapshots are removed from browser storage. Anyone with access to a shared browser profile can read local storage. Use separate profiles on shared devices.

Server copies are scoped to a person and document or creation destination. The server checks edit or create access on each request and accepts up to 4 MiB per copy. A stale revision cannot overwrite or delete a newer copy. Copies persist until replaced, cleared or removed through a cascading database deletion. Account for these copies when setting database backup and retention policies.

Pending uploads and notification recipients are outside the snapshot. Legacy local rich-text drafts have no reliable account identifier, so the editor leaves those entries untouched.
