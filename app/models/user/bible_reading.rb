# frozen_string_literal: true

# The Bible habit: reading plans, days read, chapter notes, gratitude and
# 21 Days Together.
module User::BibleReading
  extend ActiveSupport::Concern

  included do
    has_many :gratitude_entries, dependent: :delete_all
    has_many :together_days, dependent: :delete_all
    has_many :user_reading_plans, dependent: :destroy
    has_one  :bible_habit, dependent: :destroy
    has_many :bible_reading_days, dependent: :delete_all
    has_many :chapter_notes, dependent: :delete_all
  end
end
