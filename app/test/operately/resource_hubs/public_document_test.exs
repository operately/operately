defmodule Operately.ResourceHubs.PublicDocumentTest do
  use Operately.DataCase

  alias Operately.Support.Factory
  alias Operately.ResourceHubs.PublicDocument

  test "localizes only missing mention labels in presentation" do
    unnamed = %{"type" => "mention", "attrs" => %{"id" => "person"}}
    named = put_in(unnamed, ["attrs", "label"], "<Mentioned person>")

    Gettext.with_locale(OperatelyWeb.Gettext, "pt_BR", fn ->
      assert PublicDocument.public_content(unnamed, "token")["text"] == "Pessoa mencionada"
      assert PublicDocument.public_content(named, "token")["text"] == "<Mentioned person>"
    end)

    assert unnamed["attrs"]["label"] == nil
    assert Gettext.with_locale(OperatelyWeb.Gettext, "nl", fn -> PublicDocument.public_content(unnamed, "token")["text"] end) == "Mentioned person"
  end

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator)
    |> Factory.add_document(:document, :hub, state: :published)
  end

  test "private documents and unknown tokens are unavailable", ctx do
    assert ctx.document.public_token == nil
    assert {:error, :not_found} = PublicDocument.get("unknown")
    assert {:error, :not_found} = PublicDocument.get(nil)
  end

  test "reads current content and rejects deleted documents and parents", ctx do
    document = ctx.document |> Ecto.Changeset.change(public_token: "shared") |> Repo.update!()
    assert {:ok, public} = PublicDocument.get("shared")
    assert public.name == document.name

    document |> Ecto.Changeset.change(name: "Updated") |> Repo.update!()
    assert {:ok, %{name: "Updated"}} = PublicDocument.get("shared")

    assert {:ok, _} = Operately.Groups.delete_group(Repo.preload(ctx.space, :company))
    assert {:error, :not_found} = PublicDocument.get("shared")
  end

  test "drafts and deleted documents are never public", ctx do
    document = ctx.document |> Ecto.Changeset.change(public_token: "shared", state: :draft) |> Repo.update!()
    assert {:error, :not_found} = PublicDocument.get("shared")
    document = document |> Ecto.Changeset.change(state: :published) |> Repo.update!()
    document = Repo.preload(document, [:node, :resource_hub])
    assert {:ok, _} = Operately.Operations.ResourceHubDocumentDeleting.run(ctx.creator, document)
    assert {:error, :not_found} = PublicDocument.get("shared")
  end

  test "project and goal documents become unavailable when their parent is deleted", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_resource_hub(:project_hub, :project, :creator)
      |> Factory.add_resource_hub(:goal_hub, :goal, :creator)
      |> Factory.add_document(:project_document, :project_hub)
      |> Factory.add_document(:goal_document, :goal_hub)

    for {document, delete_parent} <- [{ctx.project_document, fn -> Operately.Projects.delete_project(ctx.project) end}, {ctx.goal_document, fn -> Operately.Goals.delete_goal(ctx.goal) end}] do
      document |> Ecto.Changeset.change(public_token: document.id) |> Repo.update!()
      assert {:ok, _} = PublicDocument.get(document.id)
      assert {:ok, _} = delete_parent.()
      assert {:error, :not_found} = PublicDocument.get(document.id)
    end
  end

  test "public content removes mention identifiers and scopes nested attachments" do
    blob_id = Ecto.UUID.generate()
    content = %{"type" => "doc", "content" => [
      %{"type" => "blockquote", "content" => [
        %{"type" => "paragraph", "content" => [
          %{"type" => "mention", "attrs" => %{"id" => "private-person", "label" => "Sam"}},
          %{"type" => "blob", "attrs" => %{"id" => blob_id, "src" => "/blobs/#{blob_id}", "title" => "Diagram"}}
        ]}
      ]}
    ]}

    result = PublicDocument.public_content(content, "token")
    encoded = Jason.encode!(result)
    refute encoded =~ "private-person"
    assert encoded =~ "Sam"
    assert encoded =~ "/public/documents/token/blobs/#{blob_id}"
    assert PublicDocument.blob_ids(content) == [blob_id]
  end
end
