# frozen_string_literal: true

# Which status a reshare copies, so its author can see "Reshared" next to the
# person and a reshare count. Nullified when the original goes.
class AddReshareOfToStatuses < ActiveRecord::Migration[8.1]
  def change
    add_reference :statuses, :reshare_of, foreign_key: { to_table: :statuses, on_delete: :nullify }, index: true
  end
end
