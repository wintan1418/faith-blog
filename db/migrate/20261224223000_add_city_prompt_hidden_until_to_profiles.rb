# frozen_string_literal: true

# The feed card "Add your city": "Not now" hides it for a while.
class AddCityPromptHiddenUntilToProfiles < ActiveRecord::Migration[8.1]
  def change
    add_column :profiles, :city_prompt_hidden_until, :datetime
  end
end
