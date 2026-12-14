# frozen_string_literal: true

# bin/rails remote_work:flyers
# Draws the flyers for the remote AI work guides (config/remote_work.yml)
# into public/share/remote-work: a portrait PNG to share and a landscape JPG
# for link previews, per guide and for the whole board. Run it after editing
# the guides, on a Mac with Google Chrome, and commit the pictures.
namespace :remote_work do
  desc "Draw the remote AI work flyers into public/share/remote-work"
  task flyers: :environment do
    press = FlyerPress.new(out: Rails.root.join("public/share/remote-work"))
    edition = RemoteWork.edition
    common = { eyebrow: "Remote AI work · #{edition.place}", join: "The full step-by-step guide, free",
               shown_url: "brethreign.com/remote-work",
               facts: "Checked #{edition.checked_label}. Never pay anyone for a slot or an account." }

    sheets = edition.guides.map do |guide|
      { name: guide.slug, status: guide.status, title: guide.hook, tagline: guide.tagline,
        chip: RemoteWork.status_label(guide.status, edition.place), path: "/remote-work/#{guide.slug}",
        lines: guide.steps.map { |step| { mark: step.number, text: step.title } } }
    end
    sheets << { name: "overview", status: "open", title: edition.headline, tagline: "We checked each platform's own rules.",
                chip: "#{edition.place} edition", path: "/remote-work",
                lines: edition.guides.map { |guide|
                  { mark: { "open" => "✓", "some" => "•", "closed" => "✕" }.fetch(guide.status), tone: "is-#{guide.status}",
                    text: guide.name, small: RemoteWork.status_label(guide.status, edition.place) }
                } }

    sheets.each do |sheet|
      press.draw(sheet.merge(common, link: "https://brethreign.com#{sheet[:path]}?ref=flyer"))
      puts "Drew #{sheet[:name]}"
    end
  end
end
