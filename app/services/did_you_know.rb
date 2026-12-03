# frozen_string_literal: true

# Did You Know?: one surprising, true fact a day (config/did_you_know.yml),
# each checked against a trusted source whose link is always shown.
module DidYouKnow
  extend RotatingBot

  PAGE = :didyouknow
  TAG = "Did You Know"
  FILE = "did_you_know.yml"

  # The fact is the title (in full, so nothing is cut); the post adds the detail and the source.
  def self.title_for(e) = "Did you know? #{e['fact'].to_s.squish}"

  def self.html(e)
    [ "<div>#{esc(e['detail'])}</div>#{br}", source_line(e), br,
      "<div><em>Know a fun fact? Share it in the comments, with your source.</em></div>" ].join
  end
end
