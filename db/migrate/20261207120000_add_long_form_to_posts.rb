# frozen_string_literal: true

# Short breath (a quick thought, up to 500 characters) or Long breath (a titled
# longer piece). Chosen in the composer; anything over 500 characters is long.
class AddLongFormToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :long_form, :boolean, default: false, null: false
  end
end
