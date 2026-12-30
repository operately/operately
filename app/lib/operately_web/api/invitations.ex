defmodule OperatelyWeb.Api.Invitations do
  alias Operately.Repo
  alias Operately.Billing.EnforceLimits
  alias Operately.InviteLinks
  alias Operately.People

  defmodule GetDeliveryMode do
    use TurboConnect.Query

    outputs do
      field :mode, :string, null: false
    end

    def call(conn, _inputs) do
      with {:ok, _company} <- OperatelyWeb.Api.Helpers.CompanyInvitation.authorized_company(conn) do
        case InviteLinks.InvitationDelivery.mode() do
          {:ok, mode} -> {:ok, %{mode: Atom.to_string(mode)}}
          {:error, :delivery_unavailable} -> {:ok, %{mode: "unavailable"}}
        end
      end
    end
  end

  defmodule GetInviteLinkByToken do
    use TurboConnect.Query
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field(:token, :string)
    end

    outputs do
      field?(:invite_link, :invite_link, null: true)
    end

    def call(_conn, inputs) do
      case InviteLinks.get_invite_link_by_token(inputs[:token]) do
        {:ok, link} -> {:ok, %{invite_link: Serializer.serialize(link, level: :full)}}
        {:error, :not_found} -> {:ok, %{invite_link: nil}}
      end
    end
  end

  defmodule GetInviteLinkAvailability do
    use TurboConnect.Query
    use OperatelyWeb.Api.EndpointHelpers

    inputs do
      field :token, :string
    end

    outputs do
      field? :invite_link, :invite_link, null: true
      field :member_limit_exceeded, :boolean, null: false
    end

    def call(conn, inputs) do
      account = conn.assigns[:current_account]

      case InviteLinks.get_invite_link_by_token(inputs[:token]) do
        {:ok, invite_link} ->
          {:ok,
           %{
             invite_link: Serializer.serialize(invite_link, level: :full),
             member_limit_exceeded: member_limit_exceeded?(invite_link, account)
           }}

        {:error, :not_found} ->
          {:ok, %{invite_link: nil, member_limit_exceeded: false}}
      end
    end

    defp member_limit_exceeded?(%{type: :personal}, _account), do: false
    defp member_limit_exceeded?(%{is_active: false}, _account), do: false

    defp member_limit_exceeded?(invite_link, account) do
      if already_in_company?(account, invite_link.company) do
        false
      else
        EnforceLimits.status(invite_link.company, :member_count, requested_delta: 1).blocked
      end
    end

    defp already_in_company?(nil, _company), do: false

    defp already_in_company?(account, company) do
      not is_nil(People.get_person(account, company))
    end
  end

  defmodule GetCompanyInviteLink do
    use TurboConnect.Mutation

    alias OperatelyWeb.Api.Serializer
    alias Operately.Companies.Company
    alias Operately.Companies.Permissions

    require Logger

    outputs do
      field(:invite_link, :invite_link)
    end

    def call(conn, _inputs) do
      conn
      |> start_transaction()
      |> load_company(conn)
      |> check_permissions(conn)
      |> fetch_or_create_invite_link()
      |> commit()
      |> respond()
    end

    def start_transaction(conn) do
      Ecto.Multi.new() |> Ecto.Multi.put(:me, conn.assigns.current_person)
    end

    def load_company(multi, conn) do
      Ecto.Multi.run(multi, :company, fn _, %{me: me} ->
        Company.get(me, id: conn.assigns.current_company.id)
      end)
    end

    def check_permissions(multi, conn) do
      Ecto.Multi.run(multi, :check_permissions, fn _, %{company: company} ->
        Permissions.check(company.request_info.access_level, :can_invite_members, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    defp fetch_or_create_invite_link(multi) do
      Ecto.Multi.run(multi, :invite_link, fn _, %{me: me, company: company} ->
        InviteLinks.fetch_or_create_invite_link(%{
          company_id: company.id,
          author_id: me.id,
          allowed_domains: []
        })
      end)
    end

    defp commit(multi), do: Repo.transaction(multi)

    def respond(result) do
      case result do
        {:ok, ctx} ->
          invite_link = Repo.preload(ctx.invite_link, [:author, :company])
          {:ok, %{invite_link: Serializer.serialize(invite_link, level: :full)}}

        {:error, :check_permissions, :forbidden, _} ->
          {:error, :not_found}

        e ->
          Logger.error("Failed to create invite link: #{inspect(e)}")
          {:error, :internal_server_error}
      end
    end
  end

  defmodule JoinCompanyViaInviteLink do
    use Gettext, backend: OperatelyWeb.Gettext
    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    alias Operately.Billing.EnforceLimits
    alias Operately.Billing.EnforceLimits.LimitError

    inputs do
      field(:token, :string)
    end

    outputs do
      field?(:company, :company, null: true)
    end

    def call(conn, inputs) do
      with(
        {:ok, account} <- find_account(conn),
        {:ok, person} <- InviteLinks.join_company_via_invite_link(account, inputs.token)
      ) do
        company = Repo.preload(person, :company).company
        response = %{company: Serializer.serialize(company, level: :essential)}

        {:ok, response}
      else
        {:error, :not_found} ->
          {:error, :unauthorized, gettext("Account not found")}

        {:error, :invite_token_not_found} ->
          {:error, :bad_request, gettext("Invalid invite link")}

        {:error, :invite_token_inactive} ->
          {:error, :bad_request, gettext("This invite link is no longer valid")}

        {:error, :invite_token_domain_not_allowed} ->
          {:error, :bad_request, gettext("This invite link is restricted to specific email domains")}

        {:error, :invite_token_invalid} ->
          {:error, :bad_request, gettext("This invite link is no longer valid")}

        {:error, :person_creation_failed} ->
          {:error, :bad_request, gettext("Unable to add you to this company.")}

        {:error, :invite_link_update_failed} ->
          {:error, :bad_request, gettext("Something went wrong while using this invite link.")}

        {:error, %LimitError{} = error} ->
          EnforceLimits.to_api_error(error)
      end
    end
  end

  defmodule UpdateCompanyInviteLink do
    require Logger

    use Gettext, backend: OperatelyWeb.Gettext
    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    alias Operately.Companies.{Company, Permissions}

    inputs do
      field?(:is_active, :boolean)
      field?(:allowed_domains, list_of(:string))
    end

    outputs do
      field?(:invite_link, :invite_link, null: false)
    end

    def call(conn, inputs) do
      conn
      |> start_transaction()
      |> load_company(conn)
      |> check_permissions(conn)
      |> find_link()
      |> update_link(inputs)
      |> commit()
      |> respond()
    end

    def start_transaction(conn) do
      Ecto.Multi.new() |> Ecto.Multi.put(:me, conn.assigns.current_person)
    end

    def load_company(multi, conn) do
      Ecto.Multi.run(multi, :company, fn _, %{me: me} ->
        Company.get(me, id: conn.assigns.current_company.id)
      end)
    end

    def check_permissions(multi, conn) do
      Ecto.Multi.run(multi, :check_permissions, fn _, %{company: company} ->
        Permissions.check(company.request_info.access_level, :can_invite_members, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    def find_link(multi) do
      Ecto.Multi.run(multi, :invite_link, fn _, %{company: company} ->
        InviteLinks.get_invite_link(company.id)
      end)
    end

    def update_link(multi, inputs) do
      Ecto.Multi.run(multi, :updated_invite_link, fn _, %{invite_link: invite_link} ->
        InviteLinks.update_invite_link(invite_link, inputs)
      end)
    end

    defp commit(multi), do: Repo.transaction(multi)

    defp respond({:ok, %{updated_invite_link: link}}) do
      {:ok, %{invite_link: Serializer.serialize(link, level: :essential)}}
    end

    defp respond({:error, :updated_invite_link, %Ecto.Changeset{errors: errors}, _changes}) do
      if Keyword.has_key?(errors, :allowed_domains) do
        {:error, :bad_request, gettext("Enter domain names only, such as example.com."), %{code: "invalid_invite_link_domains"}}
      else
        report_update_failure(:updated_invite_link)
      end
    end

    defp respond({:error, step, _reason, _changes}), do: report_update_failure(step)
    defp respond(_result), do: report_update_failure(:unknown)

    defp report_update_failure(step) do
      Logger.error("Failed to update invite link at transaction step #{step}")
      {:error, :internal_server_error}
    end
  end

  defmodule ResetCompanyInviteLink do
    require Logger

    use TurboConnect.Mutation
    use OperatelyWeb.Api.EndpointHelpers

    alias Operately.Companies.{Company, Permissions}

    outputs do
      field :invite_link, :invite_link
    end

    def call(conn, _inputs) do
      conn
      |> start_transaction()
      |> load_company(conn)
      |> check_permissions(conn)
      |> find_link()
      |> reset_token()
      |> commit()
      |> respond()
    end

    def start_transaction(conn) do
      Ecto.Multi.new() |> Ecto.Multi.put(:me, conn.assigns.current_person)
    end

    def load_company(multi, conn) do
      Ecto.Multi.run(multi, :company, fn _, %{me: me} ->
        Company.get(me, id: conn.assigns.current_company.id)
      end)
    end

    def check_permissions(multi, conn) do
      Ecto.Multi.run(multi, :check_permissions, fn _, %{company: company} ->
        Permissions.check(company.request_info.access_level, :can_invite_members, company_read_only: OperatelyWeb.Api.Helpers.company_read_only(conn))
      end)
    end

    def find_link(multi) do
      Ecto.Multi.run(multi, :invite_link, fn _, %{company: company} ->
        InviteLinks.get_invite_link(company.id)
      end)
    end

    def reset_token(multi) do
      Ecto.Multi.run(multi, :reset_invite_link, fn _, %{invite_link: invite_link} ->
        InviteLinks.reset_invite_link_token(invite_link)
      end)
    end

    defp commit(multi), do: Repo.transaction(multi)

    def respond(result) do
      case result do
        {:ok, %{reset_invite_link: link}} ->
          link = Repo.preload(link, [:author, :company])
          {:ok, %{invite_link: Serializer.serialize(link, level: :full)}}

        {:error, :check_permissions, :forbidden, _} ->
          {:error, :forbidden}

        {:error, :invite_link, :not_found, _} ->
          {:error, :not_found}

        e ->
          Logger.error("Failed to reset invite link: #{inspect(e)}")
          {:error, :internal_server_error}
      end
    end
  end
end
