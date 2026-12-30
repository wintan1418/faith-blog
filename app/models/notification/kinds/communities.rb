# frozen_string_literal: true

# Activity in a community the member belongs to (or leads). Most open the
# community at the right tab or message, else the communities list.
class Notification::Kinds::Communities < Notification::Kind
  # The channel the message is in, at the message.
  kind :community_breath, icon: "users", path: -> { at_message(notifiable) } do
    "#{actor_name} posted in #{community_name_suffix}"
  end

  # Straight to the post the thread hangs from.
  kind :community_reply, icon: "comment", path: :at_thread do
    "#{actor_name} replied in a thread in #{community_name_suffix}"
  end

  kind :community_mention, icon: "megaphone", path: :at_thread do
    "#{actor_name} mentioned you in #{community_name_suffix}"
  end

  kind :community_must_read, icon: "megaphone", path: -> { at_message(notifiable) } do
    "#{actor_name('A leader')} marked a message in #{community_name_suffix} as a must-read"
  end

  # The list's wording and icons follow the community (prayer for churches,
  # support for the rest).
  kind :community_prayer, icon: -> { vocab[:icon] }, path: -> { at_tab("prayers") } do
    vocab[:notify_added, actor: actor_name, community: community_name_suffix] + e(vocab[:notify_added_emoji])
  end

  kind :community_prayer_answered, icon: -> { vocab[:done_icon] }, path: -> { at_tab("prayers") } do
    asked_by = notifiable.try(:user)&.display_name || "Someone"
    vocab[:notify_done, actor: asked_by, community: community_name_suffix] + e(vocab[:notify_done_emoji])
  end

  kind :community_joined, icon: "userplus", path: -> { at_tab("members") } do
    "#{actor_name} joined #{community_name_suffix}#{e(" 👋")}"
  end

  kind :community_join_request, icon: "userplus", path: -> { at_tab("members") } do
    "#{actor_name} asked to join #{community_name_suffix}"
  end

  kind :community_join_accepted, icon: "checkcircle", path: -> { routes.community_path(notifiable) } do
    "You're in: “#{notifiable.try(:name)}” accepted your request"
  end

  kind :community_event, icon: "calendar", path: -> { at_tab("events") } do
    "#{actor_name} added “#{notifiable.try(:title).to_s.truncate(50)}” to the calendar of #{community_name_suffix}"
  end

  kind :community_event_reminder, icon: "bell", path: -> { at_tab("events") } do
    "“#{notifiable.try(:title).to_s.truncate(50)}” in #{community_name_suffix} starts within the hour"
  end

  kind :community_pulse, icon: "target", path: -> { routes.community_path(notifiable, tab: "pulse") } do
    "Your weekly pulse for “#{notifiable.try(:name)}” is ready"
  end

  private

  def community = notifiable.try(:community)

  def vocab
    Community::Vocabulary.for(notifiable.respond_to?(:community) ? notifiable.community&.kind : nil)
  end

  def at_tab(tab)
    community ? routes.community_path(community, tab: tab) : routes.communities_path
  end

  def at_message(post)
    community ? routes.community_path(community, channel: post.try(:channel)&.slug, anchor: "cw-post-#{post.id}") : routes.communities_path
  end

  def at_thread
    post = notifiable.is_a?(CommunityReply) ? notifiable.breath : notifiable
    community ? routes.community_path(community, channel: post.channel&.slug, anchor: "cw-post-#{post.id}") : routes.communities_path
  end
end
