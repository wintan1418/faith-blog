# frozen_string_literal: true

# Tech Bro's posts: one stage of one pathway at a time (see Pathways), going
# across the fields so the feed gets variety: every pathway's stage 1, then
# every stage 2, and so on, then from the top again. Each post lists the free
# resources and links to the full pathway to tick off progress.
module TechBro
  TAG = "Tech Bro"

  module_function

  def sequence = Pathways.all.first.stages.size.times.flat_map { |i| Pathways.all.map { |p| [ p, p.stages[i] ] } }

  def title_for(pathway, stage) = "#{pathway.title} · Stage #{stage.number}: #{stage.title}"

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  def next_pair
    last = posts.order(created_at: :desc).first&.title
    index = sequence.index { |p, s| title_for(p, s) == last }
    sequence[index ? (index + 1) % sequence.size : 0]
  end

  def posted_today? = posts.where(created_at: Time.current.in_time_zone("Africa/Lagos").all_day).exists?

  def html(pathway, stage)
    esc = ->(t) { ERB::Util.html_escape(t.to_s) }
    url = Rails.application.routes.url_helpers.pathway_url(pathway.slug, anchor: "stage-#{stage.number}", host: "brethreign.com", protocol: "https")
    br = "<div><br></div>"
    out = []
    out << "<div><em>#{esc.(pathway.tagline)}</em> #{stage.number == 1 ? "New to #{esc.(pathway.title)}? Start here." : "Stage #{stage.number} of 4."}</div>#{br}"
    out << "<div><strong>By the end of this stage</strong> (#{esc.(stage.weeks)}): #{esc.(stage.goal)}</div>#{br}"
    out << "<div><strong>Free resources</strong></div><ul>"
    stage.resources.each { |r| out << %(<li><a href="#{esc.(r.url)}">#{esc.(r.name)}</a>: #{esc.(r.note)}</li>) }
    out << "</ul>"
    out << "<div><strong>Build this:</strong> #{esc.(stage.project)}</div>#{br}" if stage.project.present?
    out << "<div><strong>Tips</strong></div><ul>#{stage.tips.map { |t| "<li>#{esc.(t)}</li>" }.join}</ul>" if stage.tips.any?
    out << "<div><strong>Roles this leads to:</strong> #{esc.(pathway.roles.join(' · '))}</div>#{br}" if stage.number == 1
    out << %(<div>Follow the full #{esc.(pathway.title)} pathway and tick off your progress: <a href="#{esc.(url)}">#{esc.(url.sub(%r{\Ahttps://}, '').sub(/#.*/, ''))}</a></div>)
    out << "<div><br></div><div>Learning this? Say hi in the comments and find a study buddy. 💪</div>"
    out.join
  end

  def post!
    return if posted_today?
    pathway, stage = next_pair
    BotPages.post!(:techbro, title: title_for(pathway, stage), html: html(pathway, stage), tags: TAG)
  end
end
