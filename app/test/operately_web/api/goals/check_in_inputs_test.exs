defmodule OperatelyWeb.Api.Goals.CheckInInputsTest do
  use ExUnit.Case, async: true
  alias OperatelyWeb.Api.Goals.CheckInInputs

  test "decodes target identifiers and rejects malformed or foreign target values" do
    id = Ecto.UUID.generate()
    encoded_id = Operately.ShortUuid.encode!(id)
    targets = [%{id: id}]
    assert {:ok, values} = CheckInInputs.decode_target_values(Jason.encode!([%{id: encoded_id, value: 12}]), targets)
    assert values == [%{"id" => id, "value" => 12}]

    for input <- [
          "invalid",
          "{}",
          Jason.encode!([%{id: encoded_id, value: "12px"}]),
          Jason.encode!([%{id: encoded_id, value: ""}]),
          Jason.encode!([%{id: encoded_id, value: nil}]),
          Jason.encode!([%{id: encoded_id, value: true}]),
          Jason.encode!([%{id: Operately.ShortUuid.encode!(Ecto.UUID.generate()), value: 1}]),
          Jason.encode!([%{id: encoded_id, value: 1}, %{id: encoded_id, value: 2}])
        ] do
      assert {:error, :bad_request} = CheckInInputs.decode_target_values(input, targets)
    end

    assert {:ok, nil} = CheckInInputs.decode_target_values(nil, targets)
  end

  test "accepts a mixed form submission and keeps only the manual target value" do
    manual = %{id: Ecto.UUID.generate(), baseline_period: nil}
    measured = %{id: Ecto.UUID.generate(), baseline_period: ~D[2026-10-05]}
    for reading <- [%{value: 10}, %{value: nil}, %{}] do
      input = Jason.encode!([%{id: Operately.ShortUuid.encode!(manual.id), value: 10}, Map.put(reading, :id, Operately.ShortUuid.encode!(measured.id))])
      assert {:ok, [%{"id" => id, "value" => 10.0}]} = CheckInInputs.decode_target_values(input, [manual, measured])
      assert id == manual.id
    end
  end

  test "accepts numeric strings sent by the web form" do
    id = Ecto.UUID.generate()

    for {input, expected} <- [{"20", 20.0}, {"12.5", 12.5}, {"-2.5", -2.5}] do
      encoded = Jason.encode!([%{id: Operately.ShortUuid.encode!(id), value: input}])
      assert {:ok, [%{"id" => ^id, "value" => ^expected}]} = CheckInInputs.decode_target_values(encoded, [%{id: id}])
    end
  end

  test "checklists cannot update checks from another goal" do
    id = Ecto.UUID.generate()
    assert :ok = CheckInInputs.validate_checklist([%{id: id}], [%{id: id}])
    assert {:error, :bad_request} = CheckInInputs.validate_checklist([%{id: id}], [])
    assert {:error, :bad_request} = CheckInInputs.validate_checklist([%{id: id}, %{id: id}], [%{id: id}])
  end
end
