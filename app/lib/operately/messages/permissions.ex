defmodule Operately.Messages.Permissions do
  alias Operately.Access.Binding

  def check(access_level, permission, company_read_only: read_only) when is_integer(access_level) do
    meets_access_level = access_level >= required_access(permission)

    if meets_access_level and (permission == :can_view or not read_only), do: {:ok, :allowed}, else: {:error, :forbidden}
  end

  defp required_access(:can_view), do: Binding.view_access()
  defp required_access(:can_comment), do: Binding.comment_access()
  defp required_access(:can_edit), do: Binding.edit_access()
  defp required_access(:has_full_access), do: Binding.full_access()

  def check_archive(person, message, company_read_only: read_only) do
    if person.id == message.author_id and not read_only do
      {:ok, :allowed}
    else
      check(message.request_info.access_level, :has_full_access, company_read_only: read_only)
    end
  end

  def can_publish?(person, message) do
    message.state in [:draft, :scheduled] and message.author_id == person.id and
      (not is_nil(message.messages_board_id) or message.request_info.access_level >= Binding.edit_access())
  end
end
