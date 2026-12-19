defmodule OperatelyWeb.Api.Documents.SaveRecovery do
  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.ResourceHubs.DocumentRecovery

  inputs do
    field? :document_id, :id, null: true
    field? :resource_hub_id, :id, null: true
    field? :folder_id, :id, null: true
    field? :revision, :string, null: true
    field :snapshot, :string, null: true
  end

  outputs do
    field :revision, :string, null: true
  end

  def call(conn, inputs) do
    with {:ok, person} <- find_me(conn),
         {:ok, scope} <- DocumentRecovery.authorize(person, inputs, company_read_only(conn)) do
      DocumentRecovery.save(scope, inputs[:revision], inputs.snapshot)
    end
  end
end
