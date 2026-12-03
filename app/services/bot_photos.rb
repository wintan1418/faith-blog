# frozen_string_literal: true

require "open-uri"

# Freely licensed Wikimedia Commons photos for the bots' posts. A photo is a
# hash from the bot's YAML: url (an upload.wikimedia.org image), page (its
# Commons page), author and license. Attached to the post and credited.
module BotPhotos
  USER_AGENT = "BrethreignBot/1.0 (https://brethreign.com)"
  TYPES = { ".png" => "image/png", ".webp" => "image/webp" }.freeze

  module_function

  def credit(photos)
    lines = Array.wrap(photos).compact.map do |img|
      esc = ->(t) { ERB::Util.html_escape(t.to_s.squish) }
      %(Photo: #{esc.(img['author'])}, #{esc.(img['license'])}, via <a href="#{esc.(img['page'])}">Wikimedia Commons</a>)
    end
    lines.empty? ? "" : "<div><br></div><div><em>#{lines.join('<br>')}</em></div>"
  end

  def attach(post, photos)
    Array.wrap(photos).compact.each_with_index do |img, i|
      url = img["url"].presence or next
      ext = File.extname(URI.parse(url).path).downcase.presence || ".jpg"
      post.images.attach(io: download(url), filename: "photo-#{i + 1}#{ext}", content_type: TYPES.fetch(ext, "image/jpeg"))
    rescue StandardError => e
      Rails.logger.warn("[bot photos] #{url}: #{e.class} #{e.message}")
    end
  end

  def download(url) = URI.parse(url).open("User-Agent" => USER_AGENT, read_timeout: 15)
end
