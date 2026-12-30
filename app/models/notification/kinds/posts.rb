# frozen_string_literal: true

# Alerts about a breath: comments, reactions, mentions, reshares, prayers.
# They open the breath (else the alerts page).
class Notification::Kinds::Posts < Notification::Kind
  kind :new_comment, icon: "comment", path: :commented_post do
    "#{actor_name} commented on your post"
  end

  kind :comment_reply, icon: "reply", path: :commented_post do
    "#{actor_name} replied to your comment"
  end

  kind :post_featured, icon: "star" do
    "Your post has been featured!"
  end

  kind :mentioned, icon: "megaphone" do
    "#{voice_name} mentioned you"
  end

  kind :everyone_mention, icon: "megaphone" do
    "#{actor_name} mentioned everyone"
  end

  kind :post_liked, icon: "heart" do
    "#{actor_name} reacted to your post"
  end

  kind :comment_liked, icon: "heart" do
    "#{actor_name} reacted to your comment"
  end

  kind :post_reshared, icon: "repost" do
    "#{voice_name} reshared your post"
  end

  kind :breath_from_followee, icon: "leaf" do
    milestone = notifiable.respond_to?(:milestone_info) ? notifiable.milestone_info : nil
    if milestone
      "#{actor_name} #{milestone.about}. Say congratulations#{e(" 🎉")}"
    else
      "#{actor_name} breathed"
    end
  end

  kind :thread_new_voice, icon: "comment" do
    "#{actor_name} added their breath to a thread you're in#{e(" 🧵")}"
  end

  kind :first_breath, icon: "sparkles" do
    "#{actor_name} just posted for the first time. Say welcome#{e(" 👋")}"
  end

  kind :prayer_joined, icon: "pray" do
    "#{actor_name} joined your prayer chain"
  end

  kind :prayer_answered, icon: "answered" do
    "A prayer you joined was just marked answered#{e(" 🌟")}"
  end

  kind :series_new_part, icon: "library" do
    series = notifiable.try(:series)
    part = notifiable.try(:series_position)
    "#{actor_name} added #{part ? "Part #{part}" : 'a new part'} to “#{series&.title || 'a series you follow'}”#{e(" 📖")}"
  end

  private

  def default_path = post_or_alerts

  def commented_post = routes.post_path(notifiable.post)

  # Who "said" it: a post written as a page speaks as the page, not as the
  # member who wrote it.
  def voice_name
    post = notifiable if notifiable.is_a?(Post)
    return post.page.name if post&.page && (actor_id.nil? || post.user_id == actor_id)

    actor_name
  end
end
