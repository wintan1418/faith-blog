# frozen_string_literal: true

# What a member writes: breaths, series, announcements, posting from other
# tools, and their breath streak.
module User::Breaths
  extend ActiveSupport::Concern

  included do
    has_many :posts, dependent: :destroy
    has_many :series, dependent: :destroy
    has_many :api_tokens, dependent: :delete_all # posting from other tools (Settings, API)
    has_many :series_follows, dependent: :delete_all
    has_many :announcements, dependent: :destroy
  end

  # Update breath streak after a published post lands.
  # Today already counted? Skip. Yesterday? Increment. Older? Reset to 1.
  # Truthy only when this call moved the streak (Seeds pays streak bonuses then).
  def bump_breath_streak!
    today = Date.current
    return if streak_updated_on == today

    new_current = if streak_updated_on == today - 1
                    current_breath_streak.to_i + 1
    else
                    1
    end
    new_longest = [ longest_breath_streak.to_i, new_current ].max

    update_columns(
      current_breath_streak: new_current,
      longest_breath_streak: new_longest,
      streak_updated_on: today
    )
  end

  def streak_label
    n = current_breath_streak.to_i
    return nil if n.zero?
    return "#{n} day streak" if n == 1
    "#{n} days streaking"
  end
end
