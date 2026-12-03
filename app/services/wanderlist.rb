# frozen_string_literal: true

# Wanderlist: a destination from around the world (config/wanderlist.yml):
# the sights, the best time to go, a local tip and the official site.
module Wanderlist
  extend RotatingBot

  PAGE = :travel
  TAG = "Wanderlist"
  FILE = "wanderlist.yml"

  def self.title_for(e) = "Wanderlist: #{e['title'].to_s.squish}"

  def self.html(e)
    see = Array(e["see"]).map { |s| "<li>#{esc(s)}</li>" }.join
    parts = [ "<div><em>#{esc(e['region'])}</em></div>#{br}", "<div>#{esc(e['intro'])} #{esc(e['why'])}</div>#{br}",
              "<div><strong>Don't miss</strong></div><ul>#{see}</ul>",
              "<div><strong>Best time to go:</strong> #{esc(e['best_time'])}</div>#{br}",
              "<div><strong>Local tip:</strong> #{esc(e['tip'])}</div>#{br}" ]
    parts << "<div><strong>Heritage:</strong> #{esc(e['heritage'])}</div>#{br}" if e["heritage"].present?
    parts << %(<div><em>Plan your visit: <a href="#{esc(e['source_url'])}">#{esc(e['source_name'])}</a></em></div>#{br})
    parts << "<div><em>Been there, or live there? Tell us what not to miss.</em></div>"
    parts.join
  end
end
