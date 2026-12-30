defmodule OperatelyWeb.Api.Companies.InviteGuest do
  @moduledoc """
  Invites a guest to the company. Access starts when they accept.
  The link token is only returned for manual delivery. The legacy new_account flag
  indicates that an invitation was issued and does not describe an account.
  """

  use TurboConnect.Mutation
  alias OperatelyWeb.Api.Helpers.CompanyInvitation

  inputs do
    field :full_name, :string, null: false
    field :email, :string, null: false
    field :title, :string, null: false
  end

  outputs do
    field? :invite_link, :invite_link, null: true
    field :new_account, :boolean, null: false
    field? :person_id, :string, null: true
  end

  def call(conn, inputs), do: CompanyInvitation.call(conn, inputs, :guest)
end
