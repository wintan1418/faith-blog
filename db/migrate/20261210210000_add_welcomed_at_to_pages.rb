# frozen_string_literal: true

# When Brethreign welcomed a claimed page (PageWelcome): a public post from the
# official page, an alert to its managers and a note in its owner's inbox. Once per page.
class AddWelcomedAtToPages < ActiveRecord::Migration[8.1]
  def change
    add_column :pages, :welcomed_at, :datetime
  end
end
