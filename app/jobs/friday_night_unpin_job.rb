# frozen_string_literal: true

# Friday Night Live results stay pinned for 24 hours.
class FridayNightUnpinJob < ApplicationJob
  queue_as :default

  def perform(post_id) = Post.where(id: post_id).update_all(featured: false, updated_at: Time.current)
end
