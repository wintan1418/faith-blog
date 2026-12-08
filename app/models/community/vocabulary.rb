# frozen_string_literal: true

# The words a community's shared list uses. Churches (and the old Prayer
# Circles) keep the prayer wording; every other kind (workplace, campus,
# family, friends, group) gets plain support wording. One place, so views
# and notifications never branch on kind themselves.
class Community::Vocabulary
  PRAYER = {
    list: "Prayer list", list_aria: "Prayer list", add_label: "Add to the prayer list",
    add_placeholder: "What shall we carry?", add_button: "Add to the list",
    join: "I prayed", joined: "Prayed", join_icon: "pray",
    done: "Answered", done_icon: "answered", done_confirm: "Mark “%{title}” answered? The community will be told.",
    remove_aria: "Remove prayer", remove_confirm: "Remove this prayer from the list?",
    empty: "Nothing on the list yet. Add what the community should carry.",
    added_notice: "Added to the prayer list. The community has been told.",
    removed_notice: "Prayer removed from the list.", remove_denied: "You can only remove prayers you added.",
    done_notice: "Marked answered. The community rejoices with you.",
    done_denied: "Only the one who asked (or the owner) can mark it answered.",
    welcome_step: "See what the group is praying for",
    invite_bullet: "A shared prayer list you carry together",
    join_note: "Members see each other's posts and prayers in the community.",
    delete_note: "Its posts and prayer list will be gone for everyone.",
    hello: "Hi everyone! I'm %{name}, I just joined. 🙏",
    notify_added: "%{actor} added a prayer to %{community}", notify_added_emoji: " 🙏",
    notify_done: "A prayer in %{community} was marked answered", notify_done_emoji: " 🌟",
    icon: "pray"
  }.freeze

  SUPPORT = {
    list: "Support list", list_aria: "Support list", add_label: "Add to the support list",
    add_placeholder: "What could you use a hand with?", add_button: "Add to the list",
    join: "Count me in", joined: "You're in", join_icon: "handshake",
    done: "Sorted ✓", done_icon: "checkcircle", done_confirm: "Mark “%{title}” sorted? The group will be told.",
    remove_aria: "Remove request", remove_confirm: "Remove this from the list?",
    empty: "Nothing on the list yet. Add something the group can help with.",
    added_notice: "Added to the support list. The group has been told.",
    removed_notice: "Removed from the list.", remove_denied: "You can only remove things you added.",
    done_notice: "Marked sorted. Nice one.",
    done_denied: "Only the one who asked (or the owner) can mark it sorted.",
    welcome_step: "See what the group could use a hand with",
    invite_bullet: "A shared list to help each other out",
    join_note: "Members see each other's posts and requests in the community.",
    delete_note: "Its posts and support list will be gone for everyone.",
    hello: "Hi everyone! I'm %{name}, I just joined. 👋",
    notify_added: "%{actor} added to the support list in %{community}", notify_added_emoji: " 🤝",
    notify_done: "%{actor}'s request in %{community} was sorted", notify_done_emoji: " ✅",
    icon: "handshake"
  }.freeze

  PRAYER_KINDS = %w[church prayer].freeze

  def self.for(kind) = new(kind)

  def initialize(kind)
    @words = PRAYER_KINDS.include?(kind.to_s) ? PRAYER : SUPPORT
  end

  def prayer? = @words.equal?(PRAYER)

  def [](key, **values)
    text = @words.fetch(key)
    values.empty? ? text : format(text, **values)
  end
end
