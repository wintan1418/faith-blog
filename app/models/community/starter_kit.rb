# frozen_string_literal: true

# The Community Starter Kit: what a new community gets so it isn't empty and
# the owner knows what to do next. Plain, practical words that fit any group:
# a church, a team at work, a campus club, a family, friends.
class Community::StarterKit
  # What people in each kind of group are called in the invite messages.
  PEOPLE = {
    "church" => "everyone", "workplace" => "the team", "campus" => "the club",
    "family" => "the family", "friends" => "the crew", "group" => "the group", "prayer" => "the group"
  }.freeze

  Step = Data.define(:key, :label, :hint, :done, :href)

  attr_reader :community

  def initialize(community)
    @community = community
  end

  # The first post, pinned, from the owner.
  def welcome_text
    ask = community.kind_workplace? ? "what you're working on this week" : "one thing you're looking forward to this week"
    "Welcome to #{community.name}! 👋 Say hi below: your name, and #{ask}."
  end

  def create_welcome_post!
    return if community.breaths.where(welcome: true).exists?

    community.breaths.create!(user: community.owner, body: welcome_text, welcome: true, pinned_at: Time.current)
  end

  # Owner's first-week checklist, worked out from what has really happened.
  def checklist
    breaths = community.breaths
    [
      Step.new(:describe, "Add a short description", "Tell people what the group is for.",
               community.description.present?, "#cm-describe"),
      Step.new(:invite, "Invite your first 5 people", "Share the link by message, or put up the poster.",
               community.members_count.to_i >= 6, "#cm-invite"),
      Step.new(:post, "Post your first update", "News, a plan, a question: anything to get things going.",
               breaths.where(user_id: community.owner_id, welcome: false).exists?, "#cm-compose"),
      Step.new(:conversation, "Start a conversation", "When someone else posts, the group has come alive.",
               breaths.where.not(user_id: community.owner_id).exists?, "#cm-compose")
    ]
  end

  def checklist_key = "community-kit-#{community.id}"

  # Ready-to-send invite messages, with the real link in.
  def messages(invite_url)
    who = PEOPLE.fetch(community.kind, "the group")
    name = community.name
    about = community.description.present? ? " #{community.description.strip.delete_suffix('.')}." : ""
    [
      { key: "text", title: "Text or WhatsApp", whatsapp: true,
        body: "Hi! I've set up #{name} on Brethreign, a private space for #{who} to share news, plans and updates in one place.#{about} " \
              "Nobody sees your phone number. Join here (it's free): #{invite_url}" },
      { key: "announce", title: "Announcement to read out", whatsapp: false,
        body: "Quick announcement: we now have our own private space on Brethreign called #{name}. It's where we'll share news, plans, photos " \
              "and updates, so nobody misses anything. It's free, takes about a minute to join, and nobody sees your phone number. The link is #{invite_url}, or scan the " \
              "QR code on the poster. See you in there!" },
      { key: "email", title: "Email", whatsapp: false,
        body: "Subject: Join #{name} on Brethreign\n\nHi all,\n\nI've set up #{name}, a private space on Brethreign for #{who} to share " \
              "news, plans and updates in one place.#{about}\n\nIt's free, takes about a minute, and your phone number is never shown to the group. Join here:\n#{invite_url}\n\n" \
              "See you there,\n#{community.owner&.username}" }
    ]
  end
end
