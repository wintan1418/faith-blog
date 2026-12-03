# frozen_string_literal: true

# Deleting a member's account crashed because these two foreign keys had no
# ON DELETE rule. The User model now deletes them too; this keeps the
# database itself from ever blocking an account deletion over them.
class CascadeUserDeleteForGratitudeAndPathways < ActiveRecord::Migration[8.1]
  def up
    %i[gratitude_entries pathway_progresses].each do |table|
      remove_foreign_key table, :users
      add_foreign_key table, :users, on_delete: :cascade
    end
  end

  def down
    %i[gratitude_entries pathway_progresses].each do |table|
      remove_foreign_key table, :users
      add_foreign_key table, :users
    end
  end
end
