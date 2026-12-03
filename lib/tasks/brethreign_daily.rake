# frozen_string_literal: true

# Renders every Brethreign Daily line (config/brethreign_daily.yml) as a Life
# Scroll flyer, vendor/brethreign_daily/NN.jpg, with headless Chrome. Run it
# after adding or changing a line, and commit the pictures:
#   bin/rails brethreign_daily:flyers            (all)
#   ONLY=3 bin/rails brethreign_daily:flyers     (just line 3)
namespace :brethreign_daily do
  desc "Render the Brethreign Daily flyers"
  task flyers: :environment do
    require "erb"
    require "vips"
    chrome = ENV.fetch("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    template = ERB.new(Rails.root.join("lib/brethreign_daily/flyer.html.erb").read)
    out = Rails.root.join("vendor/brethreign_daily").tap(&:mkpath)
    typo = ->(t) { ERB::Util.html_escape(t.to_s.squish.tr("'", "’")) }

    Dir.mktmpdir do |tmp|
      BrethreignDaily.entries.each_with_index do |e, i|
        next if ENV["ONLY"].present? && ENV["ONLY"].to_i != i + 1

        root = "file://#{Rails.root}"
        lead, strike, keep = typo.(e["lead"]).sub(/ (\S+)\z/, '&nbsp;\1'), typo.(e["strike"]), typo.(e["keep"])
        html = File.join(tmp, "#{i + 1}.html")
        File.write(html, template.result(binding))
        png = File.join(tmp, "#{i + 1}.png")
        system(chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
               "--force-device-scale-factor=1", "--window-size=1080,1350", "--virtual-time-budget=3000",
               "--screenshot=#{png}", "file://#{html}", err: File::NULL, out: File::NULL) or abort("Chrome failed on line #{i + 1}")
        Vips::Image.new_from_file(png).jpegsave(BrethreignDaily.flyer_path(i).to_s, Q: 88, strip: true)
        puts "#{i + 1}. #{e['strike']} -> #{e['keep']}"
      end
    end
  end
end
