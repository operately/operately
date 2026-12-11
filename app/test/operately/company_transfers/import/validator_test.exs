defmodule Operately.CompanyTransfers.Import.ValidatorTest do
  use Operately.DataCase

  alias Operately.CompanyTransfers.Import.{Package, Validator}
  alias Operately.CompanyTransfers.Package.Limits

  setup do
    {:ok, Factory.setup(%{})}
  end

  test "validate/1 accepts a compatible minimal package" do
    assert :ok = Validator.validate(build_package())
  end

  test "accepts an export with a different Operately version when its resource activities are valid" do
    node_id = Ecto.UUID.generate()
    activity = %{"action" => "resource_hub_file_created", "content" => %{"files" => [%{"node_id" => node_id}]}}

    assert :ok = Validator.validate(package_with_resource_activity(activity, node_id, "1.0.0"))
  end

  test "rejects obsolete deletion events and missing resource nodes even when versions match" do
    existing_node = Ecto.UUID.generate()
    missing_node = Ecto.UUID.generate()

    for {action, content} <- [
          {"resource_hub_link_deleted", %{"node_id" => existing_node}},
          {"resource_hub_document_edited", %{"node_id" => missing_node}},
          {"resource_hub_parent_folder_edited", %{"resource_type" => "folder"}},
          {"resource_hub_file_created", %{"files" => [%{"node_id" => existing_node}, %{"node_id" => missing_node}]}}
        ] do
      activity = %{"action" => action, "content" => content}
      assert {:error, [%{"code" => "unsupported_resource_activities"}]} = Validator.validate(package_with_resource_activity(activity, existing_node, Operately.version()))
    end
  end

  test "validate/1 rejects project discussion activities without a matching project message" do
    project_id = Ecto.UUID.generate()
    discussion_id = Ecto.UUID.generate()

    package =
      build_package(%{
        tables: [
          company_table([company_row()]),
          %{
            "name" => "activities",
            "rows" => [
              %{
                "id" => Ecto.UUID.generate(),
                "action" => "project_discussion_submitted",
                "content" => %{"project_id" => project_id, "discussion_id" => discussion_id}
              }
            ]
          }
        ]
      })

    assert {:error, [%{"code" => "unsupported_project_discussions"}]} = Validator.validate(package)
  end

  test "rejects legacy goal discussion threads and references to another goal's message" do
    goal_id = Ecto.UUID.generate()
    discussion_id = Ecto.UUID.generate()
    message = %{"id" => discussion_id, "goal_id" => goal_id, "author_id" => Ecto.UUID.generate()}
    creation = %{"id" => Ecto.UUID.generate(), "action" => "goal_discussion_creation", "content" => %{"goal_id" => goal_id, "discussion_id" => discussion_id}}

    for action <- ["goal_discussion_creation", "goal_discussion_editing", "discussion_editing"],
        content <- [%{"goal_id" => goal_id, "activity_id" => creation["id"]}, %{"goal_id" => Ecto.UUID.generate(), "discussion_id" => discussion_id}] do
      package =
        build_package(%{
          tables: [
            company_table([company_row()]),
            %{"name" => "messages", "rows" => [message]},
            %{"name" => "activities", "rows" => [creation, %{"action" => action, "id" => Ecto.UUID.generate(), "content" => content}]}
          ]
        })

      assert {:error, [%{"code" => "unsupported_goal_discussions"}]} = Validator.validate(package)
    end
  end

  test "validate/1 rejects packages without exactly one company row" do
    package =
      build_package(%{
        tables: [
          account_table([account_row()])
        ]
      })

    assert {:error, errors} = Validator.validate(package)
    assert find_error(errors, "invalid_company_count")["details"]["count"] == 0
  end

  test "validate/1 rejects packages that exceed configured table, row, or file limits" do
    with_package_limits([max_tables_count: 1, max_rows_count: 1, max_files_count: 0], fn ->
      package =
        build_package(%{
          manifest: %{"files_count" => 1},
          files: [
            %{"path" => "avatars/a.png", "blob_id" => Ecto.UUID.generate()}
          ]
        })

      assert {:error, errors} = Validator.validate(package)

      assert find_limit_error(errors, "max_tables_count")["details"]["actual"] == 2
      assert find_limit_error(errors, "max_rows_count")["details"]["actual"] == 2
      assert find_limit_error(errors, "max_files_count")["details"]["actual"] == 1
    end)
  end

  test "validate/1 rejects duplicate account emails after normalization" do
    package =
      build_package(%{
        tables: [
          company_table([company_row()]),
          account_table([
            account_row(id: Ecto.UUID.generate(), email: "Member@example.com"),
            account_row(id: Ecto.UUID.generate(), email: " member@example.com ")
          ])
        ]
      })

    assert {:error, errors} = Validator.validate(package)

    assert find_error(errors, "duplicate_account_emails")["details"]["emails"] == [
             "member@example.com"
           ]
  end

  test "validate/1 rejects discussion and goal update rows without valid authors" do
    space_discussion_id = Ecto.UUID.generate()
    project_draft_id = Ecto.UUID.generate()
    project_discussion_id = Ecto.UUID.generate()
    invalid_goal_update_id = Ecto.UUID.generate()
    project_id = Ecto.UUID.generate()

    package =
      build_package(%{
        tables: [
          company_table([company_row()]),
          account_table([account_row()]),
          message_table([
            %{
              "id" => space_discussion_id,
              "author_id" => nil,
              "messages_board_id" => Ecto.UUID.generate(),
              "state" => "published"
            },
            %{
              "id" => project_draft_id,
              "author_id" => nil,
              "project_id" => project_id,
              "state" => "draft"
            },
            %{
              "id" => project_discussion_id,
              "author_id" => "invalid",
              "project_id" => project_id,
              "state" => "published"
            }
          ]),
          goal_update_table([
            %{
              "id" => invalid_goal_update_id,
              "author_id" => 123
            }
          ])
        ]
      })

    assert {:error, errors} = Validator.validate(package)

    assert find_error(errors, "invalid_message_authors")["details"]["row_ids"] == [space_discussion_id, project_draft_id, project_discussion_id]
    assert find_error(errors, "invalid_goal_update_authors")["details"]["row_ids"] == [invalid_goal_update_id]
  end

  test "validate/1 accepts packages with matching file metadata" do
    package =
      build_package(%{
        manifest: %{"files_count" => 1},
        files: [
          %{"path" => "avatars/a.png", "blob_id" => Ecto.UUID.generate()}
        ]
      })

    assert :ok = Validator.validate(package)
  end

  test "validate/1 rejects packages whose manifest files_count does not match package files" do
    package =
      build_package(%{
        manifest: %{"files_count" => 2},
        files: [
          %{"path" => "avatars/a.png", "blob_id" => Ecto.UUID.generate()}
        ]
      })

    assert {:error, errors} = Validator.validate(package)
    assert find_error(errors, "file_count_mismatch")["details"]["expected"] == 2
    assert find_error(errors, "file_count_mismatch")["details"]["actual"] == 1
  end

  test "validate/1 rejects invalid file entries" do
    package =
      build_package(%{
        manifest: %{"files_count" => 1},
        files: [
          %{"path" => "../avatars/a.png", "blob_id" => Ecto.UUID.generate()}
        ]
      })

    assert {:error, errors} = Validator.validate(package)
    assert find_error(errors, "invalid_file_entries")["details"]["paths"] == ["../avatars/a.png"]
  end

  test "validate/1 accumulates errors in check order" do
    package =
      build_package(%{
        manifest: %{
          "files_count" => 1
        },
        tables: [
          account_table([account_row(email: "member@example.com"), account_row(email: "member@example.com")]),
          %{
            "name" => "activities",
            "rows" => [
              %{"action" => "project_discussion_submitted", "content" => %{}},
              %{"action" => "resource_hub_file_deleted", "content" => %{}}
            ]
          },
          message_table([%{"id" => Ecto.UUID.generate(), "author_id" => nil}])
        ],
        files: [%{"path" => "files.zip"}]
      })

    assert {:error, errors} = Validator.validate(package)

    assert Enum.map(errors, & &1["code"]) == [
             "invalid_company_count",
             "duplicate_account_emails",
             "unsupported_project_discussions",
             "unsupported_resource_activities",
             "invalid_message_authors",
             "invalid_file_entries"
           ]
  end

  defp build_package(overrides \\ %{}) do
    manifest =
      %{
        "operately_version" => Operately.version()
      }
      |> Map.merge(Map.get(overrides, :manifest, %{}))

    tables = Map.get(overrides, :tables, [company_table([company_row()]), account_table([account_row()])])
    files = Map.get(overrides, :files, [])

    %Package{
      manifest: manifest,
      tables: tables,
      table_map: Map.new(tables, &{&1["name"], &1}),
      files: files
    }
  end

  defp package_with_resource_activity(activity, node_id, version) do
    build_package(%{
      manifest: %{"operately_version" => version},
      tables: [
        company_table([company_row()]),
        %{"name" => "resource_nodes", "rows" => [%{"id" => node_id}]},
        %{"name" => "activities", "rows" => [activity]}
      ]
    })
  end

  defp company_table(rows) do
    %{
      "name" => "companies",
      "rows" => rows
    }
  end

  defp account_table(rows) do
    %{
      "name" => "accounts",
      "rows" => rows
    }
  end

  defp message_table(rows) do
    %{
      "name" => "messages",
      "rows" => rows
    }
  end

  defp goal_update_table(rows) do
    %{
      "name" => "goal_updates",
      "rows" => rows
    }
  end

  defp company_row(opts \\ []) do
    %{
      "id" => Keyword.get(opts, :id, Ecto.UUID.generate()),
      "short_id" => Keyword.get(opts, :short_id, unique_short_id())
    }
  end

  defp account_row(opts \\ []) do
    %{
      "id" => Keyword.get(opts, :id, Ecto.UUID.generate()),
      "email" => Keyword.get(opts, :email, "member-#{System.unique_integer([:positive])}@example.com")
    }
  end

  defp find_error(errors, code) do
    Enum.find(errors, &(&1["code"] == code))
  end

  defp find_limit_error(errors, limit) do
    Enum.find(errors, &(&1["code"] == "package_limit_exceeded" and &1["details"]["limit"] == limit))
  end

  defp with_package_limits(limits, fun) do
    original = Application.get_env(:operately, Limits)
    Application.put_env(:operately, Limits, limits)

    try do
      fun.()
    after
      if original == nil do
        Application.delete_env(:operately, Limits)
      else
        Application.put_env(:operately, Limits, original)
      end
    end
  end

  defp unique_short_id do
    3_000_000 + System.unique_integer([:positive])
  end
end
