defmodule OperatelyEE.AdminApi.Types do
  use TurboConnect.Types

  primitive(:id,
    encoded_type: :string,
    decoded_type: :string,
    decode_with: &OperatelyWeb.Api.Types.Id.decode/1
  )

  primitive(:company_id,
    encoded_type: :string,
    decoded_type: :number,
    decode_with: &OperatelyWeb.Api.Types.CompanyId.decode/1
  )

  primitive(:json,
    encoded_type: :string,
    decoded_type: :map,
    decode_with: &OperatelyWeb.Api.Types.Json.decode/1
  )

  object :security_limit do
    field :value, :integer
    field :default, :integer
    field :minimum, :integer
    field :maximum, :integer
  end

  object :security_limits, for: Operately.SecurityLimits do
    field :version, :integer
    field :requests_per_ip, :security_limit
    field :requests_per_account, :security_limit
    field :distinct_failures, :security_limit
    field :admin_denials, :security_limit
    field :internal_network_blocks, :security_limit
  end

  object :company do
    field? :id, :string
    field? :name, :string
    field? :owners, list_of(:person)

    field? :people_count, :integer
    field? :goals_count, :integer
    field? :spaces_count, :integer
    field? :projects_count, :integer
    field? :storage_usage_bytes, :integer
    field? :last_activity_at, :datetime
    field? :inserted_at, :datetime

    field? :uuid, :string
    field? :short_id, :string
    field? :enabled_features, list_of(:string)
  end

  object :person do
    field :id, :string
    field :full_name, :string
    field :email, :string
    field :avatar_url, :string
    field :title, :string
  end

  object :account do
    field :id, :string
    field :full_name, :string
    field :email, :string
    field :site_admin, :boolean
    field? :restriction, :restriction_action, null: true
    field :companies_count, :integer
    field :owned_companies_count, :integer
    field :inserted_at, :datetime
  end

  enum(:restriction_action, values: Keyword.keys(Operately.AccountRestrictions.Incident.actions()))
  enum(:restriction_review, values: [:suspend, :restore, :confirm, :dismiss])
  enum(:restriction_event_kind, values: Ecto.Enum.values(Operately.AccountRestrictions.Event, :kind))
  enum(:restriction_status, values: Ecto.Enum.values(Operately.AccountRestrictions.Incident, :status))

  object :restriction_incident, for: Operately.AccountRestrictions.Incident do
    field :id, :string
    field :status, :restriction_status
    field :action, :restriction_action
    field :manual, :boolean
    field :opened_at, :datetime
    field? :expires_at, :datetime, null: true
    field? :released_at, :datetime, null: true
    field :events, list_of(:restriction_event)
  end

  object :restriction_event, for: Operately.AccountRestrictions.Event do
    field :id, :string
    field :kind, :restriction_event_kind
    field :occurred_at, :datetime
    field :action, :restriction_action
    field? :expires_at, :datetime, null: true
    field? :count, :integer, null: true
    field? :actor_email, :string, null: true
    field? :reason, :string, null: true
  end

  object :activity do
    field? :id, :string
    field? :action, :string
    field? :inserted_at, :datetime
  end

  enum(:email_provider, values: Operately.SystemSettings.EmailConfig.provider_values())
  enum(:billing_behavior, values: [:internal, :provider_managed])
  enum(:search_index_maintenance_kind, values: [:backfill, :reconciliation])
  enum(:search_index_run_status, values: [:pending, :running, :completed, :completed_with_errors, :failed])
  enum(:search_index_run_phase, values: [:source_scan, :index_scan])
  enum(:search_index_source_type, values: Operately.Search.IndexRun.source_types())

  object :search_index_run, for: Operately.Search.IndexRun do
    field :id, :string
    field :kind, :search_index_maintenance_kind
    field :status, :search_index_run_status
    field :phase, :search_index_run_phase
    field :processed_count, :integer
    field :inserted_count, :integer
    field :updated_count, :integer
    field :unchanged_count, :integer
    field :superseded_count, :integer
    field :skipped_count, :integer
    field :failed_count, :integer
    field :deleted_orphan_count, :integer
    field? :last_error, :string
    field? :started_at, :datetime
    field? :completed_at, :datetime
    field :inserted_at, :datetime
  end

  object :search_index_source_status do
    field :source_type, :search_index_source_type
    field? :latest_run, :search_index_run
  end

  object :smtp_settings do
    field :host, :string, null: false
    field :port, :integer, null: false
    field :username, :string, null: false
    field :ssl, :boolean, null: false
    field :tls_required, :boolean, null: false
    field? :smtp_password_set, :boolean, null: false
  end

  object :email_settings do
    field :provider, :email_provider, null: false
    field? :notification_email, :string, null: false
    field? :smtp, :smtp_settings, null: false
    field? :sendgrid_api_key_set, :boolean, null: false
  end

  object :billing_product do
    field :id, :string
    field :provider, :string
    field :plan_family, :string
    field :billing_interval, :string
    field :polar_product_id, :string
    field :polar_product_name, :string
    field :price_amount, :integer
    field :price_currency, :string
    field :version, :integer
    field :active, :boolean
    field :archived_at, :datetime
    field :last_synced_at, :datetime
    field :inserted_at, :datetime
    field :updated_at, :datetime
  end

  object :billing_plan_definition do
    field :id, :string
    field :key, :string
    field :display_name, :string
    field :tier_rank, :integer
    field :billing_behavior, :billing_behavior
    field :customer_selectable, :boolean
    field? :archived_at, :datetime, null: true
    field? :member_limit, :integer
    field? :storage_limit_bytes, :integer
  end

  object :site_message do
    field :id, :string
    field :title, :string
    field :description, :string
    field :all_companies, :boolean
    field :active, :boolean
    field? :expires_at, :datetime
    field? :company_ids, list_of(:string)
    field :inserted_at, :datetime
    field? :updated_at, :datetime
  end

  enum(:curated_template_type, values: Operately.CuratedTemplates.Template.types())
  enum(:curated_template_state, values: Operately.CuratedTemplates.Template.states())

  object :curated_template, for: Operately.CuratedTemplates.Template do
    field :id, :id
    field :type, :curated_template_type
    field :state, :curated_template_state
    field :title, :string
    field :slug, :string
    field? :summary, :string, null: true
    field? :category, :string, null: true
    field :content_language, :string
    field? :definition, :json
    field? :preview_data, :json
    field? :published_at, :datetime, null: true
    field :inserted_at, :datetime
    field :updated_at, :datetime
  end

  object :curated_template_validation_error do
    field :path, :string
    field :message, :string
  end
end
