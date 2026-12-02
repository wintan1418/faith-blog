# frozen_string_literal: true

# Career Compass: a "green" career path, one that's still growing and not yet
# crowded with beginners (config/career_paths.yml), posted by the Career
# Compass page: why it's green, the work, the skills, free places to start,
# job titles to search for and one first step. In order, starting again
# after the last.
module CareerCompass
  TAG = "Career Compass"
  TITLE_PREFIX = "Green career path: "

  module_function

  def paths = @paths ||= YAML.load_file(Rails.root.join("config/career_paths.yml")).freeze

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  def next_path
    last = posts.order(created_at: :desc).first&.title.to_s.delete_prefix(TITLE_PREFIX)
    index = paths.index { |p| p["title"] == last }
    paths[index ? (index + 1) % paths.size : 0]
  end

  def posted_today?
    posts.where(created_at: Time.current.in_time_zone("Africa/Lagos").all_day).exists?
  end

  def html(c)
    esc = ->(t) { ERB::Util.html_escape(t.to_s) }
    br = "<div><br></div>"
    list = ->(items) { "<ul>#{Array(items).map { |i| "<li>#{esc.(i)}</li>" }.join}</ul>" }
    links = Array(c["start"]).map { |name, url| %(<li><a href="#{esc.(url)}">#{esc.(name)}</a></li>) }.join
    [
      "<div><em>#{esc.(c['field'])}</em></div>#{br}",
      "<div><strong>Why it's still green</strong></div><div>#{esc.(c['why'])}</div>#{br}",
      "<div><strong>What you'd do</strong></div><div>#{esc.(c['work'])}</div>#{br}",
      "<div><strong>Skills to build</strong></div>#{list.(c['skills'])}",
      "<div><strong>Start free</strong></div><ul>#{links}</ul>",
      "<div><strong>Job titles to search for</strong></div><div>#{esc.(Array(c['roles']).join(' · '))}</div>#{br}",
      "<div><strong>A good fit if</strong> #{esc.(c['fit'].to_s.sub(/\A(\w)/) { Regexp.last_match(1).downcase })}</div>#{br}",
      "<div><strong>Your first step this week:</strong> #{esc.(c['step'])}</div>#{br}",
      "<div><em>Job markets differ by country, so check job boards near you, and Brethreign Jobs for remote roles. " \
      "Already working in this field? Share a tip in the comments for someone starting out.</em></div>"
    ].join
  end

  def post!
    return if posted_today?
    c = next_path
    BotPages.post!(:careers, title: "#{TITLE_PREFIX}#{c['title']}", html: html(c), tags: TAG)
  end
end
