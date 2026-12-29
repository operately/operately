defmodule OperatelyEE.AdminApi do
  use TurboConnect.Api

  use_types OperatelyEE.AdminApi.Types

  plug OperatelyEE.AdminApi.Plugs.RequireSiteAdmin

  alias OperatelyEE.AdminApi.CuratedTemplates
  alias OperatelyEE.AdminApi.Queries, as: Q
  alias OperatelyEE.AdminApi.Mutations, as: M

  query :get_companies, Q.GetCompanies
  query :get_active_companies, Q.GetActiveCompanies
  query :get_accounts, Q.GetAccounts
  query :get_account_restrictions, Q.GetAccountRestrictions
  query :get_company, Q.GetCompany
  query :get_activities, Q.GetActivities
  query :get_email_settings, Q.GetEmailSettings
  query :get_security_alert_settings, Q.GetSecurityAlertSettings
  query :get_security_limits, Q.GetSecurityLimits
  query :get_update_badge_settings, Q.GetUpdateBadgeSettings
  query :list_billing_plan_definitions, Q.ListBillingPlanDefinitions
  query :list_billing_products, Q.ListBillingProducts
  query :list_site_messages, Q.ListSiteMessages
  query :get_search_index_status, Q.GetSearchIndexStatus

  mutation :delete_account, M.DeleteAccount
  mutation :review_account_restriction, M.ReviewAccountRestriction
  mutation :promote_account_to_site_admin, M.PromoteAccountToSiteAdmin
  mutation :demote_account_from_site_admin, M.DemoteAccountFromSiteAdmin
  mutation :enable_feature, M.EnableFeature
  mutation :disable_features, M.DisableFeatures
  mutation :update_email_settings, M.UpdateEmailSettings
  mutation :update_update_badge_settings, M.UpdateUpdateBadgeSettings
  mutation :update_security_alert_settings, M.UpdateSecurityAlertSettings
  mutation :update_security_limits, M.UpdateSecurityLimits
  mutation :send_test_security_alert, M.SendTestSecurityAlert
  mutation :send_test_email, M.SendTestEmail
  mutation :create_billing_plan_definition, M.CreateBillingPlanDefinition
  mutation :archive_billing_plan_definition, M.ArchiveBillingPlanDefinition
  mutation :unarchive_billing_plan_definition, M.UnarchiveBillingPlanDefinition
  mutation :update_billing_plan_definition, M.UpdateBillingPlanDefinition
  mutation :create_billing_product, M.CreateBillingProduct
  mutation :update_billing_product, M.UpdateBillingProduct
  mutation :archive_billing_product, M.ArchiveBillingProduct
  mutation :set_active_billing_product, M.SetActiveBillingProduct
  mutation :sync_billing_products_from_polar, M.SyncBillingProductsFromPolar
  mutation :create_site_message, M.CreateSiteMessage
  mutation :update_site_message, M.UpdateSiteMessage
  mutation :delete_site_message, M.DeleteSiteMessage
  mutation :start_search_index_maintenance, M.StartSearchIndexMaintenance

  namespace :curated_templates do
    query :list, CuratedTemplates.List
    query :get, CuratedTemplates.Get
    mutation :create, CuratedTemplates.Create
    mutation :update, CuratedTemplates.Update
    mutation :validate, CuratedTemplates.Validate
    mutation :publish, CuratedTemplates.Publish
    mutation :update_metadata, CuratedTemplates.UpdateMetadata
    mutation :delete, CuratedTemplates.Delete
  end
end
