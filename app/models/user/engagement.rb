# frozen_string_literal: true

# How a member answers others' breaths: replies, likes, bookmarks, reposts
# and prayers.
module User::Engagement
  extend ActiveSupport::Concern

  included do
    has_many :comments, dependent: :destroy
    has_many :likes, dependent: :destroy
    has_many :bookmarks, dependent: :destroy
    has_many :bookmarked_posts, through: :bookmarks, source: :post
    has_many :reshares, dependent: :destroy
    has_many :reshared_posts, through: :reshares, source: :post
    has_many :prayer_intercessions, dependent: :destroy
    has_many :prayed_for_posts, through: :prayer_intercessions, source: :post
  end

  def has_liked?(likeable)
    # Feed cards preload the viewer's own like (Post#viewer_like, keyed on
    # Current.user); use it instead of a query per card.
    if Current.user&.id == id && likeable.class.reflect_on_association(:viewer_like) &&
       likeable.association(:viewer_like).loaded?
      return likeable.viewer_like.present?
    end
    likes.exists?(likeable: likeable)
  end

  def has_bookmarked?(post)
    bookmarks.exists?(post: post)
  end

  def has_reshared?(post)
    reshares.exists?(post: post)
  end
end
