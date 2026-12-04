defmodule Operately.Features.LocalMediaStorageTest do
  use Operately.FeatureCase
  alias Operately.Support.Features.LocalMediaStorageSteps, as: Steps

  set_app_config(:storage_type, "local")

  feature "uploaded HTML downloads without executing for another signed-in user, while images decode", ctx do
    ctx
    |> Steps.setup_uploads()
    |> Steps.upload_as_creator()
    |> Steps.sign_in_as_recipient()
    |> Steps.assert_html_downloads_without_execution()
    |> Steps.assert_image_decodes()
  end
end
