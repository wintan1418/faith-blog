# frozen_string_literal: true

# The founder's inbox message about 21 Days Together: the launch video (a reel
# that plays in the chat), a short note and the links. Sent to every member on
# 30 Dec 2026, and to each new member after their welcome note until the
# 21 days are over. Once per person; running it again skips anyone who has it.
#
#   TogetherInvite.preview(user)   # the words one person would get
#   TogetherInvite.deliver!        # => number sent
module TogetherInvite
  FOUNDER = "wintan"
  REEL_CAPTION = /21 Days Together/i
  WEB = "https://brethreign.com"
  IOS = "https://apps.apple.com/app/id6835821959"
  ANDROID = "https://play.google.com/store/apps/details?id=com.brethreign.app"
  PLAN = "https://brethreign.com/together"

  module_function

  def founder = User.find_by(username: FOUNDER)

  # New members get it while there are days left to take part in.
  def for_new_members?(date = Together.today) = date <= Together::LAST

  def reel
    who = founder or return nil
    Reel.published.where(user: who).order(created_at: :desc).detect { |r| r.caption.to_s.match?(REEL_CAPTION) }
  end

  def preview(user, date = Together.today)
    name = user.display_name.to_s.split.first.presence || user.username
    <<~TEXT.strip
      Hi #{name} 👋

      A short video from me about 21 Days Together. Press play above 🎬

      #{when_line(date)}

      📅 See the plan: #{PLAN}

      Bring a friend along. Brethreign is free:
      🌐 Web: #{WEB}
      📱 iPhone: #{IOS}
      🤖 Android: #{ANDROID}

      Keep breathing.
      Wintan
      Founder, Brethreign
    TEXT
  end

  def when_line(date)
    if date < Together::START
      "It runs from 1 to 21 January: one small thing a day, starting with God. Day one drops on the 1st, so stay alert 🔔"
    else
      "It runs from 1 to 21 January: one small thing a day, starting with God. It's on now, and you can join in today 🔔"
    end
  end

  def deliver!(users: User.active, quiet: false)
    FounderReelMessage.deliver!(from: founder, clip: reel, users: users, quiet: quiet, log: "together invite") { |user| preview(user) }
  end
end
