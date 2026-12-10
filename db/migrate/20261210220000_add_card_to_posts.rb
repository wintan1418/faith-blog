# frozen_string_literal: true

# A "card breath": a short breath shown on a designed card in the feed and on
# its own page (the look of the share card). The writer picks it in the composer.
class AddCardToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :card, :boolean, default: false, null: false
  end
end
