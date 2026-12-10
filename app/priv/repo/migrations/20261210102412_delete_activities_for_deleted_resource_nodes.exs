defmodule Operately.Repo.Migrations.DeleteActivitiesForDeletedResourceNodes do
  use Ecto.Migration

  def up do
    Operately.Data.Change135PurgeDeletedResourceActivities.run()

    create index(:activities, ["(content ->> 'node_id')"],
             name: :activities_resource_node_id_index,
             where: "content ->> 'node_id' IS NOT NULL"
           )

    create index(:activities, ["jsonb_path_query_array(content, '$.files[*].node_id')"],
             name: :activities_uploaded_file_node_ids_index,
             using: :gin,
             where: "action = 'resource_hub_file_created'"
           )
  end

  def down do
    drop index(:activities, [], name: :activities_uploaded_file_node_ids_index)
    drop index(:activities, [], name: :activities_resource_node_id_index)
  end
end
