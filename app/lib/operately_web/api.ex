defmodule OperatelyWeb.Api do
  defmacro common_endpoints do
    quote do
      alias OperatelyWeb.Api.Queries, as: Q
      alias OperatelyWeb.Api.Mutations, as: M
      alias OperatelyWeb.Api.Subscriptions, as: S

      @doc "Get, list, create and manage goals"
      namespace(:goals) do
        query(:get, OperatelyWeb.Api.Goals.Get)
        query(:list, OperatelyWeb.Api.Goals.List)
        query(:list_access_members, OperatelyWeb.Api.Goals.ListAccessMembers)
        query(:list_check_ins, Q.ListGoalCheckIns)
        query(:list_contributors, OperatelyWeb.Api.Goals.ListContributors)
        query(:search_parent_goal, OperatelyWeb.Api.Goals.SearchParentGoal)
        query(:get_check_in, OperatelyWeb.Api.Goals.GetCheckIn)
        query(:get_discussion, OperatelyWeb.Api.Goals.GetDiscussion)
        query(:list_discussions, OperatelyWeb.Api.Goals.ListDiscussions)
        query(:count_children, OperatelyWeb.Api.Goals.CountChildren)

        mutation(:create, OperatelyWeb.Api.Goals.Create)
        # Keep the legacy route available, but expose only update_parent_goal in the CLI catalog and API docs.
        mutation(:change_parent, OperatelyWeb.Api.Goals.UpdateParentGoal, catalog: :omit)
        mutation(:close, OperatelyWeb.Api.Goals.Close)
        mutation(:delete, OperatelyWeb.Api.Goals.Delete)
        mutation(:create_access_members, OperatelyWeb.Api.Goals.CreateAccessMembers)
        mutation(:update_access_member, OperatelyWeb.Api.Goals.UpdateAccessMember)
        mutation(:delete_access_member, OperatelyWeb.Api.Goals.DeleteAccessMember)
        mutation(:update_name, OperatelyWeb.Api.Goals.UpdateName)
        mutation(:update_description, OperatelyWeb.Api.Goals.UpdateDescription)
        mutation(:update_due_date, OperatelyWeb.Api.Goals.UpdateDueDate)
        mutation(:update_start_date, OperatelyWeb.Api.Goals.UpdateStartDate)
        mutation(:update_parent_goal, OperatelyWeb.Api.Goals.UpdateParentGoal)
        mutation(:update_space, OperatelyWeb.Api.Goals.UpdateSpace)

        mutation(:create_target, OperatelyWeb.Api.Goals.CreateTarget)
        mutation(:delete_target, OperatelyWeb.Api.Goals.DeleteTarget)
        mutation(:update_target, OperatelyWeb.Api.Goals.UpdateTarget)
        mutation(:update_target_value, OperatelyWeb.Api.Goals.UpdateTargetValue)
        mutation(:update_target_index, OperatelyWeb.Api.Goals.UpdateTargetIndex)
        mutation(:update_champion, OperatelyWeb.Api.Goals.UpdateChampion)
        mutation(:update_reviewer, OperatelyWeb.Api.Goals.UpdateReviewer)
        mutation(:update_access_levels, OperatelyWeb.Api.Goals.UpdateAccessLevels)

        mutation(:create_check, OperatelyWeb.Api.GoalChecks.Create)
        mutation(:delete_check, OperatelyWeb.Api.GoalChecks.Delete)
        mutation(:reopen, OperatelyWeb.Api.Goals.Reopen)
        mutation(:update_check, OperatelyWeb.Api.GoalChecks.Update)
        mutation(:update_check_index, OperatelyWeb.Api.GoalChecks.UpdateIndex)
        mutation(:toggle_check, OperatelyWeb.Api.GoalChecks.Toggle)

        mutation(:create_check_in, OperatelyWeb.Api.Goals.CreateCheckIn)
        mutation(:update_check_in, OperatelyWeb.Api.Goals.UpdateCheckIn)
        mutation(:acknowledge_check_in, OperatelyWeb.Api.Goals.AcknowledgeCheckIn)
        mutation(:acknowledge_retrospective, OperatelyWeb.Api.Goals.AcknowledgeRetrospective)
        mutation(:delete_check_in, OperatelyWeb.Api.Goals.DeleteCheckIn)
        mutation(:create_discussion, OperatelyWeb.Api.Goals.CreateDiscussion)
        mutation(:update_discussion, OperatelyWeb.Api.Goals.UpdateDiscussion)
        mutation(:publish_discussion, OperatelyWeb.Api.Goals.PublishDiscussion)
        mutation(:discard_discussion, OperatelyWeb.Api.Goals.DiscardDiscussion)
      end

      @doc "Get, list, create and manage projects"
      namespace(:projects) do
        query(:get, OperatelyWeb.Api.Projects.Get)
        query(:list, OperatelyWeb.Api.Projects.List)
        query(:search_parent_goal, OperatelyWeb.Api.Projects.SearchParentGoal)
        query(:search_potential_contributors, OperatelyWeb.Api.Projects.SearchPotentialContributors)
        query(:search, OperatelyWeb.Api.Projects.Search)
        query(:list_milestones, OperatelyWeb.Api.Projects.ListMilestones)
        query(:list_contributors, OperatelyWeb.Api.Projects.ListContributors)
        query(:count_children, OperatelyWeb.Api.Projects.CountChildren)
        query(:get_contributor, OperatelyWeb.Api.Projects.GetContributor)
        query(:get_retrospective, OperatelyWeb.Api.Projects.GetRetrospective)

        mutation(:create, OperatelyWeb.Api.Projects.Create)
        mutation(:close, OperatelyWeb.Api.Projects.Close)
        mutation(:delete_contributor, OperatelyWeb.Api.Projects.DeleteContributor)
        mutation(:move_to_space, OperatelyWeb.Api.Projects.MoveToSpace)
        mutation(:pause, OperatelyWeb.Api.Projects.Pause)
        mutation(:resume, OperatelyWeb.Api.Projects.Resume)
        mutation(:update_due_date, OperatelyWeb.Api.Projects.UpdateDueDate)
        mutation(:update_name, OperatelyWeb.Api.Projects.UpdateName)
        mutation(:update_permissions, OperatelyWeb.Api.Projects.UpdatePermissions)
        mutation(:update_retrospective, OperatelyWeb.Api.Projects.UpdateRetrospective)
        mutation(:acknowledge_retrospective, OperatelyWeb.Api.Projects.AcknowledgeRetrospective)
        mutation(:update_start_date, OperatelyWeb.Api.Projects.UpdateStartDate)
        mutation(:update_champion, OperatelyWeb.Api.Projects.UpdateChampion)
        mutation(:update_reviewer, OperatelyWeb.Api.Projects.UpdateReviewer)
        mutation(:update_parent_goal, OperatelyWeb.Api.Projects.UpdateParentGoal)
        mutation(:create_milestone, OperatelyWeb.Api.Projects.CreateMilestone)
        mutation(:update_milestone, OperatelyWeb.Api.Projects.UpdateMilestone)
        mutation(:update_task_statuses, OperatelyWeb.Api.Wrappers.Projects.UpdateTaskStatuses)
        mutation(:update_tasks_view, OperatelyWeb.Api.Projects.UpdateTasksView)
        mutation(:delete, OperatelyWeb.Api.Projects.DeleteProject)
        mutation(:update_contributor, OperatelyWeb.Api.Projects.UpdateContributor)
        mutation(:update_description, OperatelyWeb.Api.Projects.UpdateDescription)
        mutation(:create_contributor, OperatelyWeb.Api.Projects.CreateContributor)
        mutation(:create_contributors, OperatelyWeb.Api.Projects.CreateContributors)

        query(:get_check_in, OperatelyWeb.Api.Projects.GetCheckIn)
        query(:list_check_ins, OperatelyWeb.Api.Projects.ListCheckIns)
        query(:get_discussion, OperatelyWeb.Api.Projects.Discussions.Get)
        query(:list_discussions, OperatelyWeb.Api.Projects.Discussions.List)

        mutation(:create_check_in, OperatelyWeb.Api.Projects.CreateCheckIn)
        mutation(:update_check_in, OperatelyWeb.Api.Projects.UpdateCheckIn)
        mutation(:acknowledge_check_in, OperatelyWeb.Api.Projects.AcknowledgeCheckIn)
        mutation(:delete_check_in, OperatelyWeb.Api.Projects.DeleteCheckIn)
        mutation(:create_discussion, OperatelyWeb.Api.Projects.Discussions.Create)
        mutation(:update_discussion, OperatelyWeb.Api.Projects.Discussions.Update)
        mutation(:publish_discussion, OperatelyWeb.Api.Projects.Discussions.Publish)
        mutation(:discard_discussion, OperatelyWeb.Api.Projects.Discussions.Discard)

        query(:get_milestone, OperatelyWeb.Api.Projects.GetMilestone)
        query(:list_milestone_tasks, OperatelyWeb.Api.Projects.Milestones.ListTasks)

        mutation(:create_milestone_comment, OperatelyWeb.Api.Projects.CreateMilestoneComment)
        mutation(:delete_milestone, OperatelyWeb.Api.Projects.Milestones.Delete)
        mutation(:update_milestone_title, OperatelyWeb.Api.Projects.Milestones.UpdateTitle)
        mutation(:update_milestone_kanban, OperatelyWeb.Api.Projects.Milestones.UpdateKanban)
        mutation(:update_milestone_due_date, OperatelyWeb.Api.Projects.Milestones.UpdateDueDate)
        mutation(:update_milestone_description, OperatelyWeb.Api.Projects.Milestones.UpdateDescription)
        mutation(:update_milestone_ordering, OperatelyWeb.Api.Projects.Milestones.UpdateOrdering)
      end

      @doc "Get, list, create and manage project templates"
      namespace(:project_templates) do
        query(:get, OperatelyWeb.Api.ProjectTemplates.Get)
        query(:list, OperatelyWeb.Api.ProjectTemplates.List)
        query(:get_discussion, OperatelyWeb.Api.ProjectTemplates.GetDiscussion)
        query(:list_comments, OperatelyWeb.Api.ProjectTemplates.ListComments)

        mutation(:create, OperatelyWeb.Api.ProjectTemplates.Create)
        mutation(:create_from_project, OperatelyWeb.Api.ProjectTemplates.CreateFromProject)
        mutation(:create_project, OperatelyWeb.Api.ProjectTemplates.CreateProject)
        mutation(:duplicate, OperatelyWeb.Api.ProjectTemplates.Duplicate)
        mutation(:archive, OperatelyWeb.Api.ProjectTemplates.Archive)
        mutation(:restore, OperatelyWeb.Api.ProjectTemplates.Restore)
        mutation(:delete, OperatelyWeb.Api.ProjectTemplates.Delete)
        mutation(:update, OperatelyWeb.Api.ProjectTemplates.Update)
        mutation(:create_milestone, OperatelyWeb.Api.ProjectTemplates.CreateMilestone)
        mutation(:update_milestone, OperatelyWeb.Api.ProjectTemplates.UpdateMilestone)
        mutation(:delete_milestone, OperatelyWeb.Api.ProjectTemplates.DeleteMilestone)
        mutation(:create_task, OperatelyWeb.Api.ProjectTemplates.CreateTask)
        mutation(:update_task, OperatelyWeb.Api.ProjectTemplates.UpdateTask)
        mutation(:update_milestone_and_ordering, OperatelyWeb.Api.ProjectTemplates.UpdateMilestoneAndOrdering)
        mutation(:delete_task, OperatelyWeb.Api.ProjectTemplates.DeleteTask)
        mutation(:create_person, OperatelyWeb.Api.ProjectTemplates.CreatePerson)
        mutation(:update_person, OperatelyWeb.Api.ProjectTemplates.UpdatePerson)
        mutation(:delete_person, OperatelyWeb.Api.ProjectTemplates.DeletePerson)
        mutation(:update_task_assignees, OperatelyWeb.Api.ProjectTemplates.UpdateTaskAssignees)
        mutation(:create_discussion, OperatelyWeb.Api.ProjectTemplates.CreateDiscussion)
        mutation(:update_discussion, OperatelyWeb.Api.ProjectTemplates.UpdateDiscussion)
        mutation(:create_comment, OperatelyWeb.Api.ProjectTemplates.CreateComment)
        mutation(:update_comment, OperatelyWeb.Api.ProjectTemplates.UpdateComment)
        mutation(:delete_comment, OperatelyWeb.Api.ProjectTemplates.DeleteComment)
        mutation(:create_folder, OperatelyWeb.Api.ProjectTemplates.CreateFolder)
        mutation(:update_folder, OperatelyWeb.Api.ProjectTemplates.UpdateFolder)
        mutation(:create_document, OperatelyWeb.Api.ProjectTemplates.CreateDocument)
        mutation(:update_document, OperatelyWeb.Api.ProjectTemplates.UpdateDocument)
        mutation(:create_files, OperatelyWeb.Api.ProjectTemplates.CreateFiles, catalog: :omit)
        mutation(:update_file, OperatelyWeb.Api.ProjectTemplates.UpdateFile)
        mutation(:create_link, OperatelyWeb.Api.ProjectTemplates.CreateLink)
        mutation(:update_link, OperatelyWeb.Api.ProjectTemplates.UpdateLink)
        mutation(:delete_resource, OperatelyWeb.Api.ProjectTemplates.DeleteResource)
        mutation(:move_resource, OperatelyWeb.Api.ProjectTemplates.MoveResource)
      end

      @doc "Get, list, create and manage tasks across projects and spaces"
      namespace(:tasks) do
        query(:get, OperatelyWeb.Api.Tasks.Get)
        query(:list, OperatelyWeb.Api.Tasks.List)
        query(:list_potential_assignees, OperatelyWeb.Api.Tasks.ListPotentialAssignees)
        query(:list_task_statuses, OperatelyWeb.Api.Tasks.ListTaskStatuses)
        query(:list_boards, OperatelyWeb.Api.Tasks.ListBoards)
        query(:get_board, OperatelyWeb.Api.Tasks.GetBoard)
        mutation(:update_board_statuses, OperatelyWeb.Api.Tasks.UpdateBoardStatuses)
        mutation(:create_board, OperatelyWeb.Api.Tasks.CreateBoard)
        mutation(:rename_board, OperatelyWeb.Api.Tasks.RenameBoard)
        mutation(:set_default_board, OperatelyWeb.Api.Tasks.SetDefaultBoard)
        mutation(:archive_board, OperatelyWeb.Api.Tasks.ArchiveBoard)
        mutation(:restore_board, OperatelyWeb.Api.Tasks.RestoreBoard)

        mutation(:create, OperatelyWeb.Api.Tasks.Create)
        mutation(:delete, OperatelyWeb.Api.Tasks.Delete)
        mutation(:move, OperatelyWeb.Api.Tasks.Move)
        mutation(:update_name, OperatelyWeb.Api.Tasks.UpdateName)
        mutation(:update_status, OperatelyWeb.Api.Tasks.UpdateStatus)
        mutation(:update_archive, OperatelyWeb.Api.Tasks.UpdateArchive)
        mutation(:update_due_date, OperatelyWeb.Api.Tasks.UpdateDueDate)
        mutation(:update_reminders, OperatelyWeb.Api.Tasks.UpdateReminders)
        mutation(:update_assignee, OperatelyWeb.Api.Tasks.UpdateAssignee)
        mutation(:update_milestone, OperatelyWeb.Api.Tasks.UpdateMilestone)
        mutation(:update_milestone_and_ordering, OperatelyWeb.Api.Tasks.UpdateMilestoneAndOrdering)
        mutation(:update_description, OperatelyWeb.Api.Tasks.UpdateDescription)
      end

      @doc "Get, list, create and manage spaces"
      namespace(:spaces) do
        query(:get, OperatelyWeb.Api.Spaces.Get)
        query(:list, OperatelyWeb.Api.Spaces.List)
        query(:search, OperatelyWeb.Api.Spaces.Search)
        query(:search_potential_members, OperatelyWeb.Api.Spaces.SearchPotentialMembers)
        query(:count_by_access_level, OperatelyWeb.Api.Spaces.CountByAccessLevel)
        query(:list_members, OperatelyWeb.Api.Spaces.ListMembers)
        query(:list_tasks, OperatelyWeb.Api.Spaces.ListTasks)
        query(:list_tools, OperatelyWeb.Api.Spaces.ListTools)
        query(:get_discussion, OperatelyWeb.Api.Spaces.GetDiscussion)
        query(:list_discussions, OperatelyWeb.Api.Spaces.ListDiscussions)

        mutation(:add_members, OperatelyWeb.Api.Spaces.AddMembers)
        mutation(:create, OperatelyWeb.Api.Spaces.Create)
        mutation(:delete, OperatelyWeb.Api.Spaces.Delete)
        mutation(:delete_member, OperatelyWeb.Api.Spaces.DeleteMember)
        mutation(:join, OperatelyWeb.Api.Spaces.Join)
        mutation(:update_task_statuses, OperatelyWeb.Api.Wrappers.Spaces.UpdateTaskStatuses)
        mutation(:update, OperatelyWeb.Api.Spaces.Update)
        mutation(:update_members_permissions, OperatelyWeb.Api.Spaces.UpdateMembersPermissions)
        mutation(:update_permissions, OperatelyWeb.Api.Spaces.UpdatePermissions)
        mutation(:update_tools, OperatelyWeb.Api.Spaces.UpdateTools)
        mutation(:delete_discussion, OperatelyWeb.Api.Spaces.DeleteDiscussion)
        mutation(:create_discussion, OperatelyWeb.Api.Spaces.CreateDiscussion)
        mutation(:publish_discussion, OperatelyWeb.Api.Spaces.PublishDiscussion)
        mutation(:update_discussion, OperatelyWeb.Api.Spaces.UpdateDiscussion)
      end

      @doc "Get, list, create and manage Space KPIs"
      namespace(:kpis) do
        query(:list_company_kpis, OperatelyWeb.Api.Kpis.ListCompanyKpis)
        query(:list_kpis, OperatelyWeb.Api.Kpis.ListKpis)
        query(:get_kpi, OperatelyWeb.Api.Kpis.GetKpi)

        mutation(:create_kpi, OperatelyWeb.Api.Kpis.CreateKpi)
        mutation(:edit_kpi, OperatelyWeb.Api.Kpis.EditKpi)
        mutation(:delete_kpi, OperatelyWeb.Api.Kpis.DeleteKpi)
        mutation(:log_kpi_entry, OperatelyWeb.Api.Kpis.LogKpiEntry)
        mutation(:edit_kpi_entry, OperatelyWeb.Api.Kpis.EditKpiEntry)
        mutation(:delete_kpi_entry, OperatelyWeb.Api.Kpis.DeleteKpiEntry)
        mutation(:add_kpi_annotation, OperatelyWeb.Api.Kpis.AddKpiAnnotation)
        mutation(:edit_kpi_annotation, OperatelyWeb.Api.Kpis.EditKpiAnnotation)
        mutation(:delete_kpi_annotation, OperatelyWeb.Api.Kpis.DeleteKpiAnnotation)
      end

      @doc "Get, list, update and manage user profiles and account settings"
      namespace(:people) do
        query(:get_account, OperatelyWeb.Api.People.GetAccount)
        query(:get_me, OperatelyWeb.Api.People.GetMe)
        query(:list_assignments, OperatelyWeb.Api.People.ListAssignments)
        query(:list_my_tasks, OperatelyWeb.Api.People.ListMyTasks)
        query(:get_assignments_count, OperatelyWeb.Api.People.GetAssignmentsCount)
        query(:list, OperatelyWeb.Api.People.List)
        query(:get, OperatelyWeb.Api.People.Get)
        query(:get_binded, OperatelyWeb.Api.People.GetBinded)
        query(:search, OperatelyWeb.Api.People.Search)
        query(:list_possible_managers, OperatelyWeb.Api.People.ListPossibleManagers)

        mutation(:update, OperatelyWeb.Api.People.Update)
        mutation(:update_theme, OperatelyWeb.Api.People.UpdateTheme)
        mutation(:update_picture, OperatelyWeb.Api.People.UpdatePicture, catalog: :omit)
      end

      @doc "Get, list, update and manage company settings, members, and permissions"
      namespace(:companies) do
        query(:list, OperatelyWeb.Api.Companies.List)
        query(:get, OperatelyWeb.Api.Companies.Get)
        query(:list_activities, OperatelyWeb.Api.Companies.ListActivities)
        query(:get_activity, OperatelyWeb.Api.Companies.GetActivity)
        query(:get_work_map, OperatelyWeb.Api.Companies.GetWorkMap)
        query(:get_flat_work_map, OperatelyWeb.Api.Companies.GetFlatWorkMap)
        query(:quick_search, OperatelyWeb.Api.Companies.QuickSearch)
        query(:search, OperatelyWeb.Api.Companies.Search)

        mutation(:restore_member, OperatelyWeb.Api.Companies.RestoreMember)
        mutation(:convert_member_to_guest, OperatelyWeb.Api.Companies.ConvertMemberToGuest)
        mutation(:create_admins, OperatelyWeb.Api.Companies.CreateAdmins)
        mutation(:update_members_permissions, OperatelyWeb.Api.Companies.UpdateMembersPermissions)
        mutation(:delete_activity, OperatelyWeb.Api.Companies.DeleteActivity)
        mutation(:delete_admin, OperatelyWeb.Api.Companies.DeleteAdmin)
        mutation(:delete_member, OperatelyWeb.Api.Companies.DeleteMember)
        mutation(:delete_trusted_email_domain, OperatelyWeb.Api.Companies.DeleteTrustedEmailDomain)
        mutation(:delete_owner, OperatelyWeb.Api.Companies.DeleteOwner)
        mutation(:update, OperatelyWeb.Api.Companies.Update)
        mutation(:grant_resource_access, OperatelyWeb.Api.Companies.GrantResourceAccess)
      end

      @doc "List, create and manage comments on resources"
      namespace(:comments) do
        query(:list, OperatelyWeb.Api.Comments.List)
        mutation(:create, OperatelyWeb.Api.Comments.Create)
        mutation(:delete, OperatelyWeb.Api.Comments.Delete)
        mutation(:update, OperatelyWeb.Api.Comments.Update)
      end

      @doc "Add or remove emoji reactions to content"
      namespace(:reactions) do
        mutation(:create, OperatelyWeb.Api.Reactions.Create)
        mutation(:delete, OperatelyWeb.Api.Reactions.Delete)
      end

      # Shared resource hub management and content endpoints.
      # The CLI catalog exposes the documents aliases instead of this namespace.
      namespace(:resource_hubs, catalog: :omit) do
        query(:list, OperatelyWeb.Api.ResourceHubs.List)

        mutation(:rename, OperatelyWeb.Api.ResourceHubs.Rename)
        mutation(:create, OperatelyWeb.Api.ResourceHubs.Create)
        mutation(:delete, OperatelyWeb.Api.ResourceHubs.Delete)

        # Content endpoints used by the web app and retained externally for CLI <= 1.6.0.
        query(:get, OperatelyWeb.Api.ResourceHubs.Get)
        query(:list_nodes, OperatelyWeb.Api.ResourceHubs.ListNodes)
        query(:list_drafts, OperatelyWeb.Api.ResourceHubs.ListDrafts)
        query(:get_folder, OperatelyWeb.Api.ResourceHubs.GetFolder)
        query(:search, OperatelyWeb.Api.ResourceHubs.Search)

        mutation(:update_parent_folder, OperatelyWeb.Api.ResourceHubs.UpdateParentFolder)
        mutation(:copy_folder, OperatelyWeb.Api.ResourceHubs.CopyFolder)
        mutation(:create_folder, OperatelyWeb.Api.ResourceHubs.CreateFolder)
        mutation(:delete_folder, OperatelyWeb.Api.ResourceHubs.DeleteFolder)
        mutation(:rename_folder, OperatelyWeb.Api.ResourceHubs.RenameFolder)
      end

      namespace(:documents, catalog: :omit) do
        query(:get, OperatelyWeb.Api.Documents.Get)
        query(:list_versions, OperatelyWeb.Api.Documents.ListVersions)
        query(:get_version, OperatelyWeb.Api.Documents.GetVersion)

        mutation(:create, OperatelyWeb.Api.Documents.Create)
        mutation(:publish, OperatelyWeb.Api.Documents.Publish)
        mutation(:delete, OperatelyWeb.Api.Documents.Delete)
        mutation(:update, OperatelyWeb.Api.Documents.Update)
        mutation(:restore_version, OperatelyWeb.Api.Documents.RestoreVersion)
      end

      namespace(:links, catalog: :omit) do
        query(:get, OperatelyWeb.Api.Links.Get)

        mutation(:create, OperatelyWeb.Api.Links.Create)
        mutation(:delete, OperatelyWeb.Api.Links.Delete)
        mutation(:update, OperatelyWeb.Api.Links.Update)
      end

      namespace(:files, catalog: :omit) do
        query(:get, OperatelyWeb.Api.Files.Get)

        mutation(:create, OperatelyWeb.Api.Files.Create)
        mutation(:delete, OperatelyWeb.Api.Files.Delete)
        mutation(:update, OperatelyWeb.Api.Files.Update)
      end

      @doc "List and manage notifications and subscriptions"
      namespace(:notifications) do
        query(:list, OperatelyWeb.Api.Notifications.List)
        query(:get_unread_count, OperatelyWeb.Api.Notifications.GetUnreadCount)
        query(:is_subscribed, OperatelyWeb.Api.Notifications.IsSubscribed)

        mutation(:update_subscriptions_list, OperatelyWeb.Api.Notifications.UpdateSubscriptionsList)
        mutation(:mark_all_as_read, OperatelyWeb.Api.Notifications.MarkAllAsRead)
        mutation(:mark_as_read, OperatelyWeb.Api.Notifications.MarkAsRead)
        mutation(:mark_many_as_read, OperatelyWeb.Api.Notifications.MarkManyAsRead)
        mutation(:subscribe, OperatelyWeb.Api.Notifications.Subscribe)
        mutation(:unsubscribe, OperatelyWeb.Api.Notifications.Unsubscribe)
      end

      mutation(:create_avatar_blob, OperatelyWeb.Api.Mutations.CreateAvatarBlob, catalog: :omit)
      mutation(:create_blob, OperatelyWeb.Api.Mutations.CreateBlob, catalog: :omit)
      mutation(:mark_blob_uploaded, OperatelyWeb.Api.Mutations.MarkBlobUploaded, catalog: :omit)

      subscription(:assignments_count, S.AssignmentsCount)
      subscription(:reload_comments, S.ReloadComments)
      subscription(:unread_notifications_count, S.UnreadNotificationsCount)
      subscription(:profile_updated, S.ProfileUpdated)
      subscription(:project_updated, S.ProjectUpdated)
      subscription(:document_updated, S.DocumentUpdated)
      subscription(:billing_updated, S.BillingUpdated)
    end
  end

  defmacro internal_endpoints do
    quote do
      namespace :companies do
        query :get_contact_policy, OperatelyWeb.Api.Companies.GetContactPolicy, catalog: :omit
        query :list_contact_policy_statuses, OperatelyWeb.Api.Companies.ListContactPolicyStatuses, catalog: :omit
        query :get_my_profile_policy, OperatelyWeb.Api.Companies.GetMyProfilePolicy, catalog: :omit
        query :get_profile_policy_settings, OperatelyWeb.Api.Companies.GetProfilePolicySettings, catalog: :omit
        mutation :update_contact_policy, OperatelyWeb.Api.Companies.UpdateContactPolicy, catalog: :omit
        mutation :update_profile_policy, OperatelyWeb.Api.Companies.UpdateProfilePolicy, catalog: :omit
      end

      namespace :tasks do
        mutation :update_board_kanban, OperatelyWeb.Api.Tasks.UpdateBoardKanban
        mutation :reorder_boards, OperatelyWeb.Api.Tasks.ReorderBoards
      end

      namespace :resource_hubs do
        mutation :reorder, OperatelyWeb.Api.ResourceHubs.Reorder
      end

      query :get_language, OperatelyWeb.Api.Queries.GetLanguage

      namespace :inline_threads do
        query :list, OperatelyWeb.Api.InlineThreads.List
        query :get, OperatelyWeb.Api.InlineThreads.Get
        mutation :create, OperatelyWeb.Api.InlineThreads.Create
        mutation :reply, OperatelyWeb.Api.InlineThreads.Reply
        mutation :update_message, OperatelyWeb.Api.InlineThreads.UpdateMessage
        mutation :delete_message, OperatelyWeb.Api.InlineThreads.DeleteMessage
        mutation :resolve, OperatelyWeb.Api.InlineThreads.Resolve
        mutation :reopen, OperatelyWeb.Api.InlineThreads.Reopen
      end

      namespace :analytics do
        mutation :sync_context, OperatelyWeb.Api.Analytics.SyncContext
      end

      namespace :rich_content do
        query :resolve_links, OperatelyWeb.Api.RichContent.ResolveLinks
        mutation :set_task_item_checked, OperatelyWeb.Api.RichContent.SetTaskItemChecked
      end

      namespace :documents do
        query :get_recovery, OperatelyWeb.Api.Documents.GetRecovery
        mutation :save_recovery, OperatelyWeb.Api.Documents.SaveRecovery
        query :get_public, OperatelyWeb.Api.Documents.GetPublic
        mutation :update_public_sharing, OperatelyWeb.Api.Documents.UpdatePublicSharing
      end

      namespace :curated_templates do
        query :list, OperatelyWeb.Api.CuratedTemplates.List
        query :get, OperatelyWeb.Api.CuratedTemplates.Get
        query :get_by_id, OperatelyWeb.Api.CuratedTemplates.GetById
        mutation :instantiate, OperatelyWeb.Api.CuratedTemplates.Instantiate
      end

      namespace :people do
        query :get_task_ordering, OperatelyWeb.Api.People.GetTaskOrdering
        query :get_contact_details, OperatelyWeb.Api.People.GetContactDetails, catalog: :omit
        mutation :update_contact_details, OperatelyWeb.Api.People.UpdateContactDetails, catalog: :omit
        mutation :update_task_ordering, OperatelyWeb.Api.People.UpdateTaskOrdering
      end

      common_endpoints()

      mutation(:delete_company, OperatelyWeb.Api.Mutations.DeleteCompany)
      mutation(:add_company_owners, OperatelyWeb.Api.Mutations.AddCompanyOwners)
      mutation(:add_company_trusted_email_domain, OperatelyWeb.Api.Mutations.AddCompanyTrustedEmailDomain)
      mutation(:add_first_company, OperatelyWeb.Api.Mutations.AddFirstCompany)
      mutation(:complete_company_setup, OperatelyWeb.Api.Mutations.CompleteCompanySetup)
      mutation(:request_password_reset, OperatelyWeb.Api.Mutations.RequestPasswordReset)
      mutation(:reset_password, OperatelyWeb.Api.Mutations.ResetPassword)
      mutation(:change_password, OperatelyWeb.Api.Mutations.ChangePassword)
      mutation(:create_account, OperatelyWeb.Api.Signup.CreateAccount)
      mutation(:create_email_activation_code, OperatelyWeb.Api.Signup.CreateEmailActivationCode)
      mutation(:join_company, OperatelyWeb.Api.Mutations.JoinCompany)

      query(:get_theme, OperatelyWeb.Api.Queries.GetTheme)

      namespace(:work_maps) do
        query(:get_settings, OperatelyWeb.Api.WorkMaps.GetSettings)
        query(:get_kpi_pins, OperatelyWeb.Api.WorkMaps.GetKpiPins)
        query(:search_kpis, OperatelyWeb.Api.WorkMaps.SearchKpis)
        mutation(:save_layout_and_hierarchy, OperatelyWeb.Api.WorkMaps.SaveLayoutAndHierarchy)
      end

      namespace(:email_changes) do
        query :get, OperatelyWeb.Api.EmailChanges.Get
        mutation :request, OperatelyWeb.Api.EmailChanges.Request
        mutation :verify_current, OperatelyWeb.Api.EmailChanges.VerifyCurrent
        mutation :resend, OperatelyWeb.Api.EmailChanges.Resend
        mutation :confirm, OperatelyWeb.Api.EmailChanges.Confirm
        mutation :cancel, OperatelyWeb.Api.EmailChanges.Cancel
      end

      namespace(:companies) do
        mutation(:create, OperatelyWeb.Api.Companies.Create)
      end

      namespace(:billing) do
        query(:get, OperatelyWeb.Api.Billing.Get)
        query(:get_catalog, OperatelyWeb.Api.Billing.GetCatalog)
        query(:get_access_state, OperatelyWeb.Api.Billing.GetAccessState)
        query(:get_limit_warnings, OperatelyWeb.Api.Billing.GetLimitWarnings)

        mutation(:change_plan, OperatelyWeb.Api.Billing.ChangePlan)
        mutation(:cancel, OperatelyWeb.Api.Billing.Cancel)
        mutation(:reactivate, OperatelyWeb.Api.Billing.Reactivate)
        mutation(:create_checkout_session, OperatelyWeb.Api.Billing.CreateCheckoutSession)
        mutation(:create_payment_method_session, OperatelyWeb.Api.Billing.CreatePaymentMethodSession)
        mutation(:create_customer_portal_session, OperatelyWeb.Api.Billing.CreateCustomerPortalSession)
        mutation(:refresh, OperatelyWeb.Api.Billing.Refresh)
      end

      namespace(:site_messages) do
        query(:list_active, OperatelyWeb.Api.SiteMessages.ListActive)
      end

      namespace(:product_releases) do
        query(:get_latest, OperatelyWeb.Api.ProductReleases.GetLatest)
        mutation(:dismiss, OperatelyWeb.Api.ProductReleases.Dismiss)
      end

      namespace(:spaces) do
        mutation(:update_kanban, OperatelyWeb.Api.Wrappers.Spaces.UpdateKanban)
      end

      namespace(:projects) do
        mutation(:update_kanban, OperatelyWeb.Api.Wrappers.Projects.UpdateKanban)
      end

      namespace(:invitations) do
        # invitation endpoints are internal-only
        query(:get_invite_link_by_token, OperatelyWeb.Api.Invitations.GetInviteLinkByToken)
        query(:get_invite_link_availability, OperatelyWeb.Api.Invitations.GetInviteLinkAvailability)
        mutation(:join_company_via_invite_link, OperatelyWeb.Api.Invitations.JoinCompanyViaInviteLink)

        # internal: managing invite links and invitations
        mutation(:get_company_invite_link, OperatelyWeb.Api.Invitations.GetCompanyInviteLink)
        mutation(:update_company_invite_link, OperatelyWeb.Api.Invitations.UpdateCompanyInviteLink)
        mutation(:reset_company_invite_link, OperatelyWeb.Api.Invitations.ResetCompanyInviteLink)

        # single user invitations
        mutation(:invite_member, OperatelyWeb.Api.Companies.CreateMember)
        mutation(:invite_guest, OperatelyWeb.Api.Companies.InviteGuest)
        query(:get_delivery_mode, OperatelyWeb.Api.Invitations.GetDeliveryMode)
        query(:get_invitation, OperatelyWeb.Api.Queries.GetInvitation)
        mutation(:new_invitation_token, OperatelyWeb.Api.Mutations.NewInvitationToken)
      end

      namespace(:api_tokens) do
        query(:list, OperatelyWeb.Api.ApiTokens.List)
        mutation(:create, OperatelyWeb.Api.ApiTokens.Create)
        mutation(:set_read_only, OperatelyWeb.Api.ApiTokens.SetReadOnly)
        mutation(:update_name, OperatelyWeb.Api.ApiTokens.UpdateName)
        mutation(:delete, OperatelyWeb.Api.ApiTokens.Delete)
      end

      namespace(:mcp_grants) do
        query(:list, OperatelyWeb.Api.McpGrants.List)
        mutation(:revoke, OperatelyWeb.Api.McpGrants.Revoke)
      end

      namespace(:cli_auth) do
        query(:status, OperatelyWeb.Api.CliAuth.Status)
        query(:company_creation_status, OperatelyWeb.Api.CliAuth.CompanyCreationStatus)

        mutation(:auth_password, OperatelyWeb.Api.CliAuth.AuthPassword)
        mutation(:request_email_code, OperatelyWeb.Api.CliAuth.RequestEmailCode)
        mutation(:auth_email_code, OperatelyWeb.Api.CliAuth.AuthEmailCode)
        mutation(:start_google, OperatelyWeb.Api.CliAuth.StartGoogle)
        mutation(:start_google_signup, OperatelyWeb.Api.CliAuth.StartGoogleSignup)
        mutation(:create_token, OperatelyWeb.Api.CliAuth.CreateToken)
        mutation(:check_account, OperatelyWeb.Api.CliAuth.CheckAccount)
        mutation(:signup, OperatelyWeb.Api.CliAuth.Signup)
        mutation(:setup_company, OperatelyWeb.Api.CliAuth.SetupCompany)
        mutation(:create_company, OperatelyWeb.Api.CliAuth.CreateCompany)
        mutation(:join_company, OperatelyWeb.Api.CliAuth.JoinCompany)
        mutation(:join_with_invite, OperatelyWeb.Api.CliAuth.JoinWithInvite)
      end

      namespace(:company_transfers) do
        query(:get_export_run, OperatelyWeb.Api.CompanyTransfers.GetExportRun)
        query(:list_export_runs, OperatelyWeb.Api.CompanyTransfers.ListExportRuns)
        query(:get_import_run, OperatelyWeb.Api.CompanyTransfers.GetImportRun)
        query(:list_import_runs, OperatelyWeb.Api.CompanyTransfers.ListImportRuns)

        mutation(:create_import_artifact_blobs, OperatelyWeb.Api.CompanyTransfers.CreateImportArtifactBlobs)
        mutation(:start_export, OperatelyWeb.Api.CompanyTransfers.StartExport)
        mutation(:start_import, OperatelyWeb.Api.CompanyTransfers.StartImport)
      end
    end
  end

  defmacro external_endpoints do
    quote do
      common_endpoints()

      namespace(:spaces) do
        mutation(:archive_discussion, OperatelyWeb.Api.RetiredEndpoint, catalog: :omit)
      end

      namespace(:companies) do
        query(:global_search, OperatelyWeb.Api.Wrappers.Companies.GlobalSearch)
        mutation(:create_member, OperatelyWeb.Api.Companies.CreateMember)
        mutation(:invite_guest, OperatelyWeb.Api.Companies.InviteGuest)
      end

      @doc "Browse and manage Docs & Files"
      namespace(:documents) do
        query(:list_hubs, OperatelyWeb.Api.ResourceHubs.List)
        mutation(:create_hub, OperatelyWeb.Api.ResourceHubs.Create)
        mutation(:rename_hub, OperatelyWeb.Api.ResourceHubs.Rename)
        mutation(:delete_hub, OperatelyWeb.Api.ResourceHubs.Delete)
        query(:list_contents, OperatelyWeb.Api.Wrappers.DocsAndFiles.ListContents)
        query(:list_drafts, OperatelyWeb.Api.ResourceHubs.ListDrafts)
        query(:search, OperatelyWeb.Api.Wrappers.DocsAndFiles.Search)
        query(:get_folder, OperatelyWeb.Api.ResourceHubs.GetFolder)
        query(:get_document, OperatelyWeb.Api.Documents.Get)
        query(:list_document_versions, OperatelyWeb.Api.Documents.ListVersions)
        query(:get_document_version, OperatelyWeb.Api.Documents.GetVersion)
        query(:get_link, OperatelyWeb.Api.Links.Get)
        query(:get_file, OperatelyWeb.Api.Files.Get)

        mutation(:create_folder, OperatelyWeb.Api.Wrappers.DocsAndFiles.CreateFolder)
        mutation(:copy_folder, OperatelyWeb.Api.ResourceHubs.CopyFolder)
        mutation(:delete_folder, OperatelyWeb.Api.ResourceHubs.DeleteFolder)
        mutation(:rename_folder, OperatelyWeb.Api.ResourceHubs.RenameFolder)
        mutation(:update_parent_folder, OperatelyWeb.Api.ResourceHubs.UpdateParentFolder)

        mutation(:create_document, OperatelyWeb.Api.Wrappers.DocsAndFiles.CreateDocument)
        mutation(:publish_document, OperatelyWeb.Api.Documents.Publish)
        mutation(:delete_document, OperatelyWeb.Api.Documents.Delete)
        mutation(:update_document, OperatelyWeb.Api.Documents.Update)
        mutation(:restore_document_version, OperatelyWeb.Api.Documents.RestoreVersion)

        mutation(:create_link, OperatelyWeb.Api.Wrappers.DocsAndFiles.CreateLink)
        mutation(:delete_link, OperatelyWeb.Api.Links.Delete)
        mutation(:update_link, OperatelyWeb.Api.Links.Update)

        mutation(:create_file, OperatelyWeb.Api.Wrappers.DocsAndFiles.CreateFile, catalog: :omit)
        mutation(:delete_file, OperatelyWeb.Api.Files.Delete)
        mutation(:update_file, OperatelyWeb.Api.Files.Update)
      end
    end
  end
end
