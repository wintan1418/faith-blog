# frozen_string_literal: true

# Around the World: every Monday, what's happening in the week ahead
# (config/world_events.yml, each date checked with an official source).
module AroundTheWorld
  TAG = "Around the World"
  LAGOS = "Africa/Lagos"
  PHOTOS = 4 # the week's first few events that have a photo
  KIND_LABELS = { "holiday" => "Holiday", "festival" => "Festival", "faith" => "Faith", "sport" => "Sport",
                  "culture" => "Culture", "science" => "Sky and science", "awareness" => "World day" }.freeze

  module_function

  def events = @events ||= YAML.load_file(Rails.root.join("config/world_events.yml")).freeze

  def week(from)
    to = from + 6
    # Each event once, in the week it starts (a month-long market isn't news every Monday).
    events.select { |e| Date.parse(e["starts"]).between?(from, to) }
          .sort_by { |e| Date.parse(e["starts"]) }
  end

  def title_for(from) = "This week around the world · #{from.strftime('%-d %b')} to #{(from + 6).strftime('%-d %b')}"

  def dates(e)
    s = Date.parse(e["starts"])
    f = Date.parse(e["ends"])
    s == f ? s.strftime("%a %-d %b") : "#{s.strftime('%-d %b')} to #{f.strftime('%-d %b')}"
  end

  def html(list)
    esc = ->(t) { ERB::Util.html_escape(t.to_s.squish) }
    items = list.map do |e|
      link = "<a href=\"#{esc.(e['source_url'])}\">#{esc.(e['source_name'])}</a>"
      "<li><strong>#{esc.(e['name'])}</strong> · #{esc.(dates(e))} · #{esc.(e['place'])}<br>#{esc.(e['what'])} #{link}</li>"
    end
    [ "<div>Here's what's happening around the world this week.</div><div><br></div>", "<ul>#{items.join}</ul>",
      "<div><em>Celebrating one of these where you are? Share a photo or a story in the comments.</em></div>" ].join
  end

  def post!(today = Time.current.in_time_zone(LAGOS).to_date)
    title = title_for(today)
    return if Post.exists?(title: title)

    list = week(today)
    return if list.size < 2

    photos = list.filter_map { |e| e["image"] }.first(PHOTOS)
    post = BotPages.post!(:events, title: title, html: html(list) + BotPhotos.credit(photos), tags: TAG)
    BotPhotos.attach(post, photos) if post
    post
  end
end
