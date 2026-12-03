# frozen_string_literal: true

# Shared by the bots that post from a YAML list in order (Did You Know?,
# Style Notes, Wanderlist): the next entry after the last one posted, starting
# again after the last; at most once a day. Each bot defines PAGE, TAG, FILE,
# title_for(entry) and html(entry). An entry may carry an `image` (a freely
# licensed Wikimedia Commons photo: url, page, author, license); it is attached
# to the post and credited at the bottom (BotPhotos).
module RotatingBot
  def entries = @entries ||= YAML.load_file(Rails.root.join("config", self::FILE)).freeze

  def posts = Post.joins(:tags).where(tags: { name: self::TAG.downcase })

  def posted_today?
    posts.where(created_at: Time.current.in_time_zone("Africa/Lagos").all_day).exists?
  end

  def next_entry
    last = posts.order(created_at: :desc).first&.title
    index = entries.index { |e| title_for(e) == last }
    entries[index ? (index + 1) % entries.size : 0]
  end

  def post!
    return if posted_today? || entries.empty?

    entry = next_entry
    post = BotPages.post!(self::PAGE, title: title_for(entry), html: html(entry) + BotPhotos.credit(entry["image"]), tags: self::TAG)
    BotPhotos.attach(post, entry["image"]) if post
    post
  end

  def esc(text) = ERB::Util.html_escape(text.to_s.squish)
  def br = "<div><br></div>"
  def source_line(e) = %(<div><em>Source: <a href="#{esc(e['source_url'])}">#{esc(e['source_name'])}</a></em></div>)
end
