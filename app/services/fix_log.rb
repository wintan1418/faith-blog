# frozen_string_literal: true

# The Fix Log: when something on Brethreign breaks and we fix it, the
# Brethreign Fix Log page says so on the feed, in plain words: what happened,
# who it affected and what we did. Entries live in config/fix_log.yml (added
# with each fix); each is posted once, the oldest unposted first, one per run.
module FixLog
  TAG = "Fix Log"
  TITLE_PREFIX = "Fixed: "

  module_function

  def entries = YAML.load_file(Rails.root.join("config/fix_log.yml")).to_a

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  def title_for(entry) = "#{TITLE_PREFIX}#{entry['title']}"

  def pending
    posted = posts.pluck(:title).to_set
    entries.reject { |e| posted.include?(title_for(e)) }
  end

  def html(e)
    esc = ->(t) { ERB::Util.html_escape(t.to_s.squish) }
    br = "<div><br></div>"
    parts = []
    parts << "<div><em>#{esc.(e['when'])}</em></div>#{br}" if e["when"].present?
    parts << "<div><strong>What happened</strong></div><div>#{esc.(e['what'])}</div>#{br}"
    parts << "<div><strong>Who it affected</strong></div><div>#{esc.(e['who'])}</div>#{br}" if e["who"].present?
    parts << "<div><strong>What we did</strong></div><div>#{esc.(e['fix'])}</div>#{br}"
    parts << "<div><strong>What you need to do</strong></div><div>#{esc.(e['action'].presence || 'Nothing. It is already fixed.')}</div>#{br}"
    parts << "<div><em>Sorry for the trouble, and thank you for your patience. Spotted something else that isn't working? " \
             "Tell us in Settings → Send feedback.</em></div>"
    parts.join
  end

  def post!
    entry = pending.first or return
    BotPages.post!(:fixes, title: title_for(entry), html: html(entry), tags: TAG)
  end
end
