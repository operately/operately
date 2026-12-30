defmodule Operately.CompanyTransfers.Schema.PolicyRegistry do
  @moduledoc """
  Explicit classification of tables for export/import behavior.

  **All tables must be explicitly classified**

  ## Categories

  1. **Excluded tables** - System tables not exported:
     - `schema_migrations`, `oban_*` - System/infrastructure
     - `company_export_runs`, `company_import_runs` - Transfer metadata
     - `blob_attachments` - Local attachment relationships, rebuilt from validated resources
     - `curated_templates` - Global catalog, not company-owned
     - `document_recoveries` - Private autosaves of unfinished edits
     - `account_restriction_incidents`, `account_restriction_events` - Account-wide restrictions and audit history
     - `accounts_tokens`, `api_tokens`, `cli_auth_sessions`, `email_activation_codes`, `invitation_codes`, `invite_links` - Authentication/invitation tokens
     - `email_change_requests` - Account-level email verification requests
     - `mcp_*` - OAuth grants, tokens, and transport sessions for remote MCP clients
     - `notification_email_batches` - Transient
     - `security_limits`, `system_settings` - Site-wide configuration

  2. **Polymorphic tables** - Tables whose own rows are discovered through a type/id
     reference to already-exported parent rows:
     - `comments` - `entity_type`/`entity_id`
     - `reactions` - `entity_type`/`entity_id`
     - `comment_threads` - `parent_type`/`parent_id`

  3. **Typed reference tables** - Tables that contain a type/id pair which must be
     translated on import, but are discovered some other way during export:
     - `subscription_lists` - `parent_type`/`parent_id`

  4. **Exception tables** - Known special cases deferred from the minimal slice:
     - `activities` - requires separate handling due to serialized references in activity content
     - `notifications` - depends on deferred `activities`, but is not polymorphic itself

  5. **Dependency parent tables** - Referenced by exported rows through normal foreign
     keys, but not company-owned themselves:
     - `accounts` - Shared across companies
     - `subscription_lists`, `subscriptions` - Referenced by multiple entities

     A table can belong to both category 3 and category 5. `subscription_lists` is the
     main example:
     - export discovers it as a dependency parent through `subscription_list_id`
     - import still needs to translate its own `parent_type`/`parent_id`

  6. **Included tables** - Normal company-owned tables to export:
     - Explicitly listed (50+ tables including `companies`, `projects`, `goals`, etc.)
     - **Must be manually maintained** - new tables will cause tests to fail until classified

  ## Key Functions

  - `excluded?/1` - Check if table should be skipped
  - `included?/1` - Check if table is a normal company-owned table
  - `polymorphic?/1` - Check if table uses polymorphic associations
  - `get_polymorphic_config/1` - Get type/id column names
  - `get_type_id_reference_configs/1` - Get type/id columns that need import-time translation
  - `exception?/1` - Check if table is deferred for separate handling
  - `dependency_parent?/1` - Check if table is dependency-only
  - `importable?/1` - Check if package rows may be persisted by the importer

  ## Safety Mechanism

  The explicit `@included_tables` list ensures:
  - New tables added via migrations will cause `Discovery.validate_schema_coverage/0` to fail
  - Developers must explicitly decide: excluded, polymorphic, exception, dependency_parent, or included
  - No tables can be accidentally exported or skipped
  - The list serves as a complete inventory of exportable tables
  """

  @excluded_tables [
    "analytics_accounts",
    "analytics_companies",
    "analytics_activations",
    "schema_migrations",
    "oban_jobs",
    "oban_peers",
    "company_export_runs",
    "company_import_runs",
    "account_restriction_incidents",
    "account_restriction_events",
    "accounts_tokens",
    "api_tokens",
    "billing_limit_breach_alerts",
    "billing_near_limit_alerts",
    "billing_plan_definitions",
    "billing_products",
    "billing_webhook_events",
    "blob_attachments",
    "cli_auth_sessions",
    "company_billing_accounts",
    "curated_templates",
    "document_recoveries",
    "email_activation_codes",
    "email_change_requests",
    "invitation_codes",
    "invite_links",
    "mcp_access_tokens",
    "mcp_authorization_codes",
    "mcp_grants",
    "mcp_refresh_tokens",
    "mcp_registered_clients",
    "mcp_registered_oauth_clients",
    "mcp_sessions",
    "notification_email_batches",
    "search_entries",
    "search_index_runs",
    "security_limits",
    "site_message_companies",
    "site_messages",
    "system_settings"
  ]

  @polymorphic_tables %{
    "comments" => %{
      type_column: "entity_type",
      id_column: "entity_id",
      table_map: %{
        "comment_thread" => "comment_threads",
        "goal_update" => "goal_updates",
        "inline_thread" => "inline_threads",
        "message" => "messages",
        "project_check_in" => "project_check_ins",
        "project_milestone" => "project_milestones",
        "project_retrospective" => "project_retrospectives",
        "project_task" => "tasks",
        "resource_hub_document" => "resource_documents",
        "resource_hub_file" => "resource_files",
        "resource_hub_link" => "resource_links",
        "space_task" => "tasks"
      }
    },
    "reactions" => %{
      type_column: "entity_type",
      id_column: "entity_id",
      table_map: %{
        "comment" => "comments",
        "comment_thread" => "comment_threads",
        "goal_update" => "goal_updates",
        "message" => "messages",
        "project_check_in" => "project_check_ins",
        "project_retrospective" => "project_retrospectives",
        "resource_hub_document" => "resource_documents",
        "resource_hub_file" => "resource_files",
        "resource_hub_link" => "resource_links",
        "space_task" => "tasks"
      }
    },
    "comment_threads" => %{
      type_column: "parent_type",
      id_column: "parent_id",
      table_map: %{
        "activity" => "activities",
        "project" => "projects"
      }
    }
  }

  @typed_reference_tables %{
    "subscription_lists" => [
      %{type_column: "parent_type", id_column: "parent_id"}
    ]
  }

  @exception_tables [
    "activities",
    "notifications"
  ]

  @dependency_parent_tables [
    "accounts",
    "subscription_lists",
    "subscriptions"
  ]

  @included_tables [
    "access_bindings",
    "access_contexts",
    "access_group_memberships",
    "access_groups",
    "blobs",
    "companies",
    "goal_checks",
    "goal_updates",
    "goals",
    "groups",
    "inline_threads",
    "kpi_annotations",
    "kpi_entries",
    "kpi_entry_edits",
    "kpis",
    "members",
    "messages",
    "messages_boards",
    "milestone_comments",
    "people",
    "project_check_ins",
    "project_contributors",
    "project_key_resources",
    "project_milestones",
    "project_phase_history",
    "project_retrospectives",
    "project_template_milestones",
    "project_template_comments",
    "project_template_discussions",
    "project_template_people",
    "project_template_resource_documents",
    "project_template_resource_files",
    "project_template_resource_folders",
    "project_template_resource_links",
    "project_template_resource_nodes",
    "project_template_task_assignments",
    "project_template_tasks",
    "project_templates",
    "projects",
    "resource_documents",
    "resource_document_versions",
    "resource_files",
    "resource_folders",
    "resource_hubs",
    "resource_links",
    "resource_nodes",
    "targets",
    "task_assignees",
    "task_boards",
    "tasks",
    "work_map_settings"
  ]

  def excluded?(table_name) when is_binary(table_name) do
    table_name in @excluded_tables
  end

  def excluded_tables, do: @excluded_tables

  def included?(table_name) when is_binary(table_name) do
    table_name in @included_tables
  end

  def included_tables, do: @included_tables

  def polymorphic?(table_name) when is_binary(table_name) do
    Map.has_key?(@polymorphic_tables, table_name)
  end

  def get_polymorphic_config(table_name) when is_binary(table_name) do
    Map.get(@polymorphic_tables, table_name)
  end

  def polymorphic_tables, do: @polymorphic_tables

  def get_type_id_reference_configs(table_name) when is_binary(table_name) do
    polymorphic_configs =
      case Map.get(@polymorphic_tables, table_name) do
        nil -> []
        config -> [Map.put(config, :reference_kind, :polymorphic)]
      end

    typed_reference_configs =
      @typed_reference_tables
      |> Map.get(table_name, [])
      |> Enum.map(&Map.put(&1, :reference_kind, :typed_reference))

    polymorphic_configs ++ typed_reference_configs
  end

  def exception?(table_name) when is_binary(table_name) do
    table_name in @exception_tables
  end

  def exception_tables, do: @exception_tables

  def dependency_parent?(table_name) when is_binary(table_name) do
    table_name in @dependency_parent_tables
  end

  def dependency_parent_tables, do: @dependency_parent_tables

  def importable?("accounts"), do: false

  def importable?(table_name) when is_binary(table_name) do
    included?(table_name) or polymorphic?(table_name) or exception?(table_name) or dependency_parent?(table_name)
  end
end
