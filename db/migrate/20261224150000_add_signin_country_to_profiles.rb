# frozen_string_literal: true

# The country a member usually signs in from (from their visits). Members who
# haven't set a country are still found under it in People by country.
class AddSigninCountryToProfiles < ActiveRecord::Migration[8.1]
  def change
    add_column :profiles, :signin_country, :string, limit: 2
    add_index :profiles, :signin_country
  end
end
