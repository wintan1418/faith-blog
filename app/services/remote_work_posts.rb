# frozen_string_literal: true

# Tech Bro posts the remote AI work guides (RemoteWork) to the feed, one
# guide at a time with its flyer: the headline, why, the steps in a line
# each, the warning and a link to the full guide. The worldwide edition goes
# first, then each country edition. Each guide is posted once
# for every time the guides are re-checked (the edition's checked_on date),
# so the feed gets a fresh round when the statuses are updated and is never
# sent the same post on a loop.
module RemoteWorkPosts
  TAG = "Remote AI Work"
  HOST = "brethreign.com"

  module_function

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  # The first guide, in any edition, not yet posted since that edition was
  # last checked, with its edition.
  def next_pair
    RemoteWork.editions.each_value do |edition|
      posted = posts.where(created_at: edition.checked_on.beginning_of_day..).pluck(:title)
      guide = edition.guides.find { |candidate| posted.exclude?(candidate.hook) }
      return [ edition, guide ] if guide
    end
    nil
  end

  def posted_today? = posts.where(created_at: Time.current.in_time_zone("Africa/Lagos").all_day).exists?

  def guide_url(edition, guide) = "https://#{HOST}#{edition.guide_path(guide)}"

  def html(guide, edition)
    esc = ->(text) { ERB::Util.html_escape(text.to_s) }
    br = "<div><br></div>"
    url = guide_url(edition, guide)
    [
      "<div><em>#{esc.(edition.name)} edition · #{esc.(edition.guide_label(guide))} · checked #{esc.(edition.checked_label)}</em></div>#{br}",
      "<div>#{esc.(guide.why)}</div>#{br}",
      "<div><strong>#{guide.closed? ? 'What to do instead' : 'How to get in, step by step'}</strong></div>",
      "<ol>#{guide.steps.map { |step| "<li>#{esc.(step.title)}</li>" }.join}</ol>",
      "<div><strong>Know this first:</strong> #{esc.(guide.note)}</div>#{br}",
      "<div>No real platform charges you to apply. Never pay anyone for a slot or an account.</div>#{br}",
      %(<div>Every step explained, with the flyer to share: <a href="#{esc.(url)}">#{esc.(url.delete_prefix('https://'))}</a></div>#{br}),
      "<div>#{esc.(edition.ask)}</div>"
    ].join
  end

  def post!
    return if posted_today?
    edition, guide = next_pair
    return unless guide

    flyer = Rails.public_path.join(guide.flyer_path.delete_prefix("/"))
    return unless flyer.exist? # never post a guide without its flyer

    post = BotPages.post!(:techbro, title: guide.hook, html: html(guide, edition), tags: TAG) or return
    post.images.attach(io: flyer.open("rb"), filename: "remote-ai-work-#{edition.key}-#{guide.slug}.png", content_type: "image/png")
    post
  end
end
