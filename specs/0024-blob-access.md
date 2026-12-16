# Blob Access

Files inherit the current permissions of the resources that contain them. Keep existing URLs and apply the same rules to local storage and S3. [OPER-271](https://app.superplane.com/operately-fpf7ev/workspaces/oper-ubezgzw4/task/271) · [OPER-335](https://app.superplane.com/operately-fpf7ev/workspaces/oper-ubezgzw4/task/335)

## Attachment model

Reuse existing references for files, previews, template files, avatars and company transfers. For rich text, add `blob_attachments` with a unique `(blob_id, resource_type, resource_id)` and an index on the resource. Store each [document version](0016-document-version-history.md) as a separate parent. Resolve permissions at read time.

## Write rules

Enforce these rules in shared backend operations across web, API, MCP and CLI. Use `RichContent.find_blob_ids/1` to reconcile attachments in the same transaction as each content change.

- **First attachment.** Require permission to write the destination. Atomically claim a fresh, completed upload from the same person and company. Only the uploader can preview it before attachment. Removing the last reference never makes a file fresh again.
- **Edits.** Preserve existing attachments regardless of uploader. Remove the relationship when the last occurrence leaves that resource. Reject arbitrary reuse of existing blobs.
- **Copies and restores.** Authorize the source and destination before carrying verified attachments into folder copies, templates, new projects or restored versions. Remap and validate references during company imports.

## Download rules

- **Private.** Before issuing a signed URL, require the signed-in account to have active membership and read access to at least one live parent. Apply the parent's own rules for comments, drafts and history. Support sessions grant no additional access. Preserve avatar visibility and transfer ownership rules.
- **Public.** Sharing a document includes its verified attachments. Validate them when enabling sharing and on subsequent edits. On every request, require an active share link and a verified attachment in that document's current published body. Continue proxying bytes. Links, comments and historical versions grant no public access.
- **Denial.** Return 404 without file bytes or a storage URL. Never fall back to company membership alone.

## PR sequence

| PR | Scope and acceptance |
| --- | --- |
| 1. Attachment schema **(resolved)** [#6154](https://github.com/operately/operately/pull/6154) | Add `blob_attachments` and track fresh uploads separately from legacy files. |
| 2. Attachment writes **(resolved)** | Cover all rich-text writers, copies, restores and imports. Test concurrent claims, edits by another author, removal and rollback. |
| 3. Backfill **(resolved)** | Link existing rich-text references to completed legacy uploads in the same company. Commit each batch independently. Retries scan all resources and skip existing links. Test reruns and concurrent edits. |
| 4. Private downloads **(resolved)** | Enforce parent access on `/blobs/:id`. Test both storage providers, shared files, revoked access, deleted parents and cross-company denial. |
| 5. Public attachments | Enforce document-specific checks. Test valid sharing, removed attachments, unverified legacy references, history and link revocation. |
| 6. Lazy loading in rich text | Use `loading="lazy"` for images and `preload="none"` for videos. Verify that offscreen images load as they approach the viewport and videos load on playback. Keep other files on demand. |
