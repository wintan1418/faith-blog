# frozen_string_literal: true

# Style Notes: tasteful, modest style for men and women from cultures around
# the world (config/style_notes.yml): gowns, kaftans, shoes, fabrics, care.
module StyleNotes
  extend RotatingBot

  PAGE = :style
  TAG = "Style Notes"
  FILE = "style_notes.yml"

  def self.title_for(e) = e["title"].to_s.squish

  def self.html(e)
    points = Array(e["points"]).map { |pt| "<li>#{esc(pt)}</li>" }.join
    [ "<div>#{esc(e['intro'])}</div>#{br}", "<ul>#{points}</ul>",
      "<div><strong>Tip:</strong> #{esc(e['tip'])}</div>#{br}",
      "<div><em>How do you wear it where you live? Share a tip in the comments.</em></div>" ].join
  end
end
