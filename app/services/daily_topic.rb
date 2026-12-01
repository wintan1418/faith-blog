# frozen_string_literal: true

# Topic of the day: one short question a day, posted from the official
# Brethreign page (config/daily_topics.yml), so the brethren answer in the
# comments. Topics go in order and start over after the last; seasonal ones
# (with `months:`) are skipped outside their months. One post per Lagos day.
module DailyTopic
  TAG = "Topic of the day"

  module_function

  def topics
    @topics ||= YAML.load_file(Rails.root.join("config/daily_topics.yml")).map do |t|
      t.is_a?(Hash) ? { text: t["text"].to_s, months: Array(t["months"]).map(&:to_i) } : { text: t.to_s, months: [] }
    end.freeze
  end

  def today = Time.current.in_time_zone("Africa/Lagos").to_date

  def page = Page.by_handle(OfficialPage::HANDLE).first

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  def posted_on?(date) = posts.where(published_at: date.in_time_zone("Africa/Lagos").all_day).exists?

  # The next topic after the last one posted, skipping out-of-season ones.
  def next_topic(date = today)
    last = posts.order(published_at: :desc).first
    last_text = last&.content&.to_plain_text.to_s
    start = topics.index { |t| last_text.include?(t[:text]) }
    start = start ? start + 1 : 0
    topics.size.times do |i|
      t = topics[(start + i) % topics.size]
      return t[:text] if t[:months].empty? || t[:months].include?(date.month)
    end
    nil
  end

  def body(text)
    "<div><strong>Topic of the day</strong></div><div><br></div><div>#{ERB::Util.html_escape(text)}</div>" \
      "<div><br></div><div>Share yours in the comments 👇</div>"
  end

  def post!(date = today)
    return if posted_on?(date)
    official = page
    text = next_topic(date)
    return unless official && text

    poster = official.memberships.where(role: :owner, status: :active).first&.user || official.created_by
    Post.create!(user: poster, page: official, kind: :breath, status: :published,
                 content: body(text), tag_list: TAG)
  end
end
