defmodule Operately.ResourceHubs.DocumentRecoveryTest do
  use ExUnit.Case, async: true

  alias Operately.ResourceHubs.DocumentRecovery

  test "requires either a document or a resource hub" do
    attrs = %{person_id: Ecto.UUID.generate(), revision: Ecto.UUID.generate(), snapshot: "private"}
    hub = Map.put(attrs, :resource_hub_id, Ecto.UUID.generate())
    document_id = Ecto.UUID.generate()

    assert DocumentRecovery.changeset(hub).valid?
    assert DocumentRecovery.changeset(Map.put(attrs, :document_id, document_id)).valid?
    refute DocumentRecovery.changeset(Map.put(attrs, :folder_id, Ecto.UUID.generate())).valid?
    refute DocumentRecovery.changeset(attrs).valid?
    refute DocumentRecovery.changeset(Map.put(hub, :document_id, document_id)).valid?
  end
end
