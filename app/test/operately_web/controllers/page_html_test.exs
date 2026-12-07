defmodule OperatelyWeb.PageHTMLTest do
  use ExUnit.Case, async: true

  alias OperatelyWeb.PageHTML

  test "only JavaScript entry points are emitted as scripts" do
    manifest = %{
      "assets/js/app.tsx" => %{"file" => "assets/app-123.js", "isEntry" => true},
      "_vendor.js" => %{"file" => "assets/vendor-123.js"},
      "assets/diagram.js" => %{"file" => "assets/diagram-123.js", "isDynamicEntry" => true},
      "assets/styles.css" => %{"file" => "assets/styles-123.css", "isEntry" => true}
    }

    assert PageHTML.js_files(manifest) == ["/assets/app-123.js"]
  end
end
