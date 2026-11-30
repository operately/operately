defmodule OperatelyWeb.DesktopSessionHTML do
  use OperatelyWeb, :html
  use Gettext, backend: OperatelyWeb.Gettext

  embed_templates "desktop_session_html/*"
end
