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
      license = (url = license_url(img["license"])) ? %(<a href="#{url}">#{esc.(img['license'])}</a>) : esc.(img["license"])
      %(Photo: #{esc.(img['author'])}, #{license}, via <a href="#{esc.(img['page'])}">Wikimedia Commons</a>)
    end
    lines.empty? ? "" : "<div><br></div><div><em>#{lines.join('<br>')}</em></div>"
  end

  # The Creative Commons deed for "CC BY-SA 4.0", "CC BY 2.0", "CC0"...; nil for public domain.
  def license_url(name)
    case name.to_s.strip
    when /\ACC0/i then "https://creativecommons.org/publicdomain/zero/1.0/"
    when /\ACC (BY(?:-SA)?) (\d\.\d)/i then "https://creativecommons.org/licenses/#{::Regexp.last_match(1).downcase}/#{::Regexp.last_match(2)}/"
    end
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

  def download(url) = URI.parse(url).open("User-Agent" => USER_AGENT, open_timeout: 5, read_timeout: 15)
end
