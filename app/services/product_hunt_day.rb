# frozen_string_literal: true

# Product Hunt launch day (8 December 2026, 12:01am Pacific = 9:01am Lagos):
# a dismissible banner on the feed for the 24 hours of the launch, plus one
# feed post and one inbox message from the founder (ProductHuntDayJob). The
# ask is to visit and comment or review; never to "upvote" (Product Hunt rules).
module ProductHuntDay
  URL = "https://www.producthunt.com/posts/brethreign"
  STARTS = Time.find_zone("America/Los_Angeles").local(2026, 12, 8, 0, 1)
  ENDS = STARTS + 24.hours
  DISMISS_KEY = "producthunt-day-2026"
  POST_TITLE = "We're live on Product Hunt today 🚀"
  FOUNDER = "wintan"

  module_function

  def live?(now = Time.current) = now >= STARTS && now < ENDS

  def founder = User.find_by(username: FOUNDER)

  def post_html
    [
      "Family, today Brethreign launches on <strong>Product Hunt</strong>, where people from all over the world discover new apps. 🚀",
      "If Brethreign has been a kinder corner of the internet for you, please visit our launch page and leave a comment or a review about what it means to you. It takes a minute, and it helps more people find us.",
      %(👉 <a href="#{URL}">See Brethreign on Product Hunt</a>),
      "Thank you for building this with us. 💚<br>Juwon (Wintan)<br>Founder, Brethreign"
    ].map { |p| "<div>#{p}</div><div><br></div>" }.join
  end

  def inbox_text(user)
    name = user.display_name.to_s.split.first.presence || user.username
    <<~TEXT.strip
      Hi #{name} 👋

      Today Brethreign launches on Product Hunt, where people around the world discover new apps. 🚀

      If Brethreign has been good for you, would you visit our launch page and leave a short comment or review? It takes a minute and helps more people find us:
      #{URL}

      Thank you for being part of this family. 💚
      Wintan
      Founder, Brethreign
    TEXT
  end

  # The feed post and the inbox messages, once.
  def announce!
    who = founder or return
    return if Post.where(user: who, title: POST_TITLE).exists?

    Post.create!(user: who, title: POST_TITLE, content: post_html, kind: :breath, status: :published,
                 moderation_status: :approved, published_at: Time.current, tag_list: "Announcement, Product Hunt")
    User.active.where.not(id: who.id).find_each do |user|
      Conversation.find_or_create_between!(who, user).messages.create!(sender: who, body: inbox_text(user), quiet: true)
    rescue StandardError => e
      Rails.logger.warn("[product hunt day] inbox to #{user.id} failed: #{e.class}")
    end
  end
end
