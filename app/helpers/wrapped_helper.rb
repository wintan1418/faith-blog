# frozen_string_literal: true

# Year One (/wrapped): small pieces of the story's markup.
module WrappedHelper
  # A headline whose words slam in one after another (year_recap_controller
  # staggers them).
  def yr_words(text, as: :h2, class_name: "yr-huge")
    words = safe_join(text.to_s.split.map { |word| tag.span(word, class: "yr-w") }, " ")
    content_tag(as, words, class: class_name)
  end

  def yr_number(value) = number_with_delimiter(value.to_i)

  # "1 person" / "22 people"
  def yr_count(value, one, many) = "#{yr_number(value)} #{value.to_i == 1 ? one : many}"
end
