# frozen_string_literal: true

# bin/rails remote_work:flyers
# Draws the flyers for the remote AI work guides (config/remote_work.yml)
# into public/share/remote-work: a portrait PNG to share and a landscape JPG
# for link previews, per guide and for the whole board. Run it after editing
# the guides, on a Mac with Google Chrome, and commit the pictures.
namespace :remote_work do
  desc "Draw the remote AI work flyers into public/share/remote-work"
  task flyers: :environment do
    chrome = ENV.fetch("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    abort "Google Chrome not found at #{chrome}" unless File.executable?(chrome)

    template = ERB.new(Rails.root.join("lib/remote_work/flyer.html.erb").read, trim_mode: "-")
    work = Rails.root.join("tmp/remote_work_flyers").tap(&:mkpath)
    out = Rails.root.join("public/share/remote-work").tap(&:mkpath)
    edition = RemoteWork.edition
    host = "https://brethreign.com"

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
      qr = RQRCode::QRCode.new("#{host}#{sheet[:path]}?ref=flyer", level: :m)
                          .as_svg(color: "07120d", shape_rendering: "crispEdges", module_size: 10, standalone: true, use_path: true)
      { "portrait" => [ 1080, 1350 ], "landscape" => [ 1200, 630 ] }.each do |shape, (width, height)|
        html = template.result_with_hash(
          **sheet.slice(:title, :tagline, :chip, :lines, :status), shape: shape, qr: qr,
          eyebrow: "Remote AI work · #{edition.place}", shown_url: "brethreign.com/remote-work",
          checked: edition.checked_label, fonts: Rails.root.join("app/assets/fonts"), brand: Rails.root.join("public/brand")
        )
        page = work.join("#{sheet[:name]}-#{shape}.html").tap { |file| file.write(html) }
        png = work.join("#{sheet[:name]}-#{shape}.png")
        system(chrome, "--headless=new", "--hide-scrollbars", "--force-device-scale-factor=1", "--virtual-time-budget=4000",
               "--window-size=#{width},#{height}", "--screenshot=#{png}", "file://#{page}", out: File::NULL, err: File::NULL) or abort "Chrome failed on #{page}"
        if shape == "portrait"
          FileUtils.cp(png, out.join("#{sheet[:name]}-portrait.png"))
        else
          system("sips", "-s", "format", "jpeg", "-s", "formatOptions", "88", png.to_s, "--out", out.join("#{sheet[:name]}-landscape.jpg").to_s, out: File::NULL) or abort "sips failed"
        end
      end
      puts "Drew #{sheet[:name]}"
    end
  end
end
