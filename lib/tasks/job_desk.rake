# frozen_string_literal: true

# bin/rails job_desk:flyers
# Draws a flyer for every card on Tech Bro's job desk (config/job_desk.yml)
# into public/share/job-desk. Run it after editing the cards, on a Mac with
# Google Chrome, and commit the pictures.
namespace :job_desk do
  desc "Draw the job desk flyers into public/share/job-desk"
  task flyers: :environment do
    press = FlyerPress.new(out: Rails.root.join("public/share/job-desk"), landscape: false)
    JobDesk.cards.each do |card|
      press.draw(
        name: card.slug, status: card.status, chip: card.chip, eyebrow: "Tech Bro · Job desk",
        title: card.title, tagline: card.tagline,
        lines: card.lines.each_with_index.map { |line, index| { mark: card.status == "closed" ? "✕" : index + 1, text: line } },
        join: "Career help, free", shown_url: "brethreign.com#{card.link}",
        facts: "Built on Christian values, open to everyone. Web, Android and iPhone.",
        link: "#{card.url}?ref=flyer"
      )
      puts "Drew #{card.slug}"
    end
  end
end
