# frozen_string_literal: true

# Local time shows to every signed-in member by default, so you can see the
# hour before you message someone new. "People I know" and "Nobody" stay as
# choices. Members still on the old default move to the new one.
class LocalTimeVisibleToMembersByDefault < ActiveRecord::Migration[8.1]
  PEOPLE_I_KNOW = 0
  EVERYONE = 1

  def up
    change_column_default :users, :local_time_visibility, from: PEOPLE_I_KNOW, to: EVERYONE
    execute "UPDATE users SET local_time_visibility = #{EVERYONE} WHERE local_time_visibility = #{PEOPLE_I_KNOW}"
  end

  def down
    change_column_default :users, :local_time_visibility, from: EVERYONE, to: PEOPLE_I_KNOW
  end
end
