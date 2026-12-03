# frozen_string_literal: true

# Brethreign Daily: morning and evening @brethreign posts a Life Scroll flyer with
# one punchy line (config/brethreign_daily.yml), e.g. "On Brethreign we don't
# ~~doom scroll~~. We life scroll." The flyers are rendered ahead of time
# (bin/rails brethreign_daily:flyers) into vendor/brethreign_daily/NN.jpg.
module BrethreignDaily
  extend RotatingBot

  TAG = "Brethreign Daily"
  FILE = "brethreign_daily.yml"

  # The struck words carry a combining long stroke (U+0336), so the title reads
  # crossed out in the feed too: "On Brethreign we don't d̶o̶o̶m̶ ̶s̶c̶r̶o̶l̶l̶. We life scroll."
  def self.title_for(e)
    struck = e["strike"].to_s.squish.sub(/[.!?]\z/, "")
    stop = e["strike"].to_s.squish[/[.!?]\z/].to_s
    [ e["lead"], struck.chars.map { |c| "#{c}\u0336" }.join + stop, e["keep"] ].compact_blank.join(" ").squish
  end

  def self.html(e)
    [ "<div><strong>#{esc(e['lead'])} <del>#{esc(e['strike'])}</del> #{esc(e['keep'])}</strong></div>#{br}",
      "<div>If that's you, share it. Tag someone who needs a softer corner of the internet today.</div>#{br}",
      "<div><em>Find your people. Find room to breathe. #LifeScroll #BrethreignDaily</em></div>" ].join
  end

  def self.page = Page.by_handle(OfficialPage::HANDLE).first

  def self.flyer_path(index) = Rails.root.join("vendor/brethreign_daily", format("%02d.jpg", index + 1))

  def self.post!(date: Time.current.in_time_zone("Africa/Lagos").to_date)
    return if posted_recently? || entries.empty?

    pg = page or return
    poster = pg.memberships.where(role: :owner, status: :active).first&.user || pg.created_by
    entry = next_entry
    flyer = flyer_path(entries.index(entry))
    return unless flyer.exist? # never post a line without its flyer

    post = Post.create!(user: poster, page: pg, kind: :breath, status: :published, title: title_for(entry),
                        content: html(entry), tag_list: TAG)
    post.images.attach(io: flyer.open("rb"), filename: "life-scroll-#{date}.jpg", content_type: "image/jpeg")
    post
  end
end
