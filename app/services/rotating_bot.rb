# frozen_string_literal: true

# Shared by the bots that post from a YAML list in order (Did You Know?,
# Style Notes, Wanderlist): the next entry after the last one posted, starting
# again after the last; at most once a day. Each bot defines PAGE, TAG, FILE,
# title_for(entry) and html(entry). An entry may carry an `image` (a freely
# licensed Wikimedia Commons photo: url, page, author, license); it is attached
# to the post and credited at the bottom.
require "open-uri"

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
    post = BotPages.post!(self::PAGE, title: title_for(entry), html: html(entry) + photo_credit(entry), tags: self::TAG)
    attach_image(post, entry) if post
    post
  end

  def photo_credit(e)
    img = e["image"] or return ""
    link = %(<a href="#{esc(img['page'])}">Wikimedia Commons</a>)
    "#{br}<div><em>Photo: #{esc(img['author'])}, #{esc(img['license'])}, via #{link}</em></div>"
  end

  def attach_image(post, e)
    url = e.dig("image", "url").presence or return
    io = download(url)
    ext = File.extname(URI.parse(url).path).downcase.presence || ".jpg"
    type = { ".png" => "image/png", ".webp" => "image/webp" }.fetch(ext, "image/jpeg")
    post.images.attach(io: io, filename: "photo#{ext}", content_type: type)
  rescue StandardError => e
    Rails.logger.warn("[#{name}] photo: #{e.class} #{e.message}")
  end

  def download(url) = URI.parse(url).open("User-Agent" => "BrethreignBot/1.0 (https://brethreign.com)", read_timeout: 15)

  def esc(text) = ERB::Util.html_escape(text.to_s.squish)
  def br = "<div><br></div>"
  def source_line(e) = %(<div><em>Source: <a href="#{esc(e['source_url'])}">#{esc(e['source_name'])}</a></em></div>)
end
