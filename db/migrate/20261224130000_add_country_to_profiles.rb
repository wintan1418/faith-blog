# frozen_string_literal: true

# People by country: the country a member lives in, set from their city, from a
# country they typed, or confirmed by them from the feed card. Who sees it
# follows the city setting (city_visibility).
class AddCountryToProfiles < ActiveRecord::Migration[8.1]
  ALIASES = {
    "usa" => "US", "us" => "US", "america" => "US", "united states of america" => "US",
    "uk" => "GB", "britain" => "GB", "great britain" => "GB", "england" => "GB", "scotland" => "GB", "wales" => "GB",
    "uae" => "AE", "drc" => "CD", "naija" => "NG"
  }.freeze

  def up
    add_column :profiles, :country_code, :string, limit: 2
    add_column :profiles, :country_prompt_hidden_until, :datetime
    add_index :profiles, :country_code

    execute <<~SQL.squish
      UPDATE profiles SET country_code = cities.country_code
      FROM cities WHERE cities.id = profiles.city_id
    SQL

    # A country typed on its own ("Australia", "Lagos, Nigeria") with no city picked.
    select_rows("SELECT id, location FROM profiles WHERE city_id IS NULL AND location IS NOT NULL AND location <> ''").each do |id, location|
      name = location.split(",").last.to_s.strip.downcase
      code = ALIASES[name] || CountryNames.code_for(name) ||
             select_value("SELECT country_code FROM cities WHERE LOWER(country_name) = #{connection.quote(name)} LIMIT 1")
      execute("UPDATE profiles SET country_code = #{connection.quote(code)} WHERE id = #{id.to_i}") if code
    end
  end

  def down
    remove_index :profiles, :country_code
    remove_column :profiles, :country_prompt_hidden_until
    remove_column :profiles, :country_code
  end
end
