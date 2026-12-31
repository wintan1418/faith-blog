# frozen_string_literal: true

class YearRecap
  # Their first breath of the year: when, and its first words.
  FirstBreath = Data.define(:date, :words) do
    def self.from(post)
      return unless post

      words = post.title.presence || post.content.to_plain_text.squish
      new(date: post.published_at.to_date, words: words.truncate(90, separator: " "))
    end
  end
end
