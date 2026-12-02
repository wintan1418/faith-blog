# frozen_string_literal: true

# Brethreign Book Club: we read a book together, one chapter at a time. Each
# book is a JSON file in config/book_club/ (its details and a review of every
# chapter: the big idea, key ideas, a tool worth knowing, how to apply it,
# a faith-at-work reflection, takeaways and questions to talk about; a book
# may rename those headings with "labels", e.g. "Key scripture"). Each
# chapter is posted by the Book Club page as a part of the book's series.
module BookClub
  TAG = "Book Club"

  module_function

  def book(slug)
    path = Rails.root.join("config/book_club/#{slug}.json")
    JSON.parse(File.read(path)) if File.exist?(path)
  end

  def series(slug, meta)
    owner = BotPages.page(:books)&.then { |pg| pg.memberships.where(role: :owner, status: :active).first&.user || pg.created_by }
    return nil unless owner
    Series.find_by(user: owner, title: meta["series_title"]) ||
      Series.create!(user: owner, title: meta["series_title"], description: meta["series_description"].to_s.first(Series::DESCRIPTION_MAX))
  end

  def posted_chapters(series) = series.posts.where.not(series_position: nil).pluck(:series_position)

  # Posts the next chapter of the book that hasn't been posted yet.
  def post_next!(slug)
    meta = book(slug) or return nil
    sr = series(slug, meta) or return nil
    done = posted_chapters(sr)
    chapter = meta["chapters"].sort_by { |c| c["chapter"].to_i }.find { |c| done.exclude?(c["chapter"].to_i) }
    return nil unless chapter

    post = BotPages.post!(:books, title: "#{meta['short_title']} · Chapter #{chapter['chapter']}: #{chapter['title']}",
                                  html: html(meta, chapter, first: done.empty?), tags: "#{TAG}, #{meta['short_title']}")
    post&.update!(series: sr, series_position: chapter["chapter"].to_i)
    post
  end

  LABELS = { "framework" => "A tool worth knowing", "in_practice" => "Try it this week", "faith_at_work" => "Faith at work" }.freeze

  def html(meta, c, first: false)
    esc = ->(t) { ERB::Util.html_escape(t.to_s) }
    label = ->(k) { meta.dig("labels", k).presence || LABELS[k] }
    br = "<div><br></div>"
    out = []
    out << "<div><em>#{esc.(meta['intro'])}</em></div>#{br}" if first && meta["intro"].present?
    out << "<div><strong>#{esc.(c['hook'])}</strong></div>#{br}"
    out << "<div><strong>The big idea</strong></div><div>#{esc.(c['big_idea'])}</div>#{br}"
    out << "<div><strong>Key ideas</strong></div>"
    Array(c["key_ideas"]).each { |k| out << "<div><strong>#{esc.(k['heading'])}.</strong> #{esc.(k['text'])}</div>#{br}" }
    if c["framework"].present?
      out << "<div><strong>#{esc.(label.('framework'))}: #{esc.(c.dig('framework', 'name'))}</strong></div><div>#{esc.(c.dig('framework', 'text'))}</div>#{br}"
    end
    out << "<div><strong>#{esc.(label.('in_practice'))}</strong></div><div>#{esc.(c['in_practice'])}</div>#{br}"
    out << "<div><strong>#{esc.(label.('faith_at_work'))}</strong></div><div>#{esc.(c['faith_at_work'])}</div>#{br}" if c["faith_at_work"].present?
    out << "<div><strong>Takeaways</strong></div><ul>#{Array(c['takeaways']).map { |t| "<li>#{esc.(t)}</li>" }.join}</ul>"
    out << "<div><strong>Let's talk</strong></div><ol>#{Array(c['questions']).map { |q| "<li>#{esc.(q)}</li>" }.join}</ol>"
    out << "#{br}<div><em>#{esc.(meta['credit'])}</em> <a href=\"#{esc.(meta['link'])}\">#{esc.(meta['link_label'] || 'Read the book')}</a></div>"
    out.join
  end
end
