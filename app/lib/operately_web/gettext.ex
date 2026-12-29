defmodule OperatelyWeb.Gettext do
  @moduledoc """
  Gettext backend for Operately interface copy, system messages, notifications, and emails.

  English source text is the message identifier. Frontend catalogs are generated from this
  backend's POT/PO files; do not edit `assets/js/generated/locales/*.json` by hand.
  """

  alias Operately.I18n.BackendCatalog

  for source <- BackendCatalog.sources() do
    @external_resource source
  end

  # Calling Mix.Project here would recompile the backend on every fresh checkout.
  @catalog_dir Application.app_dir(:operately, ".mix/gettext") |> Path.relative_to_cwd()
  @frontend BackendCatalog.prepare!(@catalog_dir)

  use Gettext.Backend, otp_app: :operately, priv: @catalog_dir, default_domain: "messages", split_module_by: [:locale, :domain]

  # Dynamic lookups can still request UI strings. Store those as data instead of
  # compiling one Gettext function clause per string and locale.
  @impl true
  def handle_missing_translation(locale, domain, context, msgid, bindings) do
    with nil <- context,
         true <- locale in __gettext__(:known_locales),
         translation when is_binary(translation) <- get_in(@frontend, [{locale, domain}, msgid]) do
      {:ok, translation}
    else
      _ -> super(locale, domain, context, msgid, bindings)
    end
  end
end
