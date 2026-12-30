# frozen_string_literal: true

# Reels a member posted, liked, saved or commented on.
module User::Reels
  extend ActiveSupport::Concern

  included do
    has_many :reels, dependent: :destroy
    has_many :reel_likes, dependent: :delete_all
    has_many :reel_saves, class_name: "ReelSave", dependent: :delete_all
    has_many :reel_comment_likes, dependent: :delete_all
    has_many :reel_comments, dependent: :delete_all
  end
end
