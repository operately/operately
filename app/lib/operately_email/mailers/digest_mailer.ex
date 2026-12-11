defmodule OperatelyEmail.Mailers.DigestMailer do
  use Gettext, backend: OperatelyWeb.Gettext
  import OperatelyEmail.Mailers.NotificationMailer

  alias OperatelyEmail.DigestSubject
  alias OperatelyWeb.DesktopLinks

  def send(person, batch, digest_items) do
    person
    |> build_digest_email(batch, digest_items)
    |> OperatelyEmail.Mailers.BaseMailer.deliver_now()
  end

  def send_daily_summary(person, digest_items) do
    person
    |> build_daily_summary_email(digest_items)
    |> OperatelyEmail.Mailers.BaseMailer.deliver_now()
  end

  def build_digest_email(person, _batch, digest_items) do
    build_email(person, digest_items, "buffered_activity_digest")
  end

  def build_daily_summary_email(person, digest_items) do
    build_email(person, digest_items, "daily_activity_digest")
  end

  defp build_email(person, digest_items, template) do
    company = Operately.Repo.preload(person, :company).company
    settings_url = OperatelyWeb.Paths.account_notification_settings_path(company) |> OperatelyWeb.Paths.to_url() |> DesktopLinks.for_email(person.account_id)
    check_in_ids = for %{goal_check_in_id: id} <- digest_items, do: id
    pending_ids = Operately.Assignments.Loader.goal_check_in_ids_pending_review(person, check_in_ids)
    items = Enum.map(digest_items, &link_to_recipient(&1, person.account_id))
    assigns = digest_assigns(items, settings_url, pending_ids)

    Swoosh.Email.new()
    |> Swoosh.Email.to(person.email)
    |> Swoosh.Email.from({"Operately", OperatelyEmail.notification_email_address()})
    |> Swoosh.Email.subject(assigns.subject)
    |> Swoosh.Email.html_body(html(template, assigns))
    |> Swoosh.Email.text_body(text(template, assigns))
  end

  defp link_to_recipient(item, account_id) do
    Enum.reduce([:item_url, :parent_url], item, fn key, item ->
      case Map.fetch(item, key) do
        {:ok, url} -> Map.put(item, key, DesktopLinks.for_email(url, account_id))
        :error -> item
      end
    end)
  end

  def digest_assigns(digest_items, settings_url, pending_ids \\ MapSet.new()) do
    items = Enum.map(digest_items, &Map.put(&1, :link_label, digest_link_label(&1, pending_ids)))
    parent_groups = group_by_parent(items)

    %{
      subject: DigestSubject.build(items, parent_groups, MapSet.size(pending_ids)),
      parent_groups: parent_groups,
      settings_url: settings_url,
      empty_title: gettext("You're all caught up"),
      empty_body: gettext("No new updates."),
      empty_title_text: gettext("You're all caught up."),
      settings_label: gettext("Manage email settings")
    }
  end

  defp digest_link_label(item, pending_ids) do
    if MapSet.member?(pending_ids, Map.get(item, :goal_check_in_id)) do
      gettext("Review check-in")
    else
      gettext("View update")
    end
  end

  defp group_by_parent(digest_items) do
    digest_items
    |> Enum.group_by(fn item -> {item.parent_type, item.parent_id} end)
    |> Enum.map(fn {{_parent_type, _parent_id}, items} ->
      author_groups = group_by_author(items)
      earliest_occurred_at = items |> Enum.map(& &1.occurred_at) |> Enum.min(&NaiveDateTime.before?/2)

      %{
        parent_name: hd(items).parent_name,
        parent_url: Map.get(hd(items), :parent_url),
        update_count: length(items),
        author_groups: author_groups,
        earliest_occurred_at: earliest_occurred_at
      }
    end)
    |> Enum.sort_by(& &1.earliest_occurred_at, &NaiveDateTime.before?/2)
  end

  defp group_by_author(items) do
    items
    |> Enum.group_by(fn item -> item.actor_name end)
    |> Enum.map(fn {actor_name, actor_items} ->
      sorted_items = Enum.sort_by(actor_items, & &1.occurred_at, &NaiveDateTime.before?/2)

      %{
        actor_name: actor_name,
        items: sorted_items
      }
    end)
    |> Enum.sort_by(
      fn group ->
        hd(group.items).occurred_at
      end,
      &NaiveDateTime.before?/2
    )
  end
end
