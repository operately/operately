defmodule OperatelyWeb.CliLoginHTML do
  use OperatelyWeb, :html
  use Gettext, backend: OperatelyWeb.Gettext

  alias OperatelyWeb.Paths

  embed_templates "cli_login_html/*"
end
