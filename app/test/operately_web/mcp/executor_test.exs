defmodule OperatelyWeb.Mcp.ExecutorTest do
  use Operately.DataCase, async: true

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures

  alias Plug.Conn
  alias Operately.Mcp.{AccessToken, Grant}
  alias Operately.People
  alias OperatelyWeb.Mcp.Catalog.Definition
  alias OperatelyWeb.Mcp.Executor

  defmodule StubTool do
    def call(_conn, _arguments), do: {:error, :not_implemented}
  end

  defmodule ForbiddenTool do
    def call(_conn, _arguments), do: {:error, :forbidden}
  end

  defmodule BadRequestTool do
    def call(_conn, _arguments), do: {:error, :bad_request}
  end

  defmodule DetailedBadRequestTool do
    def call(_conn, _arguments) do
      {:error, :bad_request, "Choose a hub", %{code: "default_resource_hub_unavailable", candidates: [%{id: "hub_123"}]}}
    end
  end

  defmodule NotFoundTool do
    def call(_conn, _arguments), do: {:error, :not_found}
  end

  defmodule DetailedNotFoundTool do
    def call(_conn, _arguments), do: {:error, :not_found, "Private resource details"}
  end

  defmodule FailingTool do
    def call(conn, _arguments), do: raise(conn.assigns.failure)
  end

  defmodule DateTimeTool do
    def call(_conn, _arguments) do
      {:ok,
       %{
         assignments: [
           %{
             "due_date" => ~D[2026-11-04],
             "schedule" => %{starts_at: ~U[2026-11-04 10:13:15.123456Z], local_time: ~N[2026-11-04 10:13:15], time: ~T[10:13:15]},
             "completed" => false,
             "completed_at" => nil
           }
         ]
       }}
    end
  end

  test "preserves structured retry details in both error representations", %{conn: conn} do
    definition = Definition.new!(name: "detailed_error", implementation: DetailedBadRequestTool, input_schema: %{"type" => "object", "properties" => %{}})
    assert {:ok, result} = Executor.execute(conn, definition, %{})
    assert result["isError"]
    assert result["structuredContent"]["details"]["code"] == "default_resource_hub_unavailable"
    assert [%{"text" => text}] = result["content"]
    assert Jason.decode!(text) == result["structuredContent"]
  end

  test "serializes nested dates and times consistently in both MCP output representations", %{conn: conn} do
    definition = Definition.new!(name: "date_time", implementation: DateTimeTool, input_schema: %{"type" => "object", "properties" => %{}})

    assert {:ok, result} = Executor.execute(conn, definition, %{})

    assert result["structuredContent"] == %{
             "assignments" => [
               %{
                 "due_date" => "2026-11-04",
                 "schedule" => %{"starts_at" => "2026-11-04T10:13:15.123456Z", "local_time" => "2026-11-04T10:13:15", "time" => "10:13:15"},
                 "completed" => false,
                 "completed_at" => nil
               }
             ]
           }

    assert [%{"type" => "text", "text" => text}] = result["content"]
    assert Jason.decode!(text) == result["structuredContent"]
  end

  test "queue failures return a localized tool error", %{conn: conn} do
    conn = Conn.assign(conn, :failure, %DBConnection.ConnectionError{reason: :queue_timeout, message: "private diagnostic"})
    definition = Definition.new!(name: "failing", implementation: FailingTool, input_schema: %{"type" => "object", "properties" => %{}})

    Gettext.with_locale(OperatelyWeb.Gettext, "pt_BR", fn ->
      assert {:ok, result} = Executor.execute(conn, definition, %{})
      assert result == %{"isError" => true, "content" => [%{"type" => "text", "text" => "O serviço está temporariamente indisponível. Tente novamente."}]}
    end)
  end

  test "unrelated exceptions retain their existing propagation", %{conn: conn} do
    definition = Definition.new!(name: "failing", implementation: FailingTool, input_schema: %{"type" => "object", "properties" => %{}})

    for error <- [%RuntimeError{message: "unrelated"}, %DBConnection.ConnectionError{reason: :error, message: "connection lost"}] do
      conn = Conn.assign(conn, :failure, error)
      assert assert_raise(error.__struct__, fn -> Executor.execute(conn, definition, %{}) end) == error
    end
  end

  defmodule RichTextTool do
    def call(_conn, %{"content" => content}) do
      send(self(), {:tool_source, content})
      {:ok, %{content: content}}
    end
  end

  test "normalizes input and enriches both MCP output representations", %{conn: conn, company: company} do
    profile_url = OperatelyWeb.Paths.person_path(company, conn.assigns.current_person)
    source = Operately.Support.RichText.resource_link(profile_url <> "?tab=about")
    enriched = OperatelyWeb.Api.RichContent.Preparation.prepare_response(conn, source)
    definition = Definition.new!(name: "rich_text", implementation: RichTextTool, input_schema: %{"type" => "object", "properties" => %{"content" => %{"type" => "string"}}})

    assert {:ok, result} = Executor.execute(conn, definition, %{"content" => Jason.encode!(enriched)})
    assert_receive {:tool_source, encoded_source}
    assert Jason.decode!(encoded_source) == source
    assert Jason.decode!(result["structuredContent"]["content"]) == enriched
    assert get_in(enriched, ["content", Access.at(0), "content", Access.at(0), "text"]) == conn.assigns.current_person.full_name <> " - About"
    assert Jason.decode!(hd(result["content"])["text"]) == result["structuredContent"]
  end

  setup do
    account = account_fixture()
    company = company_fixture(%{company_name: "MCP Company"}, account)
    person = People.get_person(account, company)

    conn =
      %Conn{}
      |> Map.put(:assigns, %{
        current_account: account,
        current_company: company,
        current_person: person,
        current_mcp_grant: %Grant{id: Ecto.UUID.generate()},
        current_mcp_access_token: %AccessToken{id: Ecto.UUID.generate()},
        mcp_scopes: ["mcp:read"],
        api_auth_mode: :mcp_oauth
      })

    %{company: company, conn: conn}
  end

  test "executes get_current_company through the live wrapper", %{company: company, conn: conn} do
    assert {:ok, definition} = Executor.fetch_definition("get_current_company")
    assert {:ok, result} = Executor.execute(conn, definition, %{})

    assert [%{"type" => "text", "text" => text}] = result["content"]
    assert result["structuredContent"]["company"]["name"] == company.name
    assert Jason.decode!(text) == result["structuredContent"]
  end

  test "localized tool errors retain protocol fields and literal tool names", %{conn: conn} do
    definition = Definition.new!(name: "literal_tool", implementation: StubTool, input_schema: %{"type" => "object", "properties" => %{}})
    Gettext.with_locale(OperatelyWeb.Gettext, "pt_BR", fn ->
      assert {:ok, result} = Executor.execute(conn, definition, %{})
      assert result == %{"isError" => true, "content" => [%{"type" => "text", "text" => "A ferramenta literal_tool ainda não foi implementada."}]}
    end)
    Gettext.with_locale(OperatelyWeb.Gettext, "nl", fn ->
      assert {:ok, result} = Executor.execute(conn, definition, %{})
      assert hd(result["content"])["text"] == "The literal_tool tool is not implemented yet."
    end)
  end

  test "returns a tool-level error for stubbed wrappers", %{conn: conn} do
    definition =
      Definition.new!(
        name: "stub_tool",
        input_schema: %{"type" => "object", "properties" => %{}, "additionalProperties" => false},
        implementation: StubTool
      )

    assert {:ok, result} = Executor.execute(conn, definition, %{})

    assert result["isError"] == true
    assert result["content"] == [%{"type" => "text", "text" => "The stub_tool tool is not implemented yet."}]
  end

  test "returns a tool-level error for forbidden wrappers", %{conn: conn} do
    definition =
      Definition.new!(
        name: "forbidden_tool",
        input_schema: %{"type" => "object", "properties" => %{}, "additionalProperties" => false},
        implementation: ForbiddenTool
      )

    assert {:ok, result} = Executor.execute(conn, definition, %{})
    assert result["isError"] == true
    assert result["content"] == [%{"type" => "text", "text" => "You do not have permission to perform this operation, or the company is read-only."}]
  end

  test "returns a tool-level error for bad request wrappers", %{conn: conn} do
    definition =
      Definition.new!(
        name: "bad_request_tool",
        input_schema: %{"type" => "object", "properties" => %{}, "additionalProperties" => false},
        implementation: BadRequestTool
      )

    assert {:ok, result} = Executor.execute(conn, definition, %{})
    assert result["isError"] == true
    assert result["content"] == [%{"type" => "text", "text" => "The tool could not complete the request with the provided data."}]
  end

  test "returns unknown tool for missing wrappers" do
    assert {:error, :unknown_tool} == Executor.fetch_definition("missing_tool")
  end

  test "normalizes detailed not-found errors to the same localized generic response", %{conn: conn} do
    definition = Definition.new!(name: "not_found_tool", implementation: NotFoundTool, input_schema: %{"type" => "object", "properties" => %{}})
    detailed_definition = %{definition | implementation: DetailedNotFoundTool}

    for locale <- ["en", "pt_BR"] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        assert {:ok, %{"isError" => true} = result} = Executor.execute(conn, definition, %{})
        assert Executor.execute(conn, detailed_definition, %{}) == {:ok, result}
        refute Jason.encode!(result) =~ "Private resource details"
      end)
    end
  end

  test "requires an authenticated conn" do
    assert {:ok, definition} = Executor.fetch_definition("get_current_company")
    assert {:error, :authenticated_conn_required} = Executor.execute(%Conn{}, definition, %{})
  end
end
