defmodule OperatelyWeb.Api.Types.Scalars do
  use TurboConnect.Types
  alias Operately.Access.Binding

  enum :curated_template_type, values: Operately.CuratedTemplates.Template.types()

  enum :rich_text_resource_type, values: Enum.sort(OperatelyWeb.Api.RichContent.Resources.types())
  enum :rich_text_field, values: OperatelyWeb.Api.RichContent.Resources.fields()

  enum :email_change_outcome, values: Operately.People.EmailChange.outcomes()

  enum :email_change_stage, values: Ecto.Enum.values(Operately.People.EmailChangeRequest, :stage)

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

  enum(:cli_auth_status, values: [:pending, :authenticated, :failed, :no_companies, :expired])

  enum(:account_theme, values: Operately.People.Account.valid_themes())

  enum(:billing_interval, values: Operately.Billing.CompanyBillingAccount.valid_billing_intervals())
  enum(:billing_status, values: Operately.Billing.CompanyBillingAccount.valid_statuses())
  enum(:billing_access_state, values: Operately.Billing.CompanyBillingAccount.valid_access_states())
  enum(:billing_access_state_reason, values: Operately.Billing.CompanyBillingAccount.valid_access_state_reasons())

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

  enum(:review_assignment_due_status, values: Operately.Assignments.Assignment.due_status_values())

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

  enum :project_template_archive_status, values: Operately.ProjectTemplates.archive_statuses()
  enum :project_template_person_role, values: Operately.ProjectTemplates.Person.roles()

  enum :project_template_schedule_resource_type,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.resource_types()

  enum :project_template_schedule_field,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.fields()

  enum :project_template_schedule_reason,
    values: Operately.Operations.ProjectTemplateCreationFromProject.ScheduleValidator.reasons()

  enum(:project_template_resource_type, values: [:folder, :document, :file, :link])
  enum(:project_template_resource_link_type, values: Operately.ProjectTemplates.ResourceLink.valid_types())

  enum :project_template_comment_parent_type, values: Operately.ProjectTemplates.Comment.parent_types()

  enum(:discussion_state, values: Operately.Messages.Message.valid_states())
  enum(:document_state, values: Operately.ResourceHubs.Document.valid_states())

  enum(:activity_scope_type, values: [:person, :company, :space, :project, :milestone, :task, :goal])

  enum(:milestone_comment_action, values: Operately.Comments.MilestoneComment.valid_actions())
  enum :milestone_open_tasks_resolution_action, values: Operately.Projects.Milestone.valid_open_tasks_resolution_actions()

  enum(:blob_storage_type, values: Ecto.Enum.values(Operately.Blobs.Blob, :storage_type))

  enum :inline_thread_resource_type, values: Operately.Comments.InlineThread.resource_types()
  enum :inline_anchor_status, values: Operately.Comments.InlineAnchor.statuses()

  enum(:resource_hub_link_type, values: Operately.ResourceHubs.Link.valid_types())

  enum(:resource_hub_node_type, values: Ecto.Enum.values(Operately.ResourceHubs.Node, :type))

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

  enum(:task_type, values: [:space, :project])
  enum(:task_reminder_type, values: [:before_due, :due_day, :overdue, :on_date])

  enum :task_board_archive_status, values: [:active, :archived, :all]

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

  enum(:reaction_notification_target_type, values: Ecto.Enum.values(Operately.Activities.Content.ReactionReceived, :target_type))

  enum(:email_preference_values, values: Operately.People.Preferences.Notifications.email_preference_values())

  int_enum(:email_window_minutes, values: Operately.People.Preferences.Notifications.email_window_minutes())

  enum(:time_format, values: Operately.People.Preferences.time_format_values())

  enum :language, values: Operately.I18n.Languages.api_values()

  enum(:milestone_status, values: Operately.Projects.Milestone.valid_status())

  enum(:contextual_date_type, values: Operately.ContextualDates.ContextualDate.valid_types())

  enum(:comment_parent_type, values: Operately.Updates.Comment.parent_types())
  enum(:comment_list_entity_type, values: Operately.Updates.Comment.list_entity_types())

  enum(:project_check_in_status, values: Operately.Projects.CheckIn.valid_status())
  enum(:check_in_state, values: Operately.Projects.CheckIn.valid_states())

  enum(:project_contributor_role, values: Operately.Projects.Contributor.allowed_roles())

  enum(:project_task_status_color, values: Operately.Tasks.Status.valid_colors())

  enum(:task_status_display_color, values: Operately.Tasks.Status.display_colors())

  enum(:goal_check_in_status, values: Operately.Goals.Update.valid_statuses())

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

  enum(:work_map_view, values: [:table, :timeline])
  enum(:work_map_sort, values: [:map_order, :name, :due_date, :status, :progress])
  enum(:work_map_column, values: [:name, :status, :progress, :due_date, :space, :champion, :reviewer, :next_step, :last_check_in_date])
  enum(:work_map_filter_field, values: [:work_type, :lifecycle, :name, :goal_status, :project_status, :space, :champion, :due_date, :created_date, :completed_date])
  enum(:work_map_filter_operator, values: [:is, :is_not, :is_any_of, :contains, :does_not_contain, :before, :after])
  enum(:work_map_timeline_scale, values: [:weeks, :months, :quarters])

  enum(:kpi_cadence, values: Ecto.Enum.values(Operately.Kpis.Kpi, :cadence))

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

  enum(:success_status, values: [:achieved, :missed])
  enum(:project_tasks_view, values: Operately.Projects.Project.valid_tasks_views())
end
