defmodule Operately.Repo.Migrations.DeleteReactionsWhenCommentsAreDeleted do
  use Ecto.Migration

  def up do
    create index(:reactions, [:entity_id],
             where: "entity_type = 'comment'",
             name: :reactions_comment_entity_id_index
           )

    execute """
    CREATE FUNCTION delete_comment_reactions()
    RETURNS TRIGGER AS $$
    BEGIN
      DELETE FROM reactions
      WHERE entity_type = 'comment' AND entity_id = OLD.id;
      RETURN OLD;
    END;
    $$ LANGUAGE plpgsql;
    """

    execute """
    CREATE TRIGGER delete_reactions_after_comment_delete
    AFTER DELETE ON comments
    FOR EACH ROW EXECUTE FUNCTION delete_comment_reactions();
    """
  end

  def down do
    execute "DROP TRIGGER delete_reactions_after_comment_delete ON comments;"
    execute "DROP FUNCTION delete_comment_reactions();"

    drop index(:reactions, [:entity_id], name: :reactions_comment_entity_id_index)
  end
end
