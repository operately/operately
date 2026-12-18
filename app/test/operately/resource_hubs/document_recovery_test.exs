defmodule Operately.ResourceHubs.DocumentRecoveryTest do
  use ExUnit.Case, async: true

  alias Operately.ResourceHubs.DocumentRecovery

  test "requires exactly one document, hub root, or folder" do
    attrs = %{person_id: Ecto.UUID.generate(), revision: Ecto.UUID.generate(), snapshot: "private"}
    folder = Map.put(attrs, :folder_id, Ecto.UUID.generate())

    assert DocumentRecovery.changeset(folder).valid?
    refute DocumentRecovery.changeset(attrs).valid?
    refute DocumentRecovery.changeset(Map.put(folder, :resource_hub_id, Ecto.UUID.generate())).valid?
  end
end
