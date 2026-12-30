# Repository Guidelines

## Project Structure & Module Organization

- Backend (Elixir/Phoenix): `app/` with `lib/` (Elixir code), `config/`, `priv/`, and `test/` (plus `ee/` enterprise code and tests). App-level manifests: `app/mix.exs`, `app/package.json`, `app/vite.config.mjs`.
- Frontend (TypeScript/React): `app/assets/js/` built with Vite; shared UI library in `turboui/` (its own `package.json`, Storybook, and `turboui/AGENTS.md`).
- CLI (TypeScript): `cli/` — the `@operately/operately-cli` package for the external API, with `src/`, `docs/`, and its own `package.json`/`tsconfig.json`. Command catalog is generated from the API (see `make gen.cli.catalog`).
- Desktop: `desktop/` contains the Tauri app for macOS, Windows, and Linux. The bundled launcher selects a server, and a separate webview loads the Operately web UI. See [desktop/README.md](desktop/README.md) for prerequisites, build commands, and smoke tests.
- Docs: `docs/` (developer docs like `dev-env.md`, `architecture.md`, `pull-request-guidelines.md`). Feature specs: `specs/` (numbered design docs, e.g. `0012-operately-mcp.md`) — check here for the intent behind larger features before implementing.
- Tooling: `Makefile` (common tasks), `scripts/` (CI/build helpers), `docker/`, `.agents/skills/` (agent skills).
- Tests and artifacts: `app/test/`, `app/ee/test/`, reports in `app/testreports/`, screenshots in `app/screenshots/`.

## Build, Test, and Development Commands

- Setup dev environment: `make dev.build` (Elixir, app and TurboUI dependencies, Elixir compilation, DB create/migrate).
- Run server: `make dev.server` (Phoenix at http://localhost:4000).
- One-shot tests: `make test` (Elixir + Jest). Targeted: `make test FILE=app/test/some_test.exs` or `make test FILE=assets/js/path.test.ts`.
- Separate suites: `make test.mix` (Elixir), `make test.npm` (Jest), `make test.dialyzer` (types), `make test.tsc.lint` (TS checks).
- Unit tests: `make test.mix.unit` (Elixir unit tests with retry logic).
- Feature tests: `make test.mix.features` (Elixir feature tests with parallel splitting).
- Enterprise tests: `make test.ee` (Enterprise edition tests with retry logic).
- UI lib: `make turboui.build`, `make turboui.test`, `make turboui.storybook`.
- For component workflow, see `turboui/AGENTS.md`.
- CLI: `make cli.build` (compile `cli/`), `make cli.test` (unit tests, alias for `make cli.test.unit`), `make cli.test.e2e` (end-to-end against the app). Keep the CLI command catalog in sync with the API using `make gen.cli.catalog`; `make test.cli.catalog.sync` verifies it.
- Docker image: `make docker.build` (see `Dockerfile.prod`).
- When a production Sentry stack trace points to minified JavaScript, follow [Trace a production JavaScript error](docs/dev-env.md#trace-a-production-javascript-error) to verify the deployed script matches the local build before mapping the frame to the original source.

## Cross-Surface API Changes

- When changing API inputs, validation, or behavior, audit every existing consumer in the same change: the web UI, MCP wrappers, the external API, and the generated CLI catalog.
- Search `app/lib/operately_web/mcp/tools/` for wrappers that call the changed API. Update their input schema, argument mapping, examples, and MCP tests so published tools remain compatible.
- Regenerate the CLI catalog with `make gen.cli.catalog` after API contract changes, inspect the generated command flags, and run `make test.cli.catalog.sync`.
- If a surface intentionally does not expose the changed behavior, document that decision in the implementation summary.

## Coding Style & Naming Conventions 

- Elixir: `mix format` with `app/.formatter.exs` (line_length 200). Modules under `Operately.*`. Tests end with `_test.exs`.
- Always write clean code: work test-first by default, then keep names clear, functions focused, side effects explicit, control flow shallow, and error handling useful.
- Preserve declaration-style macro calls without parentheses where that is the established local convention, especially `object`, `field`, and `field?` declarations in TurboConnect types, API `inputs`/`outputs` blocks, and Ecto schemas. For example, keep `field :company, :company` and `object :task do ... end` in that form. Follow the surrounding declarations when adding new ones.
- Other macro calls follow their established local style. Parentheses are appropriate for expression-style calls such as `gettext(...)`, `ngettext(...)`, and `list_of(...)`, including nested calls, and for declarations already written as `primitive(...)` or `enum(...)`. Do not flag or rewrite a call solely because it is a macro with parentheses.
- Agents should not format Elixir code beyond the scope of the requested change or bug fix; only format the lines directly related to the current work.
- TypeScript/JS: Prettier (`printWidth: 120`, `trailingComma: all`). Check: `npm --prefix app run prettier:check`; fix: `make js.fmt.fix`.
- Frontend backend requests use TanStack Query. Follow the **tanstack-query** skill (`.agents/skills/tanstack-query/SKILL.md`). New pages, loaders, and mutations must use generated `*Query` / `*MutationOptions` helpers. When changing an existing page or feature, migrate that surface's API calls to TanStack in the same change.
- Check the declared type before adding presence checks. Do not assert fields that are already non-nullable (for example, `Company.id`, `Company.name`, `Company.__typename`, or `Account.fullName`). For values that may be `null` or `undefined`, prefer safe handling when the feature can continue correctly: `company.admins ?? []` for optional lists, `permissions?.canCreateSpace ?? false` for permissions, or `if (!generalSpace) return null` only when hiding that component is valid. Use `assertPresent(value, message)` only when the value may be absent, is essential to the operation, and has no safe fallback; prefer it over an inline null check that throws. Do not use the non-null assertion operator (`!`) to bypass nullable types.
- Locale-aware formatting: do not hard-code `"en-US"` or manually format user-facing dates, times, or numbers. Use shared formatting helpers and keep timezone, locale, and explicit display preferences as separate concerns. Timezone controls which local time is shown; locale/preferences control how dates, times, and numbers are displayed. Use TurboUI `FormattedTime` everywhere: import from `turboui` and spread `useFormattedTimePreferences()` from `@/hooks/useFormattedTimePreferences` (reads `TimezoneContext`). TurboUI page components (e.g. `TaskPage`, `GoalPage`, `WorkMapPage`) require `formattedTimePreferences` on their props; bridge pages pass the hook result through. Do not hard-code `"en-US"` inside date/time rendering.
- Components and pages: PascalCase for React components; filenames `ComponentName.tsx`. Tests: `*.test.ts(x)`.
- TurboUI component architecture and patterns: `turboui/AGENTS.md`.

## Internationalization

- Use the [internationalization skill](.agents/skills/internationalization/SKILL.md) for copy/translation changes and adding languages. Its [new-language reference](.agents/skills/internationalization/references/adding-a-language.md) defines the glossary-first workflow.
- **Hardcoded system-authored, user-visible text is forbidden.** All new or changed copy must use the shared translation infrastructure, include translations for every supported language, and regenerate catalogs and resources in the same PR.
- This covers app/shared UI, tooltips, accessibility labels, validation and errors, notifications, activity feeds, exports, server-rendered pages, and email subjects and HTML/plain-text bodies.
- Follow [docs/internationalization.md](docs/internationalization.md) and its linked language glossaries. Use complete sentences, named placeholders, language-aware plurals, and the shared `Trans` adapter for rich frontend text. Escape user content and translate activity presentation at render time, not stored payloads.
- User-authored content, machine identifiers/protocol fields, developer-only diagnostics/logs, and proper names that need no translation are exceptions. Diagnostics displayed to users require translated presentation.
- Edit translations in PO files and run `make gen.i18n`; never edit generated JSON manually. Runtime English fallback is a safeguard, not a substitute for translations.

## UI Pattern Checklist

- When a request references an existing screen, component, or screenshot, inspect that source in the repo before coding. Reuse its structure, typography, and spacing verbatim unless the user explicitly requests something different.
- Treat screenshots as canonical references: find the implementation they depict (e.g., ProjectPage headers, Milestone cards) and mirror that implementation rather than improvising.
- Before writing JSX for new or changed UI, inventory the required controls and interaction patterns, then search TurboUI exports and existing usages for matching components.
- Use existing TurboUI components when they exist. Do not hand-roll inputs, buttons, selects, textareas, links, modals, or validation markup unless you are implementing a TurboUI primitive or no suitable primitive exists.
- Treat hand-rolling an interactive control when a TurboUI equivalent exists as a P2 architecture issue during review.
- In the implementation summary, list the TurboUI primitives reused. For each remaining raw interactive element, briefly explain why no existing component was suitable.

## Activity System Guidelines

Activities are the event log of the application. When significant actions happen (e.g., creating a project, updating a goal), an activity record is created. Activities power the activity feed, notifications, and audit logs. Creating a new activity requires implementing five components across backend and frontend.

### Activity Components

1. **Content Handler** (`app/lib/operately/activities/content/[action_name].ex`): Embedded Ecto schema defining activity data structure
2. **Notification Handler** (`app/lib/operately/activities/notifications/[action_name].ex`): Determines who receives notifications
3. **Type Definition** (`app/lib/operately_web/api/types.ex`): GraphQL type for the activity content
4. **Serializer** (`app/lib/operately_web/api/serializers/activity_content/[action_name].ex`): Converts content to API format
5. **Feed Handler** (`app/assets/js/features/activities/[ActionName]/index.tsx`): Renders the activity in UI

**Examples:** See `project_created`, `goal_created`, `project_champion_updating` for reference implementations of all components.

### Creating Activities

Activities are inserted in operations using `Activities.insert_sync/4` within an `Ecto.Multi` transaction.

**Example:** `app/lib/operately/operations/project_creation.ex:171-177`

### Content Handler

Embedded Ecto schema with `use Operately.Activities.Content`. Module name is PascalCase (e.g., `project_created` → `ProjectCreated`). Use `belongs_to` with `type: :string` for IDs. Implement `changeset/1` and `build/1`.

**Examples:** `app/lib/operately/activities/content/{project_created,goal_created,space_added}.ex`

### Type Definition

Add `object :activity_content_[action_name]` to `app/lib/operately_web/api/types.ex`. Use `field` for required, `field?` for optional. Keep these `object`, `field`, and `field?` declarations without parentheses.

**Examples:** Search for `activity_content_` in `app/lib/operately_web/api/types.ex`

### Serializer

Implement `OperatelyWeb.Api.Serializable` protocol. Access content with string keys, use `Serializer.serialize/2` for nested objects with `level`, return map with atom keys.

**Examples:** `app/lib/operately_web/api/serializers/activity_content/{project_created,goal_closing}.ex`

### Feed Handler

Implement `ActivityHandler` interface in `app/assets/js/features/activities/[ActionName]/index.tsx`. Import type from `@/api`, add proper null guards (never use `!`), check `page` parameter for context-aware rendering. Register in `index.tsx`: import, add to `DISPLAYED_IN_FEED`, add `.with()` clause.

**Examples:** `app/assets/js/features/activities/{ProjectCreated,GoalCreated,ProjectChampionUpdating}/index.tsx`

## Data Migration Guidelines

- Data migrations in `app/lib/operately/data` should not depend on application modules such as `Operately.Goals.Goal` or `Operately.Activities.Activity`. Define minimal inline module structs/functions within the migration that include only the fields and helpers required; this keeps the migration stable even if the real modules change later (see `app/lib/operately/data/change_082_populate_goal_description_changed_activity_goal_name.ex` and `app/lib/operately/data/change_080_create_subscriptions_list_for_tasks.ex` for reference).

```elixir
# ❌ DON'T: referencing application modules directly inside migrations
defmodule Operately.Data.Change155MyMigration do
  alias Operately.Repo
  alias Operately.Activities.Activity

  def run do
    from(a in Activity, where: a.action == "task_description_change")
    |> Repo.update_all(set: [content: %{}])
  end
end

# ✅ DO: declare minimal inline structs/modules needed by the migration
defmodule Operately.Data.Change155MyMigration do
  alias Operately.Repo
  alias __MODULE__.Activity

  def up do
    from(a in Activity, where: a.action == "task_description_change")
    |> Repo.update_all(set: [content: %{}])
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :action, :string
      field :content, :map
    end
  end
end
```

## Testing Guidelines

For writing, organizing, and running tests, use the **writing-tests** skill
(`.agents/skills/writing-tests/SKILL.md`).

- Keep new coverage proportionate to the change. Each test must protect a credible regression that existing coverage does not catch. Test shared behavior at its owning component or module; add handler or page-context cases only for distinct behavior or integration risks. Follow the skill's guidance on fixtures and test boundaries.
- When testing behavior or page state, assert stable outcomes, semantic state, or `data-test-id` selectors instead of exact UI copy. Assert exact text only when the wording itself is the behavior under test; do not use user-facing prose as a proxy for application state.

### Feature Test Notes

- Default targeted run: `make test FILE=app/test/features/some_test.exs`.
- For CI-equivalent feature debugging: `make test.build`, then
  `./devenv bash -c 'cd app && CI=true mix test test/features/some_test.exs'`
  (pass `CI=true` explicitly; empty `CI=` in `.env` is not enough). Without
  Vite on `:4005`, non-CI Wallaby runs can load a blank page.
- Screenshots: host `screenshots/` → container `/tmp/screenshots`.
- Port 4002 stuck after a killed run: find/kill leftover `beam`/`mix test` in
  the container via `./devenv bash -c "ps -ef | grep ..."`.

## Commit & Pull Request Guidelines

- DCO required: all commits must be signed off. Agents should always use `git commit -s` or `git commit --signoff` when committing. Example: `git commit -s -m "feat: add goal editor"` (see `docs/commit_sign-off.md`).
- PR title format enforced: `feat: ...`, `fix: ...`, `chore: ...`, or `docs: ...` (checked by `scripts/pr-name-check`).
- PRs should include: concise summary of changes in ASD-STE100 Simplified Technical English, screenshots for UI changes, migration notes if DB changes, and linked issues.
- Screenshots captured for review are temporary artifacts. Attach them to the PR or link to them through an available artifact service; do not commit them to the repository. If no attachment or artifact route is available, explain that limitation in the PR.

## Security & Configuration Tips

- Local env: run `make dev.seed.env` to scaffold `.env` and certs. Never commit secrets.
- Use `./devenv` wrapper (Docker-based) for consistent tooling and DB.

## Cursor Cloud-specific instructions

The entire dev environment runs inside Docker via the `./devenv` wrapper (docker-in-docker). Standard build/run/test commands live in the `Makefile` and `docs/dev-env.md`; the notes below only cover non-obvious caveats for this environment.

- **Docker daemon**: the VM has no systemd, so `dockerd` is launched directly (the startup/update script starts it in the background and `chmod 666 /var/run/docker.sock`). If `docker ps` fails with a socket/permission error, run `sudo chmod 666 /var/run/docker.sock`; if the daemon is not running, start it with `sudo bash -c 'nohup dockerd >/tmp/dockerd.log 2>&1 &'`.
- **Bring up containers**: only `db` and `pgweb` have `restart: always`, so they auto-start when `dockerd` starts. Run `./devenv up` to start the remaining services. It includes `s3mock` for S3 worktrees and CI. Compose project name is `workspace` (containers like `workspace-app-1`, `workspace-db-1`).
- **Refresh deps after pulling**: rerun `make dev.build` if `mix.lock`, `package-lock.json` or migrations changed. It installs dependencies, compiles Elixir and prepares the development database. `mix test` prepares the test database on demand. The app uses TurboUI source directly. Run `make turboui.build` separately for the distributable package.
- **Run the app**: `make dev.server` (Phoenix at http://localhost:4000, Vite watcher at :4005). It runs `iex -S mix phx.server`, so run it in a background/tmux session.
- **First-run onboarding (fastest hello-world)**: visit `http://localhost:4000/setup` to create the first company + admin account in one form (company name, full name, title, email, password ≥12 chars with upper/lower/number). No email code is needed for this path.
- **Email signup/login code**: `ALLOW_LOGIN_WITH_EMAIL`/`ALLOW_SIGNUP_WITH_EMAIL` are enabled by `dev.seed.env`. In dev, email delivery is always treated as "configured", and the 6-character activation code is stored in the DB rather than shown in the UI. MailHog's UI is NOT published to the host (the `mailhog` service defines no host ports), so fetch codes from Postgres: `docker exec workspace-db-1 psql -U postgres -d operately_dev -c "SELECT email, code FROM email_activation_codes ORDER BY inserted_at DESC LIMIT 5;"`.
- **Inspect dev data**: `docker exec workspace-db-1 psql -U postgres -d operately_dev -c '<SQL>'` (dev DB is `operately_dev`, test DB is `operately_test`; password `keyboard-cat`).
