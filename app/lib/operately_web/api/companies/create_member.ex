defmodule OperatelyWeb.Api.Companies.CreateMember do
  @moduledoc """
  Creates a new company member.
  """

  use TurboConnect.Mutation
  alias OperatelyWeb.Api.Helpers.CompanyInvitation

  inputs do
    field :full_name, :string, null: false
    field :email, :string, null: false
    field? :title, :string, null: false
  end

  outputs do
    field :invite_link, :invite_link, null: false
    field :new_account, :boolean, null: false
    field? :person_id, :string, null: true
  end

  def call(conn, inputs), do: CompanyInvitation.call(conn, inputs, :human)
end
