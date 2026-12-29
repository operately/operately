defmodule Operately.I18n.BackendCatalogTest do
  use ExUnit.Case, async: true

  @tag :tmp_dir
  test "incremental compilation picks up added catalogs and removes stale translations", %{tmp_dir: dir} do
    # Compile the real backend in isolation without changing the app's catalogs or build.
    File.mkdir_p!(Path.join(dir, "lib"))

    for source <- ~w(lib/operately/i18n/backend_catalog.ex lib/operately/i18n/generated_file.ex lib/operately_web/gettext.ex) do
      File.cp!(source, Path.join([dir, "lib", Path.basename(source)]))
    end

    project = Path.join(dir, "mix.exs")

    File.write!(project, """
    defmodule CatalogProject do
      use Mix.Project
      def project, do: [app: :operately, version: "0.1.0", prune_code_paths: false]
    end
    """)

    File.touch!(project, System.os_time(:second) - 60)
    source = Path.join(dir, "priv/gettext/es/LC_MESSAGES/messages.po")
    File.mkdir_p!(Path.dirname(source))
    assert_catalog(dir, "Save", "Cancel", false)

    File.write!(source, """
    #.frontend
    msgid "Save"
    msgstr "Guardar"

    #.elixir
    msgid "Cancel"
    msgstr "Cancelar"
    """)

    assert_catalog(dir, "Guardar", "Cancelar", true)

    # A fresh CI checkout gives mix.exs a newer timestamp than the cached build.
    File.touch!(project)
    output = assert_catalog(dir, "Guardar", "Cancelar", true)
    refute output =~ "Compiling", output

    File.rm!(source)
    assert_catalog(dir, "Save", "Cancel", false)
  end

  defp assert_catalog(dir, save, cancel, generated?) do
    lookup = """
    alias OperatelyWeb.Gettext, as: Backend
    path = Path.join(Backend.__gettext__(:priv), "es/LC_MESSAGES/messages.po")
    Gettext.put_locale(Backend, "es")
    IO.inspect({Gettext.dgettext(Backend, "messages", "Save"), Gettext.dgettext(Backend, "messages", "Cancel"), File.exists?(path)})
    """

    paths = Enum.flat_map([:expo, :gettext], &["-pa", Application.app_dir(&1, "ebin")])
    args = ["--erl", "+S 1:1"] ++ paths ++ ["-S", "mix", "run", "--no-start", "-e", lookup]
    {output, status} = System.cmd("elixir", args, cd: dir, env: [{"MIX_BUILD_PATH", nil}, {"MIX_BUILD_ROOT", nil}], stderr_to_stdout: true)

    assert status == 0, output
    assert output =~ inspect({save, cancel, generated?}), output
    output
  end
end
