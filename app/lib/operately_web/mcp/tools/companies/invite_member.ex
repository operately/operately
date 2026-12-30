defmodule OperatelyWeb.Mcp.Tools.Companies.InviteMember do
  use OperatelyWeb.Mcp.Tool

  alias OperatelyWeb.Api.Companies.CreateMember, as: Api
  alias OperatelyWeb.Mcp.CollaborationInputs, as: Inputs
  alias OperatelyWeb.Mcp.Helpers

  @impl true
  def definition do
    Definition.new!(
      name: "invite_member",
      title: "Invite Member",
      description: "Invites a member to the connected company.",
      company_mode: :authenticated,
      required_scopes: ["mcp:write"],
      safety_classification: :write,
      sort_order: 210,
      annotations: write_annotations(),
      security_schemes: write_security_schemes(),
      discovery_metadata: %{"category" => "companies"},
      examples: [%{"title" => "Invite member", "arguments" => %{"full_name" => "Alex Morgan", "email" => "alex@example.com"}}],
      input_schema:
        JsonSchema.object(
          %{
            "full_name" => JsonSchema.string("Full name."),
            "email" => JsonSchema.string("Email."),
            "title" => JsonSchema.string("Optional job title. Members can set it after joining.")
          },
          required: ["full_name", "email"]
        ),
      output_schema:
        JsonSchema.object(
          %{
            "invite_link" => JsonSchema.nullable(JsonSchema.any_object()),
            "new_account" => JsonSchema.boolean("Compatibility flag. A private invitation was issued. No account was linked."),
            "person_id" => JsonSchema.nullable(JsonSchema.string("Member ID."))
          },
          required: ["new_account"]
        )
    )
  end

  @impl true
  def call(conn, arguments) do
    with {:ok, inputs} <- decode_inputs(arguments), do: Api.call(conn, inputs)
  end

  defp decode_inputs(arguments) do
    with {:ok, full_name} <- Inputs.string(arguments["full_name"]),
         {:ok, email} <- Inputs.string(arguments["email"]) do
      Helpers.put_present(%{full_name: full_name, email: email}, arguments, "title", :title, &Inputs.string/1)
    end
  end
end
