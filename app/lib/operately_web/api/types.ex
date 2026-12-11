defmodule OperatelyWeb.Api.Types do
  use TurboConnect.Types
  alias Operately.Access.Binding

  enum :curated_template_type, values: Operately.CuratedTemplates.Template.types()

  object :curated_template, for: Operately.CuratedTemplates.Template do
    field :id, :id
    field :type, :curated_template_type
    field :title, :string
    field :slug, :string
    field? :summary, :string, null: true
    field? :category, :string, null: true
    field :content_language, :string
    field :updated_at, :datetime
    field? :definition, :json
    field? :preview_data, :json
  end

  object :curated_template_instantiation, for: Operately.Operations.CuratedTemplateInstantiation.Result do
    field :resource_type, :curated_template_type, null: false
    field :resource_id, :id, null: false
    field :space_id, :id, null: false
  end

  enum :rich_text_resource_type, values: OperatelyWeb.Api.RichContent.Resources.types()
  enum :rich_text_field, values: OperatelyWeb.Api.RichContent.Resources.fields()

  enum :email_change_outcome, values: Operately.People.EmailChange.outcomes()

  enum :email_change_stage, values: Ecto.Enum.values(Operately.People.EmailChangeRequest, :stage)

  object :resolved_resource_link do
    field :url, :string
    field :title, :string
  end

  object :email_change_request, for: Operately.People.EmailChangeRequest do
    field :id, :string, null: false
    field :email, :string, null: false
    field :expires_at, :datetime, null: false
    field :attempts_remaining, :integer, null: false
    field :stage, :email_change_stage, null: false
    field :code_recipient, :string, null: false
    field :authorization_expires_at, :datetime, null: true
  end

  object :email_change_state, for: Operately.People.EmailChange.State do
    field :current_email, :string, null: false
    field :pending, :email_change_request, null: true
    field :retry_after, :integer, null: false
  end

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

  object :api_token, for: Operately.People.ApiToken do
    field :id, :id
    field :read_only, :boolean, null: false
    field? :name, :string, null: true
    field :inserted_at, :datetime, null: false
    field? :last_used_at, :datetime, null: true
  end

  object :mcp_grant, for: Operately.Mcp.Grant do
    field :id, :id
    field :client_id, :string, null: false
    field :client_name, :string, null: false
    field? :client_uri, :string, null: true
    field :scopes, list_of(:string), null: false
    field :inserted_at, :datetime, null: false
    field? :last_used_at, :datetime, null: true
  end

  enum(:cli_auth_status, values: [:pending, :authenticated, :failed, :no_companies, :expired])

  enum(:account_theme, values: Operately.People.Account.valid_themes())

  enum(:billing_interval, values: Operately.Billing.CompanyBillingAccount.valid_billing_intervals())
  enum(:billing_status, values: Operately.Billing.CompanyBillingAccount.valid_statuses())
  enum(:billing_access_state, values: Operately.Billing.CompanyBillingAccount.valid_access_states())
  enum(:billing_access_state_reason, values: Operately.Billing.CompanyBillingAccount.valid_access_state_reasons())

  object :billing_account, for: Operately.Billing.CompanyBillingAccount do
    field :provider, :string, null: false
    field? :plan_key, :string, null: true
    field? :billing_interval, :billing_interval, null: true
    field :status, :billing_status, null: false
    field? :suggested_plan_key, :string, null: true
    field? :suggested_billing_interval, :billing_interval, null: true
    field? :suggested_plan_source, :string, null: true
    field? :current_period_end, :datetime, null: true
    field :cancel_at_period_end, :boolean, null: false
    field? :pending_plan_key, :string, null: true
    field? :pending_billing_interval, :billing_interval, null: true
    field? :pending_checkout_started_at, :datetime, null: true
    field? :scheduled_plan_key, :string, null: true
    field? :scheduled_billing_interval, :billing_interval, null: true
    field? :scheduled_change_effective_at, :datetime, null: true
    field? :last_synced_at, :datetime, null: true
    field :access_state, :billing_access_state, null: false
    field? :access_state_reason, :billing_access_state_reason, null: true
    field? :access_state_started_at, :datetime, null: true
    field? :access_state_ends_at, :datetime, null: true
  end

  object :billing_plan_definition, for: Operately.Billing.PlanDefinition do
    field :key, :string, null: false
    field :display_name, :string, null: false
    field :tier_rank, :integer, null: false
    field :customer_selectable, :boolean, null: false
    field? :member_limit, :integer, null: true
    field? :storage_limit_bytes, :integer, null: true
  end

  object :billing_catalog_product, for: Operately.Billing.ProductCatalogEntry do
    field :id, :string, null: false
    field :provider, :string, null: false
    field :plan_family, :string, null: false
    field :billing_interval, :billing_interval, null: false
    field :polar_product_id, :string, null: false
    field? :polar_product_name, :string, null: true
    field? :price_amount, :integer, null: true
    field? :price_currency, :string, null: true
    field :version, :integer, null: false
    field :active, :boolean, null: false
    field? :archived_at, :datetime, null: true
    field? :last_synced_at, :datetime, null: true
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :billing_recommended_upgrade do
    field? :plan_key, :string, null: true
    field? :billing_interval, :billing_interval, null: true
    field? :source, :string, null: true
  end

  object :billing_limit_status do
    field :code, :string, null: false
    field :limit_key, :string, null: false
    field? :plan_key, :string, null: true
    field :current_usage, :integer, null: false
    field :requested_delta, :integer, null: false
    field :projected_usage, :integer, null: false
    field? :limit, :integer, null: true
    field? :remaining, :integer, null: true
    field :near_limit, :boolean, null: false
    field :blocked, :boolean, null: false
    field :enforced, :boolean, null: false
    field? :recommended_upgrade, :billing_recommended_upgrade, null: true
  end

  object :billing_limit_warnings do
    field :member_limit, :billing_limit_status, null: false
    field :storage_limit, :billing_limit_status, null: false
  end

  object :billing_access_state_limit do
    field :code, :string, null: false
    field :limit_key, :string, null: false
    field? :plan_key, :string, null: true
    field :current_usage, :integer, null: false
    field :requested_delta, :integer, null: false
    field :projected_usage, :integer, null: false
    field? :limit, :integer, null: true
    field? :remaining, :integer, null: true
    field :near_limit, :boolean, null: false
    field :blocked, :boolean, null: false
    field :enforced, :boolean, null: false
  end

  object :billing_company_access_state do
    field :access_state, :billing_access_state, null: false
    field? :access_state_reason, :billing_access_state_reason, null: true
    field? :access_state_started_at, :datetime, null: true
    field? :access_state_ends_at, :datetime, null: true
    field :member_limit, :billing_access_state_limit, null: false
    field :storage_limit, :billing_access_state_limit, null: false
  end

  object :billing_overview, for: Operately.Billing.Overview do
    field :account, :billing_account, null: false
    field :plans, list_of(:billing_plan_definition), null: false
    field :catalog_products, list_of(:billing_catalog_product), null: false
    field :member_count, :integer, null: false
    field :storage_usage_bytes, :integer, null: false
    field :stale, :boolean, null: false
  end

  object :billing_hosted_session, for: Operately.Billing.HostedSession do
    field :provider, :string, null: false
    field :url, :string, null: false
    field :return_url, :string, null: false
    field? :expires_at, :datetime, null: true
  end

  object :billing_checkout_session, for: Operately.Billing.CheckoutSession do
    field :provider, :string, null: false
    field :id, :string, null: false
    field :url, :string, null: false
    field :return_url, :string, null: false
    field :success_url, :string, null: false
    field :expires_at, :datetime, null: false
  end

  object :site_message, for: Operately.SiteMessages.SiteMessage do
    field :id, :string
    field :title, :string
    field :description, :string
    field? :all_companies, :boolean
    field? :active, :boolean
    field? :expires_at, :datetime
    field? :company_ids, list_of(:string)
    field? :inserted_at, :datetime
    field? :updated_at, :datetime
  end

  object :product_release, for: Operately.ProductReleases.Release do
    field :id, :string, null: false
    field? :version, :string, null: true
    field :title, :string, null: false
    field :published_at, :datetime, null: false
    field? :teaser, :string, null: true
  end

  object :account do
    field :full_name, :string, null: false
    field :site_admin, :boolean, null: false
  end

  enum(:access_options, values: Binding.valid_access_levels(:as_atom))

  int_enum(:access_options_int,
    values: [
      Binding.no_access(),
      Binding.view_access(),
      Binding.comment_access(),
      Binding.edit_access(),
      Binding.full_access()
    ]
  )

  enum(:search_scope_options, values: [:company, :project, :space, :goal, :resource_hub, :none])

  enum(:resource_access_types, values: [:space, :goal, :project])

  object :resource_access_input do
    field :resource_type, :resource_access_types
    field :resource_id, :id
    field :access_level, :access_options
  end

  object :access_levels, for: Operately.Access.AccessLevels do
    field? :public, :access_options_int, null: true
    field? :company, :access_options_int, null: true
    field? :space, :access_options_int, null: true
  end

  object :activity_content_goal_check_toggled, for: Operately.Activities.Content.GoalCheckToggled do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :name, :string
    field :completed, :boolean
  end

  object :activity_content_goal_check_removing, for: Operately.Activities.Content.GoalCheckRemoving do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :name, :string
  end

  object :activity_content_goal_check_adding, for: Operately.Activities.Content.GoalCheckAdding do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :name, :string
  end

  object :activity_content_kpi_created, for: Operately.Activities.Content.KpiCreated do
    field :company, :company
    field :space, :space
    field :kpi, :kpi
    field? :champion, :person, null: true
    field :kpi_name, :string
  end

  object :activity_content_kpi_deleted, for: Operately.Activities.Content.KpiDeleted do
    field :space, :space, null: true
    field :kpi_name, :string, null: false
  end

  object :activity_content_kpi_edited, for: Operately.Activities.Content.KpiEdited do
    field :space, :space, null: true
    field :kpi, :kpi, null: true
    field :old_name, :string, null: false
    field :new_name, :string, null: false
  end

  object :activity_content_kpi_goal_link_changed, for: Operately.Activities.Content.KpiGoalLinkChanged do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :kpi_name, :string, null: false
    field :linked, :boolean, null: false
  end

  object :activity_content_kpi_entry_logged, for: Operately.Activities.Content.KpiEntryLogged do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :entry, :kpi_entry, null: true
    field :value, :float, null: false
    field :period, :date, null: false
  end

  object :activity_content_kpi_entry_commented, for: Operately.Activities.Content.KpiEntryCommented do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :entry, :kpi_entry, null: true
    field :comment, :comment, null: true
  end

  object :activity_content_kpi_entry_edited, for: Operately.Activities.Content.KpiEntryEdited do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :entry, :kpi_entry, null: true
    field :old_value, :float, null: false
    field :new_value, :float, null: false
    field :old_period, :date, null: false
    field :new_period, :date, null: false
  end

  object :activity_content_kpi_entry_deleted, for: Operately.Activities.Content.KpiEntryDeleted do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :value, :float, null: false
    field :period, :date, null: false
  end

  object :activity_content_kpi_annotation_added, for: Operately.Activities.Content.KpiAnnotationAdded do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field? :annotation, :kpi_annotation, null: true
    field :title, :string, null: false
    field :date, :date, null: false
  end

  object :activity_content_kpi_annotation_edited, for: Operately.Activities.Content.KpiAnnotationEdited do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field? :annotation, :kpi_annotation, null: true
    field :old_title, :string, null: false
    field :new_title, :string, null: false
    field :date, :date, null: false
  end

  object :activity_content_kpi_annotation_deleted, for: Operately.Activities.Content.KpiAnnotationDeleted do
    field :space, :space, null: false
    field :kpi, :kpi, null: true
    field :title, :string, null: false
    field :date, :date, null: false
  end

  object :activity_content_goal_target_updating, for: Operately.Activities.Content.GoalTargetUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :target_name, :string
    field :old_value, :string
    field :new_value, :string
    field :unit, :string
  end

  object :activity_content_goal_target_deleting, for: Operately.Activities.Content.GoalTargetDeleting do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field? :target_name, :string, null: true
  end

  object :activity_content_goal_target_adding, for: Operately.Activities.Content.GoalTargetAdding do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field? :target_name, :string, null: true
  end

  object :activity_content_goal_space_updating, for: Operately.Activities.Content.GoalSpaceUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_space, :space
  end

  object :activity_content_goal_name_updating, for: Operately.Activities.Content.GoalNameUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_name, :string
    field :new_name, :string
  end

  object :activity_content_goal_due_date_updating, for: Operately.Activities.Content.GoalDueDateUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_due_date, :date, null: true
    field :new_due_date, :date, null: true
  end

  object :activity_content_goal_start_date_updating, for: Operately.Activities.Content.GoalStartDateUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_start_date, :date, null: true
    field :new_start_date, :date, null: true
  end

  object :activity_content_project_due_date_updating, for: Operately.Activities.Content.ProjectDueDateUpdating do
    field :company, :company
    field :space, :space
    field :project, :project
    field :old_due_date, :date, null: true
    field :new_due_date, :date, null: true
  end

  object :activity_content_project_start_date_updating, for: Operately.Activities.Content.ProjectStartDateUpdating do
    field :company, :company
    field :space, :space
    field :project, :project
    field :old_start_date, :date, null: true
    field :new_start_date, :date, null: true
  end

  object :activity_content_project_milestone_creation, for: Operately.Activities.Content.ProjectMilestoneCreation do
    field :company, :company
    field :space, :space
    field :project, :project
    field :milestone, :milestone, null: true
    field :milestone_name, :string
  end

  object :activity_content_project_milestone_updating, for: Operately.Activities.Content.ProjectMilestoneUpdating do
    field :company, :company
    field :space, :space
    field :project, :project
    field :milestone, :milestone
    field :old_milestone_name, :string
    field :new_milestone_name, :string
    field :old_timeframe, :timeframe, null: true
    field :new_timeframe, :timeframe, null: true
  end

  object :activity_content_goal_reviewer_updating, for: Operately.Activities.Content.GoalReviewerUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_reviewer, :person
    field :new_reviewer, :person
  end

  object :activity_content_goal_champion_updating, for: Operately.Activities.Content.GoalChampionUpdating do
    field :company, :company
    field :space, :space
    field :goal, :goal
    field :old_champion, :person
    field :new_champion, :person
  end

  object :activity_content_project_champion_updating, for: Operately.Activities.Content.ProjectChampionUpdating do
    field :company, :company
    field :space, :space
    field :project, :project
    field :old_champion, :person
    field :new_champion, :person
  end

  object :activity_content_project_reviewer_updating, for: Operately.Activities.Content.ProjectReviewerUpdating do
    field :company, :company
    field :space, :space
    field :project, :project
    field :old_reviewer, :person
    field :new_reviewer, :person
  end

  object :activity_content_message_archiving, for: Operately.Activities.Content.MessageArchiving do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :space, :space, null: true
    field? :message_id, :string, null: true
    field? :title, :string, null: true
  end

  object :activity_content_company_member_restoring, for: Operately.Activities.Content.CompanyMemberRestoring do
    field? :person, :person, null: true
  end

  object :activity_content_guest_invited, for: Operately.Activities.Content.GuestInvited do
    field :company, :company, null: false
    field :person, :person, null: false
  end

  object :activity_content_company_member_added, for: Operately.Activities.Content.CompanyMemberAdded do
    field :company, :company, null: false
    field :person, :person, null: true
    field :name, :string, null: false
  end

  object :activity_content_company_member_joined, for: Operately.Activities.Content.CompanyMemberJoined do
    field :company, :company, null: false
    field :person, :person, null: false
  end

  object :activity_content_company_member_converted_to_guest, for: Operately.Activities.Content.CompanyMemberConvertedToGuest do
    field :company, :company, null: false
    field :person, :person, null: true
  end

  object :activity_content_company_owner_removing, for: Operately.Activities.Content.CompanyOwnerRemoving do
    field :company, :company, null: false
    field :person, :person, null: true
  end

  object :activity_content_space_added, for: Operately.Activities.Content.SpaceAdded do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :space, :space, null: true
  end

  object :activity_content_space_joining, for: Operately.Activities.Content.SpaceJoining do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :space, :space, null: true
  end

  object :activity_content_space_member_removed, for: Operately.Activities.Content.SpaceMemberRemoved do
    field? :space, :space, null: true
    field? :member, :person, null: true
  end

  object :activity_content_space_members_added, for: Operately.Activities.Content.SpaceMembersAdded do
    field? :space, :space, null: true
    field? :members, list_of(:person), null: true
  end

  object :activity_content_goal_archived, for: Operately.Activities.Content.GoalArchived do
    field? :goal, :goal, null: true
  end

  object :activity_content_project_check_in_edit, for: Operately.Activities.Content.ProjectCheckInEdit do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :check_in_id, :string, null: true
  end

  object :activity_content_project_check_in_submitted, for: Operately.Activities.Content.ProjectCheckInSubmitted do
    field? :project_id, :string, null: true
    field? :check_in_id, :string, null: true
    field? :project, :project, null: true
    field? :check_in, :project_check_in, null: true
  end

  object :activity_content_company_adding, for: Operately.Activities.Content.CompanyAdding do
    field? :company, :company, null: true
    field? :creator, :person, null: true
  end

  object :activity_content_company_editing, for: Operately.Activities.Content.CompanyEditing do
    field? :company_id, :string, null: true
    field? :company, :company, null: true
    field? :new_name, :string, null: true
    field? :old_name, :string, null: true
  end

  object :activity_content_company_members_permissions_edited_member, for: Operately.Activities.Content.CompanyMembersPermissionsEdited.Member do
    field :person_id, :string, null: false
    field :person, :person, null: false
    field :previous_access_level, :access_options_int, null: false
    field :previous_access_level_label, :string, null: false
    field :updated_access_level, :access_options_int, null: false
    field :updated_access_level_label, :string, null: false
  end

  object :activity_content_company_members_permissions_edited, for: Operately.Activities.Content.CompanyMembersPermissionsEdited do
    field :company_id, :string, null: false
    field :members, list_of(:activity_content_company_members_permissions_edited_member), null: false
  end

  enum(:review_assignment_types,
    values: [
      :check_in,
      :goal_update,
      :space_task,
      :project_task,
      :milestone,
      :kpi_update,
      :project_retrospective,
      :goal_retrospective
    ]
  )

  enum(:review_assignment_roles, values: [:owner, :reviewer])

  enum(:review_assignment_origin_types, values: [:project, :goal, :space])

  object :review_assignment_origin, for: Operately.Assignments.Assignment.Origin do
    field :id, :string, null: false
    field :name, :string, null: false
    field :type, :review_assignment_origin_types, null: false
    field :path, :string, null: false
    field :space_name, :string, null: true
    field :due_date, :date, null: true
  end

  enum(:review_assignment_due_status, values: Operately.Assignments.Assignment.due_status_values())

  object :review_assignment, for: Operately.Assignments.Assignment do
    field :resource_id, :string, null: false
    field :name, :string, null: false
    field :due, :date, null: true
    field :type, :review_assignment_types, null: false
    field :role, :review_assignment_roles, null: false
    field :action_label, :string, null: true
    field :path, :string, null: false
    field :origin, :review_assignment_origin, null: false
    field :task_status, :string, null: true
    field :author_id, :string, null: true
    field :author_name, :string, null: true
    field :description, :string, null: true

    field :due_date, :date, null: true
    field :due_status, :review_assignment_due_status, null: true
    field :due_status_label, :string, null: true
  end

  object :review_assignment_group, for: Operately.Assignments.Categorizer.AssignmentGroup do
    field :origin, :review_assignment_origin, null: false
    field :assignments, list_of(:review_assignment), null: false
  end

  union(:update_content,
    types: [
      :update_content_project_created,
      :update_content_project_start_time_changed,
      :update_content_project_end_time_changed,
      :update_content_project_contributor_added,
      :update_content_project_contributor_removed,
      :update_content_project_milestone_created,
      :update_content_project_milestone_completed,
      :update_content_project_milestone_deadline_changed,
      :update_content_project_milestone_deleted,
      :update_content_status_update,
      :update_content_review,
      :update_content_project_discussion,
      :update_content_message
    ]
  )

  object :activity_content_project_goal_connection, for: Operately.Activities.Content.ProjectGoalConnection do
    field :project, :project, null: false
    field :goal, :goal, null: true
    field :goal_name, :string, null: true
    field :previous_goal, :goal, null: true
    field :previous_goal_name, :string, null: true
  end

  object :update_content_project_discussion do
    field? :title, :string, null: true
    field? :body, :string, null: true
  end

  object :project_key_resource, for: Operately.Projects.KeyResource do
    field :id, :string
    field :project_id, :string
    field :title, :string
    field :link, :string
    field? :resource_type, :string
  end

  object :activity_content_project_moved, for: Operately.Activities.Content.ProjectMoved do
    field? :project, :project, null: true
    field? :old_space, :space, null: true
    field? :new_space, :space, null: true
  end

  object :update_content_project_contributor_removed do
    field? :contributor, :person, null: true
    field? :contributor_id, :string, null: true
    field? :contributor_role, :string, null: true
  end

  object :update_content_project_milestone_created do
    field? :milestone, :milestone, null: true
  end

  object :update_content_project_milestone_deleted do
    field? :milestone, :milestone, null: true
  end

  enum(:reaction_entity_type,
    values: [
      :project_check_in,
      :project_retrospective,
      :project_discussion,
      :comment_thread,
      :goal_update,
      :goal_discussion,
      :message,
      :comment,
      :resource_hub_document,
      :resource_hub_file,
      :resource_hub_link
    ]
  )

  enum(:reaction_parent_type,
    values: [
      :project_check_in,
      :project_retrospective,
      :project_discussion,
      :comment_thread,
      :goal_update,
      :goal_discussion,
      :message,
      :milestone,
      :project_task,
      :space_task,
      :resource_hub_document,
      :resource_hub_file,
      :resource_hub_link,
      :kpi_entry
    ]
  )

  object :reaction, for: Operately.Updates.Reaction do
    field :id, :string, null: false
    field :emoji, :string, null: false
    field :person, :person, null: true
  end

  object :activity_content_project_pausing, for: Operately.Activities.Content.ProjectPausing do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :project, :project, null: true
  end

  object :activity_content_project_key_resource_added, for: Operately.Activities.Content.ProjectKeyResourceAdded do
    field? :project_id, :string, null: true
    field? :project, :project, null: true
    field? :title, :string, null: true
  end

  object :activity_content_project_key_resource_deleted, for: Operately.Activities.Content.ProjectKeyResourceDeleted do
    field? :project_id, :string, null: true
    field? :project, :project, null: true
    field? :title, :string, null: true
  end

  object :activity_content_task_name_editing, for: Operately.Activities.Content.TaskNameEditing do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
    field? :old_name, :string, null: true
    field? :new_name, :string, null: true
  end

  object :activity_content_task_milestone_updating, for: Operately.Activities.Content.TaskMilestoneUpdating do
    field :project, :project, null: false
    field :task, :task, null: true
    field :old_milestone, :milestone, null: true
    field :new_milestone, :milestone, null: true
  end

  object :activity_content_milestone_deleting, for: Operately.Activities.Content.MilestoneDeleting do
    field :project, :project, null: false
    field :milestone_name, :string, null: false
  end

  object :activity_content_task_priority_change, for: Operately.Activities.Content.TaskPriorityChange do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
    field? :old_priority, :string, null: true
    field? :new_priority, :string, null: true
  end

  object :activity_content_project_task_commented, for: Operately.Activities.Content.ProjectTaskCommented do
    field :project, :project, null: false
    field :task, :task, null: true
    field :comment, :comment, null: true
  end

  object :activity_content_space_task_commented, for: Operately.Activities.Content.SpaceTaskCommented do
    field :space, :space, null: false
    field :task, :task, null: true
    field :comment, :comment, null: true
  end

  object :activity_content_task_comment_deleting, for: Operately.Activities.Content.TaskCommentDeleting do
    field :space, :space, null: false
    field? :project, :project, null: true
    field :task, :task, null: true
    field :task_name, :string, null: false
    field :comment_id, :string, null: false
  end

  object :goal_editing_updated_target do
    field? :id, :string, null: true
    field? :old_name, :string, null: true
    field? :new_name, :string, null: true
  end

  enum :project_template_archive_status, values: Operately.ProjectTemplates.archive_statuses()
  enum :project_template_person_role, values: Operately.ProjectTemplates.Person.roles()

  enum :project_template_schedule_resource_type,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.resource_types()

  enum :project_template_schedule_field,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.fields()

  enum :project_template_schedule_reason,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.reasons()

  object :project_template_schedule_issue do
    field :resource_type, :project_template_schedule_resource_type, null: false
    field :resource_id, :string, null: false
    field :resource_name, :string, null: false
    field :field, :project_template_schedule_field, null: false
    field? :date, :date, null: true
    field :reason, :project_template_schedule_reason, null: false
  end

  object :project_template, for: Operately.ProjectTemplates.ProjectTemplate do
    field :id, :string, null: false
    field :name, :string, null: false
    field? :description, :string, null: true
    field? :duration_days, :integer, null: true
    field :space, :space, null: false
    field? :creator, :person, null: true
    field? :archived_at, :datetime, null: true
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
    field :milestone_count, :integer, null: false
    field :task_count, :integer, null: false
    field :inactive_people_summary, :project_template_inactive_people_summary, null: false
    field? :task_statuses, list_of(:task_status), null: true
    field? :milestones_ordering_state, list_of(:string), null: true
    field? :tasks_kanban_state, :json, null: true
    field? :milestones, list_of(:project_template_milestone), null: true
    field? :tasks, list_of(:project_template_task), null: true
    field? :people, list_of(:project_template_person), null: true
    field? :task_assignments, list_of(:project_template_task_assignment), null: true
    field? :discussions, list_of(:project_template_discussion), null: true
    field? :resource_nodes, list_of(:project_template_resource_node), null: true
    field :inactive_discussion_count, :integer, null: false
    field? :permissions, :project_template_permissions, null: true
  end

  enum(:project_template_resource_type, values: [:folder, :document, :file, :link])
  enum(:project_template_resource_link_type, values: Operately.ProjectTemplates.ResourceLink.valid_types())

  object :project_template_resource_folder, for: Operately.ProjectTemplates.ResourceFolder do
    field :id, :string, null: false
    field :node_id, :string, null: false
    field :name, :string, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_resource_document, for: Operately.ProjectTemplates.ResourceDocument do
    field :id, :string, null: false
    field :node_id, :string, null: false
    field? :author, :person, null: true
    field :name, :string, null: false
    field :content, :string, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_resource_file, for: Operately.ProjectTemplates.ResourceFile do
    field :id, :string, null: false
    field :node_id, :string, null: false
    field? :author, :person, null: true
    field :name, :string, null: false
    field? :description, :string, null: true
    field? :blob, :blob, null: true
    field? :preview_blob, :blob, null: true
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_uploaded_file do
    field :blob_id, :id, null: false
    field? :preview_blob_id, :id, null: true
    field :name, :string, null: false
    field? :description, :json, null: true
  end

  object :project_template_resource_link, for: Operately.ProjectTemplates.ResourceLink do
    field :id, :string, null: false
    field :node_id, :string, null: false
    field? :author, :person, null: true
    field :name, :string, null: false
    field :url, :string, null: false
    field? :description, :string, null: true
    field :type, :project_template_resource_link_type, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_resource_node, for: Operately.ProjectTemplates.ResourceNode do
    field :id, :string, null: false
    field :project_template_id, :string, null: false
    field? :parent_folder_id, :string, null: true
    field :type, :project_template_resource_type, null: false
    field :position, :integer, null: false
    field? :folder, :project_template_resource_folder, null: true
    field? :document, :project_template_resource_document, null: true
    field? :file, :project_template_resource_file, null: true
    field? :link, :project_template_resource_link, null: true
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_discussion, for: Operately.ProjectTemplates.Discussion do
    field :id, :string, null: false
    field :project_template_id, :string, null: false
    field :title, :string, null: false
    field :body, :string, null: false
    field? :author, :person, null: true
    field :position, :integer, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  enum :project_template_comment_parent_type, values: Operately.ProjectTemplates.Comment.parent_types()

  object :project_template_comment, for: Operately.ProjectTemplates.Comment do
    field :id, :string, null: false
    field :parent_type, :project_template_comment_parent_type, null: false
    field :parent_id, :string, null: false
    field :content, :string, null: false
    field? :author, :person, null: true
    field :position, :integer, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_inactive_people_summary do
    field :person_count, :integer, null: false
    field :role_count, :integer, null: false
    field :task_count, :integer, null: false
  end

  object :project_template_person, for: Operately.ProjectTemplates.Person do
    field :id, :string, null: false
    field? :person, :person, null: true
    field :role, :project_template_person_role, null: false
    field? :responsibility, :string, null: true
    field :access_level, :access_options_int, null: false
    field :active, :boolean, null: false
  end

  object :project_template_task_assignment, for: Operately.ProjectTemplates.TaskAssignment do
    field :id, :string, null: false
    field :project_template_task_id, :string, null: false
    field :project_template_person_id, :string, null: false
  end

  object :project_template_permissions, for: Operately.ProjectTemplates.Permissions do
    field :can_view, :boolean, null: false
    field :can_comment, :boolean, null: false
    field :can_edit, :boolean, null: false
    field :has_full_access, :boolean, null: false
  end

  object :project_template_milestone, for: Operately.ProjectTemplates.Milestone do
    field :id, :string, null: false
    field :project_template_id, :string, null: false
    field :title, :string, null: false
    field? :description, :string, null: true
    field? :due_offset_days, :integer, null: true
    field :tasks_kanban_state, :json, null: false
    field :tasks_ordering_state, list_of(:string), null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project_template_task, for: Operately.ProjectTemplates.Task do
    field :id, :string, null: false
    field :project_template_id, :string, null: false
    field? :project_template_milestone_id, :string, null: true
    field :name, :string, null: false
    field :description, :string, null: false
    field? :priority, :string, null: true
    field? :size, :string, null: true
    field? :due_offset_days, :integer, null: true
    field :reminders, list_of(:task_reminder), null: false
    field :task_status, :task_status, null: false
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :project, for: Operately.Projects.Project do
    field :id, :string
    field? :url, :string
    field :name, :string
    field? :inserted_at, :date, null: true
    field? :updated_at, :date, null: true
    field? :timeframe, :timeframe
    field? :next_update_scheduled_at, :date, null: true
    field? :next_check_in_scheduled_at, :date, null: true
    field? :privacy, :string, null: true
    field :status, :string
    field? :state, :work_map_item_state, null: false
    field :success_status, :success_status
    field? :closed_at, :date, null: true
    field? :retrospective, :project_retrospective, null: true
    field? :description, :string, null: true
    field :goal_id, :string, null: true
    field? :goal, :goal, null: true
    field? :last_check_in, :project_check_in, null: true
    field? :milestones, list_of(:milestone), null: true
    field? :contributors, list_of(:project_contributor), null: true
    field? :is_outdated, :boolean, null: true
    field :space_id, :string, null: false
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :my_role, :string, null: true
    field? :permissions, :project_permissions, null: true
    field? :next_milestone, :milestone, null: true
    field? :is_pinned, :boolean, null: true
    field? :champion, :person, null: true
    field? :reviewer, :person, null: true
    field? :access_levels, :access_levels, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :milestones_ordering_state, list_of(:string), null: true
    field? :task_statuses, list_of(:task_status), null: true
    field? :tasks_kanban_state, :json, null: true
    field? :tasks_view, :project_tasks_view, null: true
  end

  object :project_children_count do
    field :tasks_count, :integer
    field :discussions_count, :integer
    field :check_ins_count, :integer
    field :docs_and_files_count, :integer
  end

  object :goal_children_count do
    field :discussions_count, :integer
    field :check_ins_count, :integer
    field :docs_and_files_count, :integer
  end

  object :project_retrospective, for: Operately.Projects.Retrospective do
    field :id, :string
    field :author, :person
    field :project, :project
    field :champion, :person, null: true
    field :reviewer, :person, null: true
    field :content, :string
    field :closed_at, :date
    field :permissions, :project_permissions
    field :reactions, list_of(:reaction)
    field :subscription_list, :subscription_list
    field :potential_subscribers, list_of(:subscriber)
    field :notifications, list_of(:notification)
    field? :acknowledged_at, :datetime, null: true
    field? :acknowledged_by, :person, null: true
  end

  object :messages_board, for: Operately.Messages.MessagesBoard do
    field? :id, :string, null: true
    field? :name, :string, null: true
    field? :description, :string, null: true
    field? :messages, list_of(:discussion), null: true
    field? :space, :space, null: true
    field? :inserted_at, :datetime, null: true
    field? :updated_at, :datetime, null: true
  end

  enum(:discussion_state, values: Operately.Messages.Message.valid_states())
  enum(:document_state, values: Operately.ResourceHubs.Document.valid_states())

  object :discussion, for: Operately.Messages.Message do
    field? :goal, :goal, null: true
    field :id, :string, null: false
    field :inserted_at, :date, null: false
    field :updated_at, :date, null: false
    field? :published_at, :date, null: true
    field? :scheduled_at, :date, null: true
    field :state, :discussion_state, null: false
    field? :author, :person, null: true
    field :title, :string, null: false
    field? :body, :string, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :comments, list_of(:comment), null: true
    field? :comments_count, :integer, null: true
    field? :subscription_list, :subscription_list, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :permissions, :space_permissions, null: true
  end

  object :activity, for: Operately.Activities.Activity do
    field :id, :string, null: false
    field? :scope_type, :string, null: true
    field? :scope_id, :string, null: true
    field :action, :string, null: false
    field :inserted_at, :datetime, null: false
    field? :updated_at, :datetime, null: true
    field? :comment_thread, :comment_thread, null: true
    field? :author, :person, null: true
    field? :resource, :activity_resource_union, null: true
    field? :person, :person, null: true
    field? :event_data, :activity_data_union, null: true
    field :content, :activity_content, null: false
    field? :notifications, list_of(:notification), null: true
    field? :permissions, :activity_permissions, null: true
  end

  enum(:activity_scope_type, values: [:person, :company, :space, :project, :milestone, :task, :goal])

  object :activity_permissions, for: Operately.Activities.Permissions do
    field? :can_comment_on_thread, :boolean, null: true
    field? :can_view, :boolean, null: true
    field? :can_acknowledge, :boolean, null: true
  end

  object :activity_event_data_project_create do
    field? :champion, :person, null: true
  end

  object :activity_content_project_review_commented do
    field? :project_id, :string, null: true
    field? :review_id, :string, null: true
    field? :project, :project, null: true
  end

  object :assignment do
    field? :type, :string, null: true
    field? :due, :date, null: true
    field? :resource, :assignment_resource, null: true
  end

  object :target, for: Operately.Goals.Target do
    field? :id, :id, null: true
    field? :index, :integer, null: true
    field? :kpi_id, :id, null: true
    field? :kpi_name, :string, null: true
    field? :kpi_space_id, :id, null: true
    field? :reading_period, :date, null: true
    field? :baseline_period, :date, null: true
    field? :name, :string, null: true
    field? :from, :float, null: true
    field? :to, :float, null: true
    field? :unit, :string, null: true
    field? :value, :float, null: true
  end

  object :kpi, for: Operately.Kpis.Kpi do
    field :id, :id, null: false
    field :name, :string, null: false
    field :unit, :string, null: false
    field :cadence, :string, null: false
    field :space_id, :id, null: false
    field? :description, :string, null: true
    field? :champion, :person, null: true
    field? :measured_goals, list_of(:goal), null: false
    field? :latest_entry, :kpi_entry, null: true
    field? :entries, list_of(:kpi_entry), null: true
    field? :annotations, list_of(:kpi_annotation), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :inserted_at, :datetime, null: true
    field? :updated_at, :datetime, null: true
  end

  object :kpi_entry, for: Operately.Kpis.KpiEntry do
    field :id, :id, null: false
    field :value, :float, null: false
    field :period, :date, null: false
    field? :recorded_by, :person, null: true
    field? :comments_count, :integer, null: true
    field? :edits, list_of(:kpi_entry_edit), null: true
    field? :inserted_at, :datetime, null: true
    field? :updated_at, :datetime, null: true
  end

  object :kpi_entry_edit, for: Operately.Kpis.KpiEntryEdit do
    field :id, :id, null: false
    field :previous_value, :float, null: false
    field :previous_period, :date, null: false
    field? :edited_by, :person, null: true
    field? :inserted_at, :datetime, null: true
  end

  object :kpi_annotation, for: Operately.Kpis.KpiAnnotation do
    field :id, :id, null: false
    field :date, :date, null: false
    field :title, :string, null: false
    field? :created_by, :person, null: true
    field? :inserted_at, :datetime, null: true
    field? :updated_at, :datetime, null: true
  end

  object :edit_milestone_ordering_state_input do
    field :milestone_id, :id, null: false
    field :ordering_state, list_of(:string), null: false
  end

  enum(:milestone_comment_action, values: Operately.Comments.MilestoneComment.valid_actions())
  enum :milestone_open_tasks_resolution_action, values: Operately.Projects.Milestone.valid_open_tasks_resolution_actions()

  object :milestone_open_tasks_resolution_input do
    field :action, :milestone_open_tasks_resolution_action, null: false
    field? :status_id, :string, null: true
  end

  object :milestone_comment, for: Operately.Comments.MilestoneComment do
    field :action, :milestone_comment_action, null: false
    field :comment, :comment, null: false
  end

  object :space, for: Operately.Groups.Group do
    field :id, :string, null: false
    field? :url, :string
    field :name, :string, null: false

    field? :mission, :string, null: true
    field? :is_member, :boolean, null: true
    field? :is_company_space, :boolean, null: true
    field? :private_space, :boolean, null: true
    field? :icon, :string, null: true
    field? :color, :string, null: true
    field? :permissions, :space_permissions, null: true
    field? :members, list_of(:person), null: true
    field? :access_levels, :access_levels, null: true
    field? :tools, :space_tool_settings, null: false
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :default_task_board_id, :id, null: true
    field? :task_statuses, list_of(:task_status), null: true
    field? :tasks_kanban_state, :json, null: true
  end

  object :panel do
    field? :id, :string, null: true
    field? :type, :string, null: true
    field? :index, :integer, null: true
    field? :linked_resource, :panel_linked_resource, null: true
  end

  object :update_content_message do
    field? :message, :string, null: true
  end

  union(:activity_content,
    types: [
      :activity_content_company_owners_adding,
      :activity_content_company_admin_added,
      :activity_content_company_members_permissions_edited,
      :activity_content_company_member_added,
      :activity_content_company_member_joined,
      :activity_content_company_member_converted_to_guest,
      :activity_content_guest_invited,
      :activity_content_company_editing,
      :activity_content_comment_added,
      :activity_content_reaction_received,
      :activity_content_discussion_comment_submitted,
      :activity_content_discussion_editing,
      :activity_content_discussion_posting,
      :activity_content_kpi_created,
      :activity_content_kpi_deleted,
      :activity_content_kpi_edited,
      :activity_content_kpi_goal_link_changed,
      :activity_content_kpi_entry_logged,
      :activity_content_kpi_entry_commented,
      :activity_content_kpi_entry_edited,
      :activity_content_kpi_entry_deleted,
      :activity_content_kpi_annotation_added,
      :activity_content_kpi_annotation_edited,
      :activity_content_kpi_annotation_deleted,
      :activity_content_goal_archived,
      :activity_content_goal_check_in,
      :activity_content_goal_check_in_acknowledgement,
      :activity_content_goal_check_in_edit,
      :activity_content_goal_closing,
      :activity_content_goal_retrospective_acknowledged,
      :activity_content_goal_created,
      :activity_content_goal_discussion_creation,
      :activity_content_goal_discussion_editing,
      :activity_content_goal_editing,
      :activity_content_goal_reopening,
      :activity_content_goal_reparent,
      :activity_content_goal_timeframe_editing,
      :activity_content_group_edited,
      :activity_content_project_archived,
      :activity_content_project_check_in_acknowledged,
      :activity_content_project_check_in_commented,
      :activity_content_project_check_in_edit,
      :activity_content_project_check_in_submitted,
      :activity_content_project_closed,
      :activity_content_project_retrospective_acknowledged,
      :activity_content_project_contributor_addition,
      :activity_content_project_contributors_addition,
      :activity_content_project_contributor_edited,
      :activity_content_project_contributor_removed,
      :activity_content_project_created,
      :activity_content_project_discussion_submitted,
      :activity_content_project_goal_connection,
      :activity_content_project_goal_disconnection,
      :activity_content_project_milestone_commented,
      :activity_content_project_description_changed,
      :activity_content_milestone_description_updating,
      :activity_content_goal_description_changed,
      :activity_content_project_moved,
      :activity_content_project_pausing,
      :activity_content_project_renamed,
      :activity_content_project_resuming,
      :activity_content_project_review_acknowledged,
      :activity_content_project_review_commented,
      :activity_content_project_review_request_submitted,
      :activity_content_project_due_date_updating,
      :activity_content_project_start_date_updating,
      :activity_content_project_champion_updating,
      :activity_content_project_reviewer_updating,
      :activity_content_project_review_submitted,
      :activity_content_project_timeline_edited,
      :activity_content_resource_hub_document_commented,
      :activity_content_resource_hub_document_inline_thread_resolution_changed,
      :activity_content_resource_hub_document_created,
      :activity_content_resource_hub_document_deleted,
      :activity_content_resource_hub_document_edited,
      :activity_content_resource_hub_document_public_sharing_changed,
      :activity_content_resource_hub_document_version_restored,
      :activity_content_resource_hub_file_commented,
      :activity_content_resource_hub_file_created,
      :activity_content_resource_hub_file_deleted,
      :activity_content_resource_hub_file_edited,
      :activity_content_resource_hub_folder_copied,
      :activity_content_resource_hub_folder_created,
      :activity_content_resource_hub_folder_deleted,
      :activity_content_resource_hub_folder_renamed,
      :activity_content_resource_hub_deleted,
      :activity_content_resource_hub_renamed,
      :activity_content_task_board_created,
      :activity_content_task_board_renamed,
      :activity_content_task_board_default_changed,
      :activity_content_task_board_archived,
      :activity_content_task_board_restored,
      :activity_content_resource_hub_link_commented,
      :activity_content_resource_hub_link_created,
      :activity_content_resource_hub_link_deleted,
      :activity_content_resource_hub_link_edited,
      :activity_content_space_task_commented,
      :activity_content_space_joining,
      :activity_content_task_adding,
      :activity_content_task_assignee_assignment,
      :activity_content_task_closing,
      :activity_content_task_comment_deleting,
      :activity_content_task_description_change,
      :activity_content_task_name_editing,
      :activity_content_task_moving,
      :activity_content_task_priority_change,
      :activity_content_task_reopening,
      :activity_content_task_size_change,
      :activity_content_task_status_change,
      :activity_content_task_archive_updating,
      :activity_content_task_status_updating,
      :activity_content_task_update
    ]
  )

  object :activity_content_resource_hub_folder_copied, for: Operately.Activities.Content.ResourceHubFolderCopied do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :folder, :resource_hub_folder, null: true
    field? :original_folder, :resource_hub_folder, null: true
  end

  object :activity_content_resource_hub_folder_created, for: Operately.Activities.Content.ResourceHubFolderCreated do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :folder, :resource_hub_folder, null: true
  end

  object :activity_content_resource_hub_folder_deleted, for: Operately.Activities.Content.ResourceHubFolderDeleted do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :folder, :resource_hub_folder, null: true
    field? :folder_name, :string, null: true
  end

  object :activity_content_resource_hub_folder_renamed, for: Operately.Activities.Content.ResourceHubFolderRenamed do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :folder, :resource_hub_folder, null: true
    field? :old_name, :string, null: true
    field? :new_name, :string, null: true
  end

  object :activity_content_resource_hub_deleted, for: Operately.Activities.Content.ResourceHubDeleted do
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field :name, :string, null: false
  end

  object :activity_content_task_board_created, for: Operately.Activities.Content.TaskBoardCreated do
    field :space, :space, null: true
    field :board_id, :id, null: false
    field :name, :string, null: false
  end

  object :activity_content_task_board_archived, for: Operately.Activities.Content.TaskBoardArchived do
    field :space, :space, null: true
    field :board_id, :id, null: false
    field :name, :string, null: false
  end

  object :activity_content_task_board_restored, for: Operately.Activities.Content.TaskBoardRestored do
    field :space, :space, null: true
    field :board_id, :id, null: false
    field :name, :string, null: false
  end

  object :activity_content_task_board_default_changed, for: Operately.Activities.Content.TaskBoardDefaultChanged do
    field :space, :space, null: true
    field :board_id, :id, null: false
    field :previous_board_id, :id, null: true
    field :name, :string, null: false
  end

  object :activity_content_task_board_renamed, for: Operately.Activities.Content.TaskBoardRenamed do
    field :space, :space, null: true
    field :board_id, :id, null: false
    field :old_name, :string, null: false
    field :new_name, :string, null: false
  end

  object :activity_content_resource_hub_renamed, for: Operately.Activities.Content.ResourceHubRenamed do
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field :old_name, :string, null: false
    field :new_name, :string, null: false
  end

  object :activity_content_resource_hub_file_created, for: Operately.Activities.Content.ResourceHubFileCreated do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :files, list_of(:resource_hub_file), null: true
  end

  object :activity_content_resource_hub_file_deleted, for: Operately.Activities.Content.ResourceHubFileDeleted do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :file, :resource_hub_file, null: true
    field? :file_name, :string, null: true
  end

  object :activity_content_resource_hub_file_edited, for: Operately.Activities.Content.ResourceHubFileEdited do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :file, :resource_hub_file, null: true
  end

  object :activity_content_resource_hub_file_commented, for: Operately.Activities.Content.ResourceHubFileCommented do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :file, :resource_hub_file, null: true
    field? :comment, :comment, null: true
  end

  object :activity_content_resource_hub_document_created, for: Operately.Activities.Content.ResourceHubDocumentCreated do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field? :copied_document, :resource_hub_document, null: true
  end

  object :activity_content_resource_hub_document_public_sharing_changed, for: Operately.Activities.Content.ResourceHubDocumentPublicSharingChanged do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field :enabled, :boolean, null: false
  end

  object :activity_content_resource_hub_document_edited, for: Operately.Activities.Content.ResourceHubDocumentEdited do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
  end

  object :activity_content_resource_hub_document_version_restored, for: Operately.Activities.Content.ResourceHubDocumentVersionRestored do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field :version_number, :integer, null: false
  end

  object :activity_content_resource_hub_document_deleted, for: Operately.Activities.Content.ResourceHubDocumentDeleted do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field? :document_name, :string, null: true
  end

  object :activity_content_resource_hub_document_inline_thread_resolution_changed, for: Operately.Activities.Content.ResourceHubDocumentInlineThreadResolutionChanged do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field :inline_thread_id, :id, null: false
    field :resolved, :boolean, null: false
  end

  object :activity_content_resource_hub_document_commented, for: Operately.Activities.Content.ResourceHubDocumentCommented do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :document, :resource_hub_document, null: true
    field? :comment, :comment, null: true
    field? :inline_thread_id, :id, null: true
  end

  object :activity_content_resource_hub_link_created, for: Operately.Activities.Content.ResourceHubLinkCreated do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :link, :resource_hub_link, null: true
  end

  object :activity_content_resource_hub_link_edited, for: Operately.Activities.Content.ResourceHubLinkEdited do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :link, :resource_hub_link, null: true

    field? :previous_name, :string, null: true
    field? :previous_type, :string, null: true
    field? :previous_url, :string, null: true
  end

  object :activity_content_resource_hub_link_deleted, for: Operately.Activities.Content.ResourceHubLinkDeleted do
    field? :link_name, :string, null: true
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :link, :resource_hub_link, null: true
  end

  object :activity_content_resource_hub_link_commented, for: Operately.Activities.Content.ResourceHubLinkCommented do
    field? :goal, :goal, null: true
    field? :project, :project, null: true
    field? :space, :space, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :link, :resource_hub_link, null: true
    field? :comment, :comment, null: true
  end

  object :activity_content_project_discussion_submitted, for: Operately.Activities.Content.ProjectDiscussionSubmitted do
    field :title, :string, null: true
    field :project, :project, null: false
    field :discussion, :discussion, null: true
  end

  object :activity_content_project_review_acknowledged do
    field? :project_id, :string, null: true
    field? :review_id, :string, null: true
    field? :project, :project, null: true
  end

  object :activity_content_project_timeline_edited, for: Operately.Activities.Content.ProjectTimelineEdited do
    field? :project, :project, null: true
    field? :old_start_date, :date, null: true
    field? :new_start_date, :date, null: true
    field? :old_end_date, :date, null: true
    field? :new_end_date, :date, null: true
    field? :new_milestones, list_of(:activity_milestone), null: true
    field? :updated_milestones, list_of(:activity_milestone), null: true
  end

  object :activity_milestone, for: [Operately.Activities.Content.ProjectTimelineEdited.MilestoneUpdate, Operately.Activities.Content.ProjectTimelineEdited.NewMilestones] do
    field :id, :string
    field :title, :string
    field :deadline_at, :date
  end

  object :update_content_project_milestone_deadline_changed do
    field? :old_deadline, :string, null: true
    field? :new_deadline, :string, null: true
    field? :milestone, :milestone, null: true
  end

  object :activity_content_goal_check_in, for: Operately.Activities.Content.GoalCheckIn do
    field? :goal_id, :string, null: true
    field? :goal, :goal, null: true
    field? :update, :goal_progress_update, null: true

    field? :old_timeframe, :timeframe, null: true
    field? :new_timeframe, :timeframe, null: true
  end

  object :activity_content_discussion_posting, for: Operately.Activities.Content.DiscussionPosting do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :title, :string, null: true
    field? :discussion_id, :string, null: true
    field? :space, :space, null: true
    field? :discussion, :discussion, null: true
  end

  object :activity_content_task_name_updating, for: Operately.Activities.Content.TaskNameUpdating do
    field :space, :space, null: false
    field :project, :project, null: true
    field :task, :task, null: true
    field :old_name, :string, null: false
    field :new_name, :string, null: false
  end

  object :activity_content_task_description_change, for: Operately.Activities.Content.TaskDescriptionChange do
    field :task, :task, null: true
    field :space, :space, null: true
    field :project_name, :string, null: false
    field :has_description, :boolean, null: false
    field :description, :string, null: true
  end

  object :activity_content_task_due_date_updating, for: Operately.Activities.Content.TaskDueDateUpdating do
    field :space, :space, null: false
    field :project, :project, null: true
    field :task, :task, null: true
    field :task_name, :string, null: true
    field :old_due_date, :contextual_date, null: false
    field :new_due_date, :contextual_date, null: false
  end

  object :activity_content_task_archive_updating, for: Operately.Activities.Content.TaskArchiveUpdating do
    field :space, :space, null: false
    field :project, :project, null: true
    field :task, :task, null: true
    field :name, :string, null: false
    field :archived, :boolean, null: false
  end

  object :activity_content_task_status_updating, for: Operately.Activities.Content.TaskStatusUpdating do
    field :space, :space, null: false
    field :project, :project, null: true
    field :task, :task, null: true
    field :old_status, :task_status, null: false
    field :new_status, :task_status, null: false
    field :name, :string, null: false
  end

  object :activity_content_milestone_title_updating, for: Operately.Activities.Content.MilestoneTitleUpdating do
    field :project, :project, null: false
    field :milestone, :milestone, null: true
    field :old_title, :string, null: false
    field :new_title, :string, null: false
  end

  object :activity_content_milestone_due_date_updating, for: Operately.Activities.Content.MilestoneDueDateUpdating do
    field :project, :project, null: false
    field :milestone, :milestone, null: true
    field :milestone_name, :string, null: false
    field :old_due_date, :contextual_date, null: false
    field :new_due_date, :contextual_date, null: false
  end

  object :activity_content_milestone_description_updating, for: Operately.Activities.Content.MilestoneDescriptionUpdating do
    field :project, :project, null: false
    field :milestone, :milestone, null: true
    field :milestone_name, :string, null: false
    field :has_description, :boolean, null: false
    field :description, :string, null: true
  end

  object :activity_content_goal_description_changed, for: Operately.Activities.Content.GoalDescriptionChanged do
    field :goal, :goal, null: true
    field :goal_name, :string, null: false
    field :has_description, :boolean, null: false
    field :old_description, :string, null: true
    field :new_description, :string, null: true
  end

  object :activity_content_project_description_changed, for: Operately.Activities.Content.ProjectDescriptionChanged do
    field :project, :project, null: false
    field :project_name, :string, null: false
    field :has_description, :boolean, null: false
    field :description, :string, null: true
  end

  object :activity_content_task_adding, for: Operately.Activities.Content.TaskAdding do
    field? :board_id, :id, null: true
    field :space, :space
    field :project, :project, null: true
    field :milestone, :milestone, null: true
    field :task, :task, null: true
    field :task_name, :string, null: false
  end

  object :activity_content_task_assignee_updating, for: Operately.Activities.Content.TaskAssigneeUpdating do
    field :space, :space, null: false
    field :project, :project, null: true
    field :task, :task, null: true
    field :old_assignee, :person
    field :new_assignee, :person
    field :added_assignees, list_of(:person), null: false
    field :removed_assignees, list_of(:person), null: false
  end

  object :activity_content_task_moving, for: Operately.Activities.Content.TaskMoving do
    field? :origin_board_id, :id, null: true
    field? :destination_board_id, :id, null: true
    field :task, :task, null: true
    field :task_name, :string, null: false
    field :origin_type, :task_type, null: false
    field :destination_type, :task_type, null: false
    field :origin_project, :project, null: true
    field :origin_space, :space, null: true
    field :destination_project, :project, null: true
    field :destination_space, :space, null: true
  end

  object :activity_content_task_deleting, for: Operately.Activities.Content.TaskDeleting do
    field :company, :company
    field :space, :space
    field :project, :project, null: true
    field :task_name, :string
  end

  object :update do
    field? :id, :string, null: true
    field? :title, :string, null: true
    field? :inserted_at, :datetime, null: true
    field? :updated_at, :datetime, null: true
    field? :acknowledged, :boolean, null: true
    field? :acknowledged_at, :datetime, null: true
    field? :updatable_id, :string, null: true
    field? :project, :project, null: true
    field? :acknowledging_person, :person, null: true
    field? :message, :string, null: true
    field? :message_type, :string, null: true
    field? :comments, list_of(:comment), null: true
    field? :author, :person, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :content, :update_content, null: true
    field? :comments_count, :integer, null: true
  end

  object :activity_content_goal_created, for: Operately.Activities.Content.GoalCreated do
    field? :goal, :goal, null: true
  end

  object :activity_content_project_check_in_acknowledged, for: Operately.Activities.Content.ProjectCheckInAcknowledged do
    field? :project_id, :string, null: true
    field? :check_in_id, :string, null: true
    field? :project, :project, null: true
    field? :check_in, :project_check_in, null: true
  end

  object :activity_content_project_retrospective_acknowledged, for: Operately.Activities.Content.ProjectRetrospectiveAcknowledged do
    field? :project_id, :string, null: true
    field? :retrospective_id, :string, null: true
    field? :project, :project, null: true
    field? :retrospective, :project_retrospective, null: true
  end

  object :update_content_project_contributor_added do
    field? :contributor_id, :string, null: true
    field? :contributor_role, :string, null: true
    field? :contributor, :person, null: true
  end

  object :update_space_tools_payload do
    field? :tasks_enabled, :boolean, null: false
    field? :discussions_enabled, :boolean, null: false
    field? :resource_hub_enabled, :boolean, null: false
    field? :kpis_enabled, :boolean, null: false
    field? :templates_enabled, :boolean, null: false
  end

  object :space_tool_settings do
    field :tasks_enabled, :boolean, null: false
    field :discussions_enabled, :boolean, null: false
    field :resource_hub_enabled, :boolean, null: false
    field :kpis_enabled, :boolean, null: false
    field :templates_enabled, :boolean, null: false
  end

  object :space_tools, for: Operately.Groups.SpaceTools do
    field :tasks_enabled, :boolean, null: false
    field :discussions_enabled, :boolean, null: false
    field :resource_hub_enabled, :boolean, null: false
    field :kpis_enabled, :boolean, null: false
    field :templates_enabled, :boolean, null: false

    field :projects, list_of(:project), null: true
    field :goals, list_of(:goal), null: true
    field :messages_boards, list_of(:messages_board), null: true
    field :resource_hubs, list_of(:resource_hub), null: true
    field :tasks, list_of(:task), null: true
    field? :task_boards, list_of(:task_board_summary), null: true
    field :kpis, list_of(:kpi), null: true
    field :templates, list_of(:project_template), null: true
  end

  object :blob_creation_input do
    field? :filename, :string, null: true
    field? :size, :integer, null: true
    field? :content_type, :string, null: true
    field? :width, :integer, null: true
    field? :height, :integer, null: true
  end

  object :blob_creation_output do
    field? :id, :string, null: true
    field? :url, :string, null: true
    field? :signed_upload_url, :string, null: true
    # "direct", "multipart"
    field? :upload_strategy, :string, null: true
  end

  enum(:blob_storage_type, values: Ecto.Enum.values(Operately.Blobs.Blob, :storage_type))

  object :blob, for: Operately.Blobs.Blob do
    field? :storage_type, :blob_storage_type, null: true
    field? :id, :string, null: true
    field? :status, :string, null: true
    field? :filename, :string, null: true
    field? :size, :integer, null: true
    field? :content_type, :string, null: true
    field? :height, :integer, null: true
    field? :width, :integer, null: true
    field? :url, :string, null: true
  end

  object :resource_hub_summary, for: Operately.ResourceHubs.Summary do
    field :id, :id
    field :name, :string
    field :position, :integer, null: false
    field :is_default, :boolean
  end

  object :resource_hub, for: Operately.ResourceHubs.ResourceHub do
    field :id, :string, null: false
    field :name, :string, null: false
    field? :description, :string, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
    field? :goal, :goal, null: true
    field? :nodes, list_of(:resource_hub_node), null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :permissions, :resource_hub_permissions, null: true
    field? :position, :integer, null: true
    field? :inserted_at, :date, null: true
    field? :updated_at, :date, null: true
  end

  object :resource_hub_permissions, for: Operately.ResourceHubs.Permissions do
    field? :can_comment_on_document, :boolean, null: true
    field? :can_comment_on_file, :boolean, null: true
    field? :can_comment_on_link, :boolean, null: true
    field? :can_copy_folder, :boolean, null: true
    field? :can_create_document, :boolean, null: true
    field? :can_create_folder, :boolean, null: true
    field? :can_create_file, :boolean, null: true
    field? :can_create_link, :boolean, null: true
    field? :can_delete_document, :boolean, null: true
    field? :can_delete_file, :boolean, null: true
    field? :can_delete_folder, :boolean, null: true
    field? :can_delete_link, :boolean, null: true
    field? :can_edit_document, :boolean, null: true
    field? :can_edit_parent_folder, :boolean, null: true
    field? :can_edit_file, :boolean, null: true
    field? :can_edit_link, :boolean, null: true
    field? :can_rename_folder, :boolean, null: true
    field? :can_rename_hub, :boolean, null: true
    field? :can_view, :boolean, null: true
  end

  enum :inline_thread_resource_type, values: Operately.Comments.InlineThread.resource_types()
  enum :inline_anchor_status, values: Operately.Comments.InlineAnchor.statuses()

  object :inline_anchor, for: Operately.Comments.InlineAnchor do
    field :source_version, :integer, null: false
    field :source_from, :integer, null: false
    field :source_to, :integer, null: false
    field :quote, :string, null: false
    field :prefix, :string, null: false
    field :suffix, :string, null: false
    field :current_version, :integer, null: false
    field :current_from, :integer, null: true
    field :current_to, :integer, null: true
    field :status, :inline_anchor_status, null: false
  end

  object :inline_thread, for: Operately.Comments.InlineThread do
    field :id, :id, null: false
    field :resource_type, :inline_thread_resource_type, null: false
    field :resource_id, :id, null: false
    field :author, :person, null: true
    field :resolved_at, :string, null: true
    field :resolved_by, :person, null: true
    field :inserted_at, :string, null: false
    field :anchor, :inline_anchor, null: false
    field :messages, list_of(:comment), null: false
    field :earlier_reply_count, :integer, null: false
  end

  object :document_version, for: Operately.ResourceHubs.DocumentVersion do
    field :id, :string, null: false
    field :version_number, :integer, null: false
    field :title, :string, null: false
    field? :editor, :person, null: true
    field :origin, :string, null: false
    field? :restored_from_version_number, :integer, null: true
    field :inserted_at, :string, null: false
    field :is_current, :boolean, null: false
    field :title_changed, :boolean, null: false
    field :content_changed, :boolean, null: false
    field? :content, :json, null: true
  end

  object :resource_hub_folder, for: Operately.ResourceHubs.Folder do
    field :id, :string, null: false
    field? :url, :string
    field? :resource_hub_id, :string, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
    field? :goal, :goal, null: true
    field? :name, :string, null: true
    field? :description, :string, null: true
    field? :nodes, list_of(:resource_hub_node), null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :permissions, :resource_hub_permissions, null: true
    field? :path_to_folder, list_of(:resource_hub_folder), null: true
    field? :children_count, :integer, null: true
    field? :parent_folder_id, :string, null: true
  end

  object :public_document, for: Operately.ResourceHubs.PublicDocument do
    field :name, :string, null: false
    field :content, :string, null: false
    field :published_at, :datetime, null: false
    field :updated_at, :datetime, null: false
  end

  object :resource_hub_document, for: Operately.ResourceHubs.Document do
    field? :public_url, :string, null: true
    field :id, :string, null: false
    field? :url, :string
    field? :author, :person, null: true
    field :resource_hub_id, :string, null: false
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
    field? :goal, :goal, null: true
    field? :parent_folder, :resource_hub_folder, null: true
    field :parent_folder_id, :string, null: false
    field :name, :string, null: false
    field :content, :string, null: false
    field :state, :document_state, null: false
    field? :current_version, :integer, null: true
    field? :versions_count, :integer, null: true
    field :inserted_at, :string, null: false
    field :published_at, :datetime, null: true
    field :updated_at, :date, null: false
    field? :permissions, :resource_hub_permissions, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :comments_count, :integer, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :edit_subscribers, list_of(:subscriber), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :notifications, list_of(:notification), null: true
    field? :path_to_document, list_of(:resource_hub_folder), null: true
  end

  object :resource_hub_file, for: Operately.ResourceHubs.File do
    field :id, :string, null: false
    field? :url, :string
    field? :author, :person, null: true
    field? :resource_hub_id, :string, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
    field? :goal, :goal, null: true
    field? :parent_folder, :resource_hub_folder, null: true
    field? :parent_folder_id, :string, null: true
    field? :name, :string, null: true
    field? :description, :string, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :inserted_at, :string, null: true
    field? :permissions, :resource_hub_permissions, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :comments_count, :integer, null: true
    field :type, :string, null: false
    field? :size, :integer, null: true
    field? :blob, :blob, null: true
    field? :original_blob_url, :string, null: true
    field? :path_to_file, list_of(:resource_hub_folder), null: true
  end

  object :resource_hub_uploaded_file do
    field? :blob_id, :string, null: true
    field? :preview_blob_id, :string, null: true
    field? :name, :string, null: true
    field? :description, :string, null: true
  end

  enum(:resource_hub_link_type, values: Operately.ResourceHubs.Link.valid_types())

  object :resource_hub_link, for: Operately.ResourceHubs.Link do
    field :id, :string, null: false
    field? :author, :person, null: true
    field? :resource_hub_id, :string, null: true
    field? :resource_hub, :resource_hub, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
    field? :goal, :goal, null: true
    field? :parent_folder, :resource_hub_folder, null: true
    field? :parent_folder_id, :string, null: true
    field :name, :string, null: false
    field :url, :string, null: false
    field? :page_url, :string
    field? :description, :string, null: true
    field :type, :resource_hub_link_type, null: false
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :inserted_at, :string, null: true
    field? :permissions, :resource_hub_permissions, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :path_to_link, list_of(:resource_hub_folder), null: true
    field? :notifications, list_of(:notification), null: true
    field? :comments_count, :integer, null: true
  end

  object :resource_hub_node, for: Operately.ResourceHubs.Node do
    field? :path_to_node, list_of(:resource_hub_folder), null: true
    field? :id, :string, null: true
    field? :name, :string, null: true
    field? :type, :string, null: true
    field? :inserted_at, :string, null: true
    field? :updated_at, :string, null: true
    field? :folder, :resource_hub_folder, null: true
    field? :document, :resource_hub_document, null: true
    field? :file, :resource_hub_file, null: true
    field? :link, :resource_hub_link, null: true
  end

  object :quick_search_discussion, for: Operately.Search.QuickSearchDiscussion do
    field :id, :string, null: false
    field :title, :string, null: false
    field :context, :string, null: false
    field? :url, :string
    field? :project_id, :string, null: true
    field? :goal_id, :string, null: true
  end

  object :quick_search_resource do
    field :id, :string, null: false
    field :name, :string, null: false
    field :context, :string, null: false
    field? :url, :string
  end

  enum :search_result_type,
    values: [
      :resource_hub_folder,
      :resource_hub_document,
      :resource_hub_file,
      :resource_hub_link,
      :project,
      :goal,
      :milestone,
      :task,
      :person,
      :discussion,
      :project_check_in,
      :goal_check_in,
      :project_retrospective
    ]

  enum :search_matched_field, values: [:title, :name, :content, :description, :message]
  enum :search_result_state, values: [:closed, :completed, :archived, :paused]
  enum :search_time_range, values: Operately.Search.CompanyQuery.Filters.time_ranges()
  enum :search_sort, values: Operately.Search.CompanyQuery.Filters.sorts()

  object :search_navigation_target do
    field? :board_id, :id, null: true
    field? :resource_hub_id, :string, null: true
    field? :folder_id, :string, null: true
    field? :document_id, :string, null: true
    field? :file_id, :string, null: true
    field? :link_id, :string, null: true
    field? :space_id, :string, null: true
    field? :project_id, :string, null: true
    field? :goal_id, :string, null: true
    field? :milestone_id, :string, null: true
    field? :task_id, :string, null: true
    field? :person_id, :string, null: true
    field? :discussion_id, :string, null: true
    field? :project_check_in_id, :string, null: true
    field? :goal_check_in_id, :string, null: true
    field? :project_retrospective_id, :string, null: true
  end

  object :search_result, for: Operately.Search.Result do
    field :id, :string, null: false
    field? :url, :string
    field :type, :search_result_type, null: false
    field :title, :string, null: false
    field :context, :string, null: false
    field :matched_field, :search_matched_field, null: false
    field? :snippet, :string, null: true
    field? :state, :search_result_state, null: true
    field :inserted_at, :datetime, null: false
    field :navigation_target, :search_navigation_target, null: false
  end

  object :project_permissions, for: Operately.Projects.Permissions do
    field :can_view, :boolean, null: false
    field :can_comment, :boolean, null: false
    field :can_edit, :boolean, null: false
    field :has_full_access, :boolean, null: false
  end

  object :space_permissions, for: Operately.Groups.Permissions do
    field :can_view, :boolean, null: false
    field :can_comment, :boolean, null: false
    field :can_edit, :boolean, null: false
    field :has_full_access, :boolean, null: false
  end

  union(:activity_data_union,
    types: [
      :activity_event_data_project_create,
      :activity_event_data_milestone_create,
      :activity_event_data_comment_post
    ]
  )

  object :notification, for: Operately.Notifications.Notification do
    field :id, :string, null: false
    field :read, :boolean, null: false
    field :read_at, :datetime, null: true
    field :inserted_at, :datetime, null: false
    field? :activity, :activity, null: true
  end

  object :subscriber, for: Operately.Notifications.Subscriber do
    field? :role, :string, null: true
    field? :priority, :boolean, null: true
    field? :is_subscribed, :boolean, null: true
    field? :person, :person, null: true
  end

  enum(:task_type, values: [:space, :project])
  enum(:task_reminder_type, values: [:before_due, :due_day, :overdue, :on_date])

  object :task_reminder, for: Operately.Tasks.Reminder do
    field :type, :task_reminder_type
    field? :days, :integer, null: true
    field? :date, :date, null: true
  end

  enum :task_board_archive_status, values: [:active, :archived, :all]

  object :task_board, for: Operately.Tasks.TaskBoard do
    field? :space_id, :id, null: true
    field? :project_id, :id, null: true
    field :id, :id, null: false
    field :name, :string, null: false
    field :archived_at, :datetime, null: true
    field :task_statuses, list_of(:task_status), null: false
    field :tasks_kanban_state, :json, null: false
  end

  object :task_board_summary, for: Operately.Tasks.BoardSummary do
    field? :space_id, :id, null: true
    field? :project_id, :id, null: true
    field :id, :id, null: false
    field :name, :string, null: false
    field :position, :integer, null: false
    field :is_default, :boolean, null: false
    field :archived_at, :datetime, null: true
  end

  object :task, for: Operately.Tasks.Task do
    field? :space_id, :id, null: true
    field? :board_id, :id, null: true
    field :id, :string
    field? :url, :string
    field :name, :string
    field? :inserted_at, :date, null: true
    field? :updated_at, :date, null: true
    field? :archived_at, :datetime, null: true
    field? :closed_at, :datetime, null: true
    field? :due_date, :contextual_date, null: true
    field? :reminders, list_of(:task_reminder), null: true
    field? :size, :string, null: true
    field? :priority, :string, null: true
    field? :status, :task_status, null: true
    field? :milestone, :milestone, null: true
    field? :project, :project, null: true
    field? :description, :string, null: true
    field? :assignees, list_of(:person), null: true
    field? :creator, :person, null: true
    field? :project_space, :space, null: true
    field? :space, :space, null: true
    field? :permissions, :project_permissions, null: true
    field? :comments_count, :integer, null: true
    field? :subscription_list, :subscription_list, null: true
    field? :available_statuses, list_of(:task_status), null: true
    field :type, :task_type, null: false
  end

  object :activity_content_discussion_editing, for: Operately.Activities.Content.DiscussionEditing do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :discussion_id, :string, null: true
    field? :title, :string, null: true
    field? :space, :space, null: true
    field? :project, :project, null: true
  end

  union(:panel_linked_resource,
    types: [
      :project
    ]
  )

  object :activity_content_group_edited, for: Operately.Activities.Content.GroupEdited do
    field :company, :company
    field :space, :space
    field :old_name, :string
    field :new_name, :string
    field :old_mission, :string, null: true
    field :new_mission, :string, null: true
  end

  object :activity_content_project_review_request_submitted do
    field? :project_id, :string, null: true
    field? :request_id, :string, null: true
    field? :project, :project, null: true
  end

  object :activity_content_task_assignee_assignment, for: Operately.Activities.Content.TaskAssigneeAssignment do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
    field? :person_id, :string, null: true
  end

  object :goal_permissions, for: Operately.Goals.Permissions do
    field :can_view, :boolean, null: false
    field :can_comment, :boolean, null: false
    field :can_edit, :boolean, null: false
    field :has_full_access, :boolean, null: false
  end

  object :goal_update_permissions, for: Operately.Goals.Update.Permissions do
    field? :can_view, :boolean, null: true
    field? :can_edit, :boolean, null: true
    field? :can_delete, :boolean, null: true
    field? :can_acknowledge, :boolean, null: true
    field? :can_comment, :boolean, null: true
  end

  object :activity_content_project_contributor_addition, for: Operately.Activities.Content.ProjectContributorAddition do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :person_id, :string, null: true
    field? :person, :person, null: true
    field? :project, :project, null: true
  end

  object :activity_content_project_contributors_addition, for: Operately.Activities.Content.ProjectContributorsAddition do
    field? :project, :project, null: true
    field? :contributors, list_of(:project_contributors_addition_contributor), null: true
  end

  object :project_contributors_addition_contributor do
    field? :person, :person, null: true
    field? :responsibility, :string, null: true
  end

  object :activity_content_project_contributor_edited, for: Operately.Activities.Content.ProjectContributorEdited do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :person_id, :string, null: true
    field? :project, :project, null: true
    field? :previous_contributor, :activity_content_project_contributor_edited_contributor, null: true
    field? :updated_contributor, :activity_content_project_contributor_edited_contributor, null: true
  end

  object :activity_content_project_contributor_edited_contributor do
    field? :person_id, :string, null: true
    field? :person, :person, null: true
    field? :role, :string, null: true
    field? :permissions, :integer, null: true
  end

  object :activity_content_project_contributor_removed, for: Operately.Activities.Content.ProjectContributorRemoved do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :person_id, :string, null: true
    field? :person, :person, null: true
    field? :project, :project, null: true
  end

  object :invite_link, for: Operately.InviteLinks.InviteLink do
    field? :id, :string, null: true
    field? :token, :string, null: true
    field? :type, :string, null: true
    field? :company_id, :string, null: true
    field? :author, :person, null: true
    field? :company, :company, null: true
    field? :expires_at, :datetime, null: true
    field? :use_count, :integer, null: true
    field? :is_active, :boolean, null: true
    field? :inserted_at, :datetime, null: true
    field? :allowed_domains, list_of(:string), null: true
  end

  object :activity_event_data_milestone_create do
    field? :title, :string, null: true
  end

  object :activity_content_goal_check_in_acknowledgement, for: Operately.Activities.Content.GoalCheckInAcknowledgement do
    field? :goal, :goal, null: true
    field? :update, :goal_progress_update, null: true
  end

  object :activity_content_goal_retrospective_acknowledged, for: Operately.Activities.Content.GoalRetrospectiveAcknowledged do
    field? :goal, :goal, null: true
    field? :retrospective_id, :string, null: true
  end

  object :activity_content_project_archived, for: Operately.Activities.Content.ProjectArchived do
    field? :project_id, :string, null: true
    field? :project, :project, null: true
  end

  enum(:goal_privacy_values,
    values: [
      :public,
      :internal,
      :confidential,
      :secret
    ]
  )

  enum(:goal_status,
    values: [
      :on_track,
      :achieved,
      :missed,
      :paused,
      :caution,
      :off_track,
      :pending,
      :outdated
    ]
  )

  object :goal, for: Operately.Goals.Goal do
    field :id, :string, null: false
    field? :url, :string
    field :name, :string, null: false
    field :status, :goal_status, null: false

    field? :inserted_at, :date, null: true
    field? :updated_at, :date, null: true
    field? :next_update_scheduled_at, :date, null: true
    field? :parent_goal_id, :string, null: true
    field? :closed_at, :date, null: true
    field? :timeframe, :timeframe, null: true
    field? :description, :string, null: true
    field? :champion, :person, null: true
    field? :reviewer, :person, null: true
    field? :closed_by, :person, null: true
    field? :targets, list_of(:target), null: true
    field? :projects, list_of(:project), null: true
    field? :resource_hub, :resource_hub, null: true
    field? :parent_goal, :goal, null: true
    field? :progress_percentage, :float, null: true
    field? :last_check_in_id, :id, null: true
    field? :last_check_in, :goal_progress_update, null: true
    field? :permissions, :goal_permissions, null: true
    field? :is_closed, :boolean, null: true
    field? :is_outdated, :boolean, null: true
    field? :space, :space, null: true
    field? :my_role, :string, null: true
    field? :access_levels, :access_levels, null: true
    field? :privacy, :goal_privacy_values, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :success, :boolean, null: true
    field? :retrospective, :goal_retrospective, null: true
    field? :checklist, list_of(:goal_check)
  end

  object :goal_check, for: Operately.Goals.Check do
    field :id, :id
    field :name, :string
    field :completed, :boolean
    field :index, :integer
    field :inserted_at, :date
    field :updated_at, :date
  end

  object :goal_retrospective, for: Operately.Goals.Retrospective do
    field :id, :id, null: false
    field :title, :string, null: false
    field :inserted_at, :date, null: false
    field :comment_count, :integer, null: false
    field :author, :person, null: false
    field :content, :string, null: false
    field? :acknowledged_at, :datetime, null: true
    field? :acknowledged_by, :person, null: true
  end

  object :activity_content_project_resuming, for: Operately.Activities.Content.ProjectResuming do
    field? :company_id, :string, null: true
    field? :project_id, :string, null: true
    field? :project, :project, null: true
  end

  object :activity_content_task_reopening, for: Operately.Activities.Content.TaskReopening do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
  end

  enum(:reaction_notification_target_type, values: Ecto.Enum.values(Operately.Activities.Content.ReactionReceived, :target_type))

  object :activity_content_reaction_received, for: Operately.Activities.Content.ReactionReceived do
    field :target_type, :reaction_notification_target_type, null: false
    field :reactor_count, :integer, null: false
    field? :path, :string, null: true
    field? :location, :string, null: true
  end

  object :activity_content_discussion_comment_submitted, for: Operately.Activities.Content.DiscussionCommentSubmitted do
    field? :goal, :goal, null: true
    field :discussion, :discussion, null: true
    field :comment, :comment, null: true
    field :space, :space, null: true
    field? :project, :project, null: true
  end

  object :update_content_project_created do
    field? :creator_role, :string, null: true
    field? :creator, :person, null: true
    field? :champion, :person, null: true
  end

  object :activity_content_goal_discussion_editing, for: Operately.Activities.Content.GoalDiscussionEditing do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :goal_id, :string, null: true
    field? :discussion_id, :string, null: true
    field? :title, :string, null: true
    field? :space, :space, null: true
    field? :goal, :goal, null: true
  end

  object :activity_content_task_status_change, for: Operately.Activities.Content.TaskStatusChange do
    field? :company_id, :string, null: true
    field? :task_id, :string, null: true
    field? :status, :string, null: true
  end

  object :activity_content_task_update, for: Operately.Activities.Content.TaskUpdate do
    field? :company_id, :string, null: true
    field? :task_id, :string, null: true
    field? :name, :string, null: true
  end

  object :activity_event_data_comment_post do
    field? :update_id, :string, null: true
  end

  object :activity_content_project_goal_disconnection, for: Operately.Activities.Content.ProjectGoalDisconnection do
    field? :project, :project, null: true
    field? :goal, :goal, null: true
  end

  enum(:email_preference_values, values: Operately.People.Preferences.Notifications.email_preference_values())

  int_enum(:email_window_minutes, values: Operately.People.Preferences.Notifications.email_window_minutes())

  enum(:time_format, values: Operately.People.Preferences.time_format_values())

  enum :language, values: Operately.I18n.Languages.api_values()

  object :person, for: Operately.People.Person do
    field? :title_setup_pending, :boolean, null: false
    field :id, :string
    field? :url, :string
    field :full_name, :string
    field :title, :string
    field :avatar_url, :string, null: true
    field? :avatar_blob_id, :string, null: true
    field :email, :string
    field :type, :string
    field? :description, :string, null: true

    field? :timezone, :string, null: true
    field? :language, :language, null: true
    field? :time_format, :time_format, null: false
    field? :email_preference, :email_preference_values, null: false
    field? :email_window_minutes, :email_window_minutes, null: false
    field? :send_daily_summary, :boolean, null: false
    field? :daily_summary_delivery_time, :string, null: false
    field? :notify_on_mention, :boolean, null: false
    field? :notify_about_assignments, :boolean, null: false
    field? :suspended, :boolean, null: true
    field? :company, :company, null: true
    field? :manager, :person, null: true
    field? :reports, list_of(:person), null: true
    field? :peers, list_of(:person), null: true
    field? :access_level, :access_options_int, null: true
    field? :has_open_invitation, :boolean, null: true
    field? :invite_link, :invite_link, null: true
    field? :show_dev_bar, :boolean, null: true
    field? :permissions, :person_permissions, null: true
    field? :dismissed_product_release_id, :string, null: true
  end

  object :person_permissions, for: Operately.People.Permissions do
    field :can_edit_profile, :boolean, null: true
  end

  object :project_health do
    field? :status, :string, null: true
    field? :status_comments, :string, null: true
    field? :schedule, :string, null: true
    field? :schedule_comments, :string, null: true
    field? :budget, :string, null: true
    field? :budget_comments, :string, null: true
    field? :team, :string, null: true
    field? :team_comments, :string, null: true
    field? :risks, :string, null: true
    field? :risks_comments, :string, null: true
  end

  object :activity_content_goal_closing, for: Operately.Activities.Content.GoalClosing do
    field :success_status, :success_status
    field :goal, :goal
  end

  object :activity_content_goal_editing, for: Operately.Activities.Content.GoalEditing do
    field? :goal, :goal, null: true
    field? :company_id, :string, null: true
    field? :goal_id, :string, null: true
    field? :old_name, :string, null: true
    field? :new_name, :string, null: true
    field? :old_timeframe, :timeframe, null: true
    field? :new_timeframe, :timeframe, null: true
    field? :old_champion_id, :string, null: true
    field? :new_champion_id, :string, null: true
    field? :old_reviewer_id, :string, null: true
    field? :new_reviewer_id, :string, null: true
    field? :new_champion, :person, null: true
    field? :new_reviewer, :person, null: true
    field? :added_targets, list_of(:target), null: true
    field? :updated_targets, list_of(:goal_editing_updated_target), null: true
    field? :deleted_targets, list_of(:target), null: true
  end

  object :activity_content_task_closing, for: Operately.Activities.Content.TaskClosing do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
  end

  object :update_content_review do
    field? :survey, :string, null: true
    field? :previous_phase, :string, null: true
    field? :new_phase, :string, null: true
    field? :review_reason, :string, null: true
    field? :review_request_id, :string, null: true
  end

  object :update_content_status_update do
    field? :message, :string, null: true
    field? :old_health, :string, null: true
    field? :new_health, :string, null: true
    field? :next_milestone_id, :string, null: true
    field? :next_milestone_title, :string, null: true
    field? :next_milestone_due_date, :string, null: true
    field? :phase, :string, null: true
    field? :phase_start, :string, null: true
    field? :phase_end, :string, null: true
    field? :project_start_time, :string, null: true
    field? :project_end_time, :string, null: true
    field? :health, :project_health, null: true
  end

  object :activity_content_project_closed, for: Operately.Activities.Content.ProjectClosed do
    field? :project, :project, null: true
  end

  object :update_content_project_milestone_completed do
    field? :milestone, :milestone, null: true
  end

  union(:activity_resource_union,
    types: [
      :project,
      :update,
      :milestone,
      :comment
    ]
  )

  object :activity_content_goal_discussion_creation, for: Operately.Activities.Content.GoalDiscussionCreation do
    field? :discussion, :discussion, null: true
    field :goal, :goal, null: false
  end

  enum(:milestone_status, values: Operately.Projects.Milestone.valid_status())

  object :milestone, for: Operately.Projects.Milestone do
    field :id, :string, null: false
    field? :url, :string
    field? :project, :project, null: true
    field? :creator, :person, null: true
    field :title, :string, null: false
    field :status, :milestone_status
    field :inserted_at, :date
    field :timeframe, :timeframe, null: true
    field :completed_at, :date
    field? :description, :string, null: true
    field? :comments, list_of(:milestone_comment), null: true
    field? :comments_count, :integer, null: true
    field? :tasks_kanban_state, :json, null: true
    field? :tasks_ordering_state, list_of(:string), null: true
    field? :permissions, :project_permissions, null: true
    field? :subscription_list, :subscription_list, null: true
    field? :space, :space, null: true
    field? :available_statuses, list_of(:task_status), null: true
  end

  object :activity_content_goal_check_in_edit, for: Operately.Activities.Content.GoalCheckInEdit do
    field? :company_id, :string, null: true
    field? :goal_id, :string, null: true
    field? :check_in_id, :string, null: true
  end

  object :assignments do
    field? :assignments, list_of(:assignment), null: true
  end

  object :company, for: Operately.Companies.Company do
    field :id, :string, null: false
    field :name, :string, null: false
    field? :mission, :string, null: true
    field :setup_completed, :boolean, null: false
    field? :trusted_email_domains, list_of(:string), null: true
    field? :enabled_experimental_features, list_of(:string), null: true
    field? :company_space_id, :string, null: true
    field? :admins, list_of(:person), null: true
    field? :owners, list_of(:person), null: true
    field? :people, list_of(:person), null: true
    field? :member_count, :integer, null: true
    field? :permissions, :company_permissions, null: true
    field? :general_space, :space
  end

  object :company_permissions, for: Operately.Companies.Permissions do
    field :can_view, :boolean, null: false
    field :is_admin, :boolean, null: false
    field :can_manage_billing, :boolean, null: false
    field :can_edit_trusted_email_domains, :boolean, null: false
    field :can_invite_members, :boolean, null: false
    field :can_edit_members, :boolean, null: false
    field :can_remove_members, :boolean, null: false
    field :can_edit_details, :boolean, null: false
    field :can_create_space, :boolean, null: false
    field :can_manage_admins, :boolean, null: false
    field :can_manage_owners, :boolean, null: false
    field :can_edit_members_access_levels, :boolean, null: false
  end

  object :space_setup_input do
    field :name, :string
    field :description, :string
  end

  object :activity_content_goal_timeframe_editing, for: Operately.Activities.Content.GoalTimeframeEditing do
    field? :goal, :goal, null: true
    field? :old_timeframe, :timeframe, null: true
    field? :new_timeframe, :timeframe, null: true
  end

  object :activity_content_task_size_change, for: Operately.Activities.Content.TaskSizeChange do
    field? :company_id, :string, null: true
    field? :space_id, :string, null: true
    field? :task_id, :string, null: true
    field? :old_size, :string, null: true
    field? :new_size, :string, null: true
  end

  object :timeframe, for: Operately.ContextualDates.Timeframe do
    field :contextual_start_date, :contextual_date, null: true
    field :contextual_end_date, :contextual_date, null: true
  end

  enum(:contextual_date_type, values: Operately.ContextualDates.ContextualDate.valid_types())

  object :contextual_date, for: Operately.ContextualDates.ContextualDate do
    field :date_type, :contextual_date_type
    field :value, :string
    field :date, :date
  end

  object :activity_content_project_milestone_commented, for: Operately.Activities.Content.ProjectMilestoneCommented do
    field :project, :project, null: false
    field :milestone, :milestone, null: true
    field :comment_action, :string, null: false
    field :comment, :comment, null: false
  end

  object :activity_content_project_review_submitted do
    field? :project_id, :string, null: true
    field? :review_id, :string, null: true
    field? :project, :project, null: true
  end

  object :comment_thread, for: Operately.Comments.CommentThread do
    field :id, :string, null: false
    field :inserted_at, :date, null: false
    field :title, :string, null: true
    field :message, :string, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :comments, list_of(:comment), null: true
    field? :comments_count, :integer, null: true
    field? :author, :person, null: true
    field? :subscription_list, :subscription_list, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :acknowledged_at, :datetime, null: true
    field? :acknowledged_by, :person, null: true
  end

  enum(:comment_parent_type, values: Operately.Updates.Comment.parent_types())
  enum(:comment_list_entity_type, values: Operately.Updates.Comment.list_entity_types())

  object :comment, for: Operately.Updates.Comment do
    field? :id, :string, null: true
    field? :inserted_at, :datetime, null: true
    field? :content, :string, null: true
    field? :author, :person, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :notification, :notification, null: true
  end

  union(:assignment_resource,
    types: [
      :project,
      :milestone
    ]
  )

  object :activity_content_comment_added, for: Operately.Activities.Content.CommentAdded do
    field? :comment, :comment, null: true
    field? :activity, :activity, null: true
  end

  object :activity_content_company_admin_added, for: Operately.Activities.Content.CompanyAdminAdded do
    field? :company, :company, null: true
    field? :people, list_of(:person), null: true
  end

  object :activity_content_company_owners_adding, for: Operately.Activities.Content.CompanyOwnersAdding do
    field? :company, :company, null: true
    field? :people, list_of(:activity_content_company_owners_adding_person), null: true
  end

  object :activity_content_company_owners_adding_person, for: Operately.Activities.Content.CompanyOwnersAdding.Owner do
    field? :person, :person, null: true
  end

  object :activity_content_company_admin_removed, for: Operately.Activities.Content.CompanyAdminRemoved do
    field? :company, :company, null: true
    field? :person, :person, null: true
  end

  object :activity_content_project_renamed, for: Operately.Activities.Content.ProjectRenamed do
    field? :project, :project, null: true
    field? :old_name, :string, null: true
    field? :new_name, :string, null: true
  end

  object :project_review_request do
    field? :id, :string, null: true
    field? :inserted_at, :date, null: true
    field? :updated_at, :date, null: true
    field? :status, :string, null: true
    field? :review_id, :string, null: true
    field? :content, :string, null: true
    field? :author, :person, null: true
  end

  object :update_content_project_end_time_changed do
    field? :old_end_time, :string, null: true
    field? :new_end_time, :string, null: true
  end

  object :activity_content_goal_reopening, for: Operately.Activities.Content.GoalReopening do
    field? :company_id, :string, null: true
    field? :goal_id, :string, null: true
    field? :message, :string, null: true
    field? :goal, :goal, null: true
  end

  object :activity_content_goal_reparent, for: Operately.Activities.Content.GoalReparent do
    field? :goal, :goal, null: true
    field? :old_parent_goal, :goal, null: true
    field? :new_parent_goal, :goal, null: true
  end

  object :activity_content_project_created, for: Operately.Activities.Content.ProjectCreated do
    field? :project_id, :string, null: true
    field? :project, :project, null: true
  end

  enum(:project_check_in_status, values: Operately.Projects.CheckIn.valid_status())
  enum(:check_in_state, values: Operately.Projects.CheckIn.valid_states())

  object :project_check_in, for: Operately.Projects.CheckIn do
    field :id, :string
    field :status, :project_check_in_status
    field :state, :check_in_state, null: false
    field :inserted_at, :date, null: false
    field :updated_at, :date, null: false
    field :published_at, :datetime, null: true
    field? :scheduled_at, :datetime, null: true
    field :description, :string, null: true
    field :author, :person, null: true
    field :project, :project, null: true
    field :space, :space, null: true
    field :acknowledged_at, :datetime, null: true
    field :acknowledged_by, :person, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :subscription_list, :subscription_list, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :comments_count, :integer, null: true
  end

  object :activity_content_project_check_in_commented, for: Operately.Activities.Content.ProjectCheckInCommented do
    field :project, :project, null: false
    field? :check_in, :project_check_in, null: true
    field :comment, :comment, null: true
  end

  object :activity_content_goal_check_in_commented, for: Operately.Activities.Content.GoalCheckInCommented do
    field :goal, :goal, null: false
    field :update, :goal_progress_update, null: true
    field :comment, :comment, null: true
  end

  object :activity_content_project_retrospective_commented, for: Operately.Activities.Content.ProjectRetrospectiveCommented do
    field :project, :project, null: false
    field :comment, :comment, null: true
  end

  object :update_content_project_start_time_changed do
    field? :old_start_time, :string, null: true
    field? :new_start_time, :string, null: true
  end

  enum(:project_contributor_role, values: Operately.Projects.Contributor.allowed_roles())

  object :project_contributor, for: Operately.Projects.Contributor do
    field :id, :string
    field :responsibility, :string, null: true
    field :role, :project_contributor_role, null: true
    field? :person, :person, null: true
    field :access_level, :access_options_int, null: true
    field? :project, :project, null: true
    field? :permissions, :project_permissions
  end

  object :create_target_input do
    field? :name, :string, null: true
    field? :from, :float, null: true
    field? :to, :float, null: true
    field? :unit, :string, null: true
    field? :index, :integer, null: true
  end

  object :update_target_input do
    field? :id, :id, null: true
    field? :name, :string, null: true
    field? :from, :float, null: true
    field? :to, :float, null: true
    field? :unit, :string, null: true
    field? :index, :integer, null: true
  end

  enum(:project_task_status_color, values: Operately.Tasks.Status.valid_colors())

  object :task_status, for: Operately.Tasks.Status do
    field :id, :string, null: false
    field :label, :string, null: false
    field :color, :project_task_status_color, null: false
    field :index, :integer, null: false
    field :value, :string, null: false
    field :closed, :boolean, null: false
  end

  object :deleted_status_replacement do
    field :deleted_status_id, :string, null: false
    field :replacement_status_id, :string, null: false
  end

  object :add_member_input do
    field :id, :id, null: false
    field :access_level, :access_options_int, null: false
  end

  object :edit_member_permissions_input do
    field :id, :id, null: false
    field :access_level, :access_options_int, null: false
  end

  object :edit_company_member_permissions_input do
    field :id, :id, null: false
    field :access_level, :access_options, null: false
  end

  object :edit_project_timeline_milestone_update_input do
    field :id, :string
    field :title, :string
    field :description, :string, null: true
    field :due_date, :contextual_date
  end

  object :edit_project_timeline_new_milestone_input do
    field :title, :string
    field :description, :string, null: true
    field :due_date, :contextual_date
  end

  enum(:goal_check_in_status, values: Operately.Goals.Update.valid_statuses())

  object :goal_progress_update, for: Operately.Goals.Update do
    field :id, :string, null: false
    field? :status, :goal_check_in_status, null: true
    field :state, :check_in_state, null: false
    field? :message, :string, null: true
    field :inserted_at, :datetime, null: false
    field :updated_at, :datetime, null: false
    field? :published_at, :datetime, null: true
    field? :scheduled_at, :datetime, null: true
    field? :author, :person, null: true
    field? :acknowledged, :boolean, null: true
    field? :acknowledged_at, :datetime, null: true
    field? :acknowledging_person, :person, null: true
    field? :reactions, list_of(:reaction), null: true
    field? :goal_target_updates, list_of(:goal_target_updates), null: true
    field? :checklist, list_of(:goal_check_update), null: true
    field? :comments_count, :integer, null: true
    field? :goal, :goal, null: true
    field? :subscription_list, :subscription_list, null: true
    field? :potential_subscribers, list_of(:subscriber), null: true
    field? :notifications, list_of(:notification), null: true
    field? :timeframe, :timeframe, null: true
    field? :permissions, :goal_update_permissions, null: true
  end

  object :goal_target_updates do
    field? :kpi_id, :id, null: true
    field? :kpi_name, :string, null: true
    field? :kpi_space_id, :id, null: true
    field? :baseline_period, :date, null: true
    field? :id, :string, null: true
    field? :index, :integer, null: true
    field? :name, :string, null: true
    field? :from, :float, null: true
    field? :to, :float, null: true
    field? :unit, :string, null: true
    field? :value, :float, null: true
    field? :previous_value, :float, null: true
  end

  object :goal_check_update do
    field :id, :id
    field :name, :string
    field :completed, :boolean
    field :index, :integer
  end

  enum(:subscription_parent_type,
    values: [
      :project_check_in,
      :project_retrospective,
      :goal_update,
      :message,
      :resource_hub_document,
      :resource_hub_file,
      :resource_hub_link,
      :comment_thread,
      :project,
      :milestone,
      :project_task,
      :space_task,
      :kpi
    ]
  )

  object :subscription_list, for: Operately.Notifications.SubscriptionList do
    field :id, :string, null: false
    field :parent_type, :subscription_parent_type, null: false
    field :send_to_everyone, :boolean, null: false
    field :subscriptions, list_of(:subscription), null: true
  end

  object :subscription, for: Operately.Notifications.Subscription do
    field :id, :string, null: false
    field :type, :string, null: false
    field :canceled, :boolean, null: false
    field :person, :person, null: true
  end

  object :project_contributor_input do
    field :person_id, :id, null: false
    field :responsibility, :string, null: true
    field :access_level, :access_options, null: false
  end

  enum(:work_map_view, values: [:table, :timeline])
  enum(:work_map_sort, values: [:map_order, :name, :due_date, :status, :progress])
  enum(:work_map_column, values: [:name, :status, :progress, :due_date, :space, :champion, :reviewer, :next_step])
  enum(:work_map_filter_field, values: [:work_type, :lifecycle, :name, :goal_status, :project_status, :space, :champion, :due_date, :created_date, :completed_date])
  enum(:work_map_filter_operator, values: [:is, :is_not, :is_any_of, :contains, :does_not_contain, :before, :after])
  enum(:work_map_timeline_scale, values: [:weeks, :months, :quarters])

  object :work_map_filter do
    field :field, :work_map_filter_field, null: false
    field :operator, :work_map_filter_operator, null: false
    field :values, list_of(:string), null: false
  end

  object :work_map_default_view do
    field? :view, :work_map_view, null: false
    field? :sort, :work_map_sort, null: false
    field? :reverse_sort, :boolean, null: false
    field? :columns, list_of(:work_map_column), null: false
    field? :show_kpis, :boolean, null: false
    field? :filters, list_of(:work_map_filter), null: false
    field? :timeline_scale, :work_map_timeline_scale, null: false
  end

  enum(:kpi_cadence, values: Ecto.Enum.values(Operately.Kpis.Kpi, :cadence))

  object :work_map_parent_change do
    field :type, :work_map_item_type, null: false
    field :item_id, :id, null: false
    field :parent_id, :id, null: true
  end

  object :company_kpi_goal do
    field :id, :id, null: false
    field :name, :string, null: false
  end

  object :company_kpi_row, for: Operately.Kpis.CompanyIndex.Row do
    field :kpi, :work_map_kpi, null: false
    field :champion, :person, null: true
    field :active_goals, list_of(:company_kpi_goal), null: false
    field :pinned, :boolean, null: false
  end

  object :work_map_kpi, for: Operately.WorkMaps.WorkMapKpi do
    field :recent_values, list_of(:float), null: false
    field :id, :id, null: false
    field :name, :string, null: false
    field :space_id, :id, null: false
    field :space_name, :string, null: false
    field :unit, :string, null: false
    field :cadence, :kpi_cadence, null: false
    field :value, :float, null: true
    field :period, :date, null: true
  end

  enum(:work_map_item_type, values: [:project, :goal])

  enum(:work_map_item_status,
    values: [
      :on_track,
      :achieved,
      :missed,
      :paused,
      :caution,
      :off_track,
      :pending,
      :outdated
    ]
  )

  enum(:work_map_item_privacy, values: [:public, :internal, :confidential, :secret])
  enum(:work_map_item_state, values: [:active, :paused, :closed])

  object :work_map_milestone, for: Operately.WorkMaps.WorkMapMilestone do
    field :id, :string, null: false
    field :title, :string, null: false
    field :status, :milestone_status, null: false
    field :timeframe, :timeframe, null: true
  end

  object :project_task_completion do
    field :completed_count, :integer, null: false
    field :total_count, :integer, null: false
    field :percentage, :integer, null: false
  end

  object :work_map_item, for: Operately.WorkMaps.WorkMapItem do
    field :id, :string, null: false
    field :parent_id, :string, null: true
    field :name, :string, null: false
    field :state, :work_map_item_state, null: false
    field :status, :work_map_item_status, null: false
    field :task_status, :task_status, null: true
    field? :task_statuses, list_of(:task_status), null: true
    field? :can_edit_task, :boolean, null: true
    field :progress, :float, null: true
    field? :task_completion, :project_task_completion, null: true
    field :space, :space, null: true
    field :space_path, :string, null: true
    field :project, :project, null: true
    field :project_path, :string, null: true
    field :owner, :person, null: true
    field :owner_path, :string, null: true
    field :reviewer, :person, null: true
    field :reviewer_path, :string, null: true
    field :next_step, :string, null: false
    field :is_new, :boolean, null: false
    field? :inserted_at, :datetime, null: false
    field :completed_on, :date, null: true
    field :timeframe, :timeframe, null: true
    field :assigned_at, :datetime, null: true
    field :milestones, list_of(:work_map_milestone), null: false
    field :targets, list_of(:target), null: false
    field :checklist, list_of(:goal_check), null: false
    field :children, list_of(:work_map_item), null: false
    field :type, :work_map_item_type, null: false
    field :item_path, :string, null: false
    field :privacy, :work_map_item_privacy, null: false

    field? :assignees, list_of(:person), null: true
  end

  enum(:success_status, values: [:achieved, :missed])
  enum(:project_tasks_view, values: Operately.Projects.Project.valid_tasks_views())

  object :company_export_run, for: Operately.CompanyTransfers.ExportRun do
    field :id, :id, null: false
    field? :company, :company
    field? :requested_by, :account
    field :status, :string, null: false
    field? :current_step, :string
    field? :percentage, :float
    field? :tables_count, :integer
    field? :rows_count, :integer
    field? :package_blob_id, :id
    field? :package_download_url, :string
    field? :package_size_bytes, :integer
    field? :error_message, :string
    field :inserted_at, :datetime, null: false
    field? :started_at, :datetime
    field? :completed_at, :datetime
  end

  object :company_import_run, for: Operately.CompanyTransfers.ImportRun do
    field :id, :id, null: false
    field? :company, :company
    field? :requested_by, :account
    field :status, :string, null: false
    field? :current_step, :string
    field? :percentage, :float
    field? :tables_count, :integer
    field? :rows_count, :integer
    field? :package_blob_id, :id
    field? :error_message, :string
    field? :validation_errors, :json
    field? :manifest_summary, :json
    field :inserted_at, :datetime, null: false
    field? :started_at, :datetime
    field? :completed_at, :datetime
  end
end
