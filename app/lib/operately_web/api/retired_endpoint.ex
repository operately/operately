defmodule OperatelyWeb.Api.RetiredEndpoint do
  @moduledoc """
  Returns HTTP 410 to clients that still call a retired query or mutation.
  Register the old name with this handler and `catalog: :omit`. Optionally
  add its replacement command below for more specific upgrade instructions.
  """

  use Gettext, backend: OperatelyWeb.Gettext

  @replacement_commands %{"spaces/archive_discussion" => "op spaces delete_discussion"}

  def __inputs__, do: %{fields: [], discard: true}
  def __outputs__, do: %{fields: []}

  def call(conn, _inputs) do
    endpoint = conn.assigns.turbo_req_name
    command = Map.get(@replacement_commands, endpoint, "op --help")
    {:error, :gone, gettext("The %{endpoint} endpoint has been retired. Update the Operately CLI and use %{command}.", endpoint: endpoint, command: command)}
  end
end
