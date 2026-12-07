defmodule OperatelyWeb.Mcp.HelpersTest do
  use ExUnit.Case, async: true

  alias OperatelyWeb.Mcp.Helpers

  describe "decode_posting_notification_inputs/1" do
    test "enables broadcast when both notification options are absent" do
      assert {:ok, %{subscriber_ids: [], send_notifications_to_everyone: true}} =
               Helpers.decode_posting_notification_inputs(%{"content" => "An update"})
    end

    test "keeps broadcast off for an explicit opt-out or null" do
      for arguments <- [
            %{"notify_everyone" => false},
            %{"notify_everyone" => nil},
            %{"notify_person_ids" => []},
            %{"notify_person_ids" => nil},
            %{"notify_person_ids" => nil, "notify_everyone" => nil}
          ] do
        assert {:ok, %{subscriber_ids: [], send_notifications_to_everyone: false}} =
                 Helpers.decode_posting_notification_inputs(arguments)
      end
    end

    test "keeps selected IDs with or without an explicit broadcast flag" do
      person_id = Ecto.UUID.generate()
      arguments = %{"notify_person_ids" => [Operately.ShortUuid.encode!(person_id)]}

      for {arguments, broadcast?} <- [
            {arguments, false},
            {Map.put(arguments, "notify_everyone", false), false},
            {Map.put(arguments, "notify_everyone", true), true}
          ] do
        assert {:ok, %{subscriber_ids: [^person_id], send_notifications_to_everyone: ^broadcast?}} =
                 Helpers.decode_posting_notification_inputs(arguments)
      end
    end

    test "honors explicit broadcast without selected IDs" do
      assert {:ok, %{subscriber_ids: [], send_notifications_to_everyone: true}} =
               Helpers.decode_posting_notification_inputs(%{"notify_everyone" => true})
    end

    test "preserves validation of explicit options" do
      for arguments <- [
            %{"notify_everyone" => "true"},
            %{"notify_person_ids" => "person_123"},
            %{"notify_person_ids" => ["invalid-id-%%%"], "notify_everyone" => true}
          ] do
        assert {:error, :invalid_arguments} = Helpers.decode_posting_notification_inputs(arguments)
      end
    end
  end
end
