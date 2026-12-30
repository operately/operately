defmodule Operately.Data.Change120OrderResourceHubs do
  alias Operately.Repo

  def run do
    Repo.query!("""
    WITH ranked_hubs AS (
      SELECT
        id,
        CASE
          WHEN space_id IS NULL THEN 0
          ELSE row_number() OVER (PARTITION BY space_id ORDER BY inserted_at, id) - 1
        END AS position
      FROM resource_hubs
    )
    UPDATE resource_hubs AS hub
    SET position = ranked_hubs.position,
        updated_at = date_trunc('second', statement_timestamp() AT TIME ZONE 'UTC')
    FROM ranked_hubs
    WHERE hub.id = ranked_hubs.id
      AND hub.position IS NULL
    """)

    :ok
  end
end
