# frozen_string_literal: true

# Gives a season breath its card picture (ShareCardImage): a #31DaysOfGrateful
# thanks gets its gratitude card, an Advent "how it went" breath its door card.
# Breaths that already have pictures are left as they are.
class ShareCardJob < ApplicationJob
  queue_as :default
  discard_on ActiveRecord::RecordNotFound

  ADVENT = /\AAdvent door (\d{1,2}):/

  def self.season_breath?(post)
    post.page_id.nil? && post.content.to_plain_text.strip.match?(ADVENT)
  end

  def perform(post_id)
    post = Post.find(post_id)
    return if post.images.attached?

    bytes = gratitude_card(post) || advent_card(post)
    post.images.attach(io: StringIO.new(bytes), filename: "brethreign-card-#{post.id}.jpg", content_type: "image/jpeg") if bytes
  end

  private

  def gratitude_card(post)
    entry = GratitudeEntry.find_by(post_id: post.id) or return nil
    days = GratitudeEntry.where(user_id: entry.user_id, year: entry.year, day: ..entry.day).pluck(:day)
    ShareCardImage.gratitude(day: entry.day, words: entry.body.sub(/\A(i'?m |i am )?grateful for /i, ""),
                             name: entry.user.display_name, username: entry.user.username,
                             days: days, streak: Gratitude.streak(days, entry.day))
  end

  def advent_card(post)
    day = post.content.to_plain_text.strip[ADVENT, 1] or return nil
    door = Advent.door(day) or return nil
    ShareCardImage.advent(day: door.day, verse: door.verse, reference: door.ref, act: door.act, username: post.user.username)
  end
end
