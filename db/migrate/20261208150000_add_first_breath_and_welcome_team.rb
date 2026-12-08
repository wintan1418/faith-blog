# frozen_string_literal: true

# First breaths and the welcome team: a member's first live breath is marked
# (a small "First breath" chip, and the welcome team hears about it), and
# members can join the welcome team to be told when someone posts for the
# first time.
class AddFirstBreathAndWelcomeTeam < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :first_breath, :boolean, default: false, null: false
    add_column :users, :welcome_team, :boolean, default: false, null: false
  end
end
