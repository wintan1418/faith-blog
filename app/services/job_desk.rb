# frozen_string_literal: true

# Tech Bro's job desk: short, practical job-hunting cards (config/job_desk.yml)
# posted to the feed with a flyer each: a CV that gets read, the AI interview,
# job scams, getting paid, the first week on a contract. In order, starting
# again after the last. The flyers are drawn ahead of time
# (bin/rails job_desk:flyers) into public/share/job-desk.
module JobDesk
  TAG = "Job Desk"
  HOST = "brethreign.com"

  Card = Data.define(:slug, :chip, :status, :title, :tagline, :lines, :body, :ask, :link) do
    def flyer_path = "/share/job-desk/#{slug}-portrait.png"
    def url = "https://#{HOST}#{link}"
  end

  module_function

  def cards
    @cards ||= YAML.load_file(Rails.root.join("config/job_desk.yml")).map { |data|
      Card.new(status: "open", **data.transform_keys(&:to_sym))
    }.freeze
  end

  def posts = Post.joins(:tags).where(tags: { name: TAG.downcase })

  def next_card
    last = posts.order(created_at: :desc).first&.title
    index = cards.index { |card| card.title == last }
    cards[index ? (index + 1) % cards.size : 0]
  end

  def posted_today? = posts.where(created_at: Time.current.in_time_zone("Africa/Lagos").all_day).exists?

  def html(card)
    esc = ->(text) { ERB::Util.html_escape(text.to_s) }
    br = "<div><br></div>"
    [
      "<div><em>#{esc.(card.tagline)}</em></div>#{br}",
      "<ol>#{card.lines.map { |line| "<li>#{esc.(line)}</li>" }.join}</ol>",
      "<div>#{esc.(card.body)}</div>#{br}",
      "<div><strong>#{esc.(card.ask)}</strong></div>#{br}",
      %(<div>More from the job desk: <a href="#{esc.(card.url)}">#{esc.(card.url.delete_prefix('https://'))}</a></div>)
    ].join
  end

  def post!
    return if posted_today?
    card = next_card
    flyer = Rails.public_path.join(card.flyer_path.delete_prefix("/"))
    return unless flyer.exist? # never post a card without its flyer

    post = BotPages.post!(:techbro, title: card.title, html: html(card), tags: TAG) or return
    post.images.attach(io: flyer.open("rb"), filename: "job-desk-#{card.slug}.png", content_type: "image/png")
    post
  end
end
