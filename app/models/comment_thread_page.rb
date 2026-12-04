# frozen_string_literal: true

# Everything the post page's comment list renders, loaded in a fixed number of
# queries however many comments and replies there are: the top-level comments,
# every visible reply grouped under its thread, the authors with their
# profiles and photos, the rich text, the reactions, and the viewer's own
# reaction on each.
#
# Before this the list ran thread_replies (two queries) for every comment and
# looked up the viewer's reaction once per comment and reply.
class CommentThreadPage
  attr_reader :roots

  PRELOAD = [ :rich_text_content, { likes: :user }, { user: { profile: { avatar_attachment: :blob } } } ].freeze

  def initialize(post, viewer)
    @post = post
    @viewer = viewer
    @roots = post.comments.root_comments.active.visible_for(viewer).includes(*PRELOAD).oldest_first.to_a
  end

  # Same chain as Comment#thread_replies (direct replies, and replies to those
  # from older two-level threads), visible to the viewer, oldest first.
  def replies_for(root)
    replies_by_root.fetch(root.id, [])
  end

  # The viewer's reaction on a comment, or nil.
  def viewer_like(comment)
    viewer_likes[comment.id]
  end

  private

  def replies_by_root
    @replies_by_root ||= begin
      # parent of every reply on this post, visible or not, to place
      # replies-to-replies under their top-level comment.
      parent_of = @post.comments.where.not(parent_comment_id: nil).pluck(:id, :parent_comment_id).to_h
      replies = @post.comments.where.not(parent_comment_id: nil).active.visible_for(@viewer)
                     .includes(*PRELOAD).oldest_first.to_a
      replies.each_with_object(Hash.new { |h, k| h[k] = [] }) do |reply, grouped|
        parent = reply.parent_comment_id
        root = parent_of.key?(parent) ? parent_of[parent] : parent
        # Deeper legacy chains were never shown by thread_replies either.
        next if parent_of.key?(root)

        grouped[root] << reply
      end
    end
  end

  def viewer_likes
    @viewer_likes ||=
      if @viewer
        ids = roots.map(&:id) + replies_by_root.values.flatten.map(&:id)
        ids.empty? ? {} : Like.where(user: @viewer, likeable_type: "Comment", likeable_id: ids).index_by(&:likeable_id)
      else
        {}
      end
  end
end
