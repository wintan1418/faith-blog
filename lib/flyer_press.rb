# frozen_string_literal: true

# Draws Brethreign flyers from one template (lib/flyer_press.html.erb) with
# headless Google Chrome: a 1080x1350 portrait PNG to share, and optionally a
# 1200x630 landscape JPG for link previews. Used by the rake tasks
# remote_work:flyers and job_desk:flyers, on a Mac; the pictures are committed.
#
# A sheet is a hash: name, status (open | some | closed, which picks the
# colours), chip, eyebrow, title, tagline, lines ([{ mark:, text:, tone:,
# small: }]), join, shown_url, facts, and link (what the QR code opens).
class FlyerPress
  SHAPES = { "portrait" => [ 1080, 1350 ], "landscape" => [ 1200, 630 ] }.freeze
  CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

  def initialize(out:, landscape: true)
    @chrome = ENV.fetch("CHROME", CHROME)
    raise "Google Chrome not found at #{@chrome}" unless File.executable?(@chrome)

    @template = ERB.new(Rails.root.join("lib/flyer_press.html.erb").read, trim_mode: "-")
    @work = Rails.root.join("tmp/flyer_press").tap(&:mkpath)
    @out = Pathname(out).tap(&:mkpath)
    @shapes = landscape ? SHAPES : SHAPES.slice("portrait")
  end

  def draw(sheet)
    qr = RQRCode::QRCode.new(sheet.fetch(:link), level: :m)
                        .as_svg(color: "07120d", shape_rendering: "crispEdges", module_size: 10, standalone: true, use_path: true)
    @shapes.each do |shape, (width, height)|
      html = @template.result_with_hash(
        **sheet.slice(:status, :chip, :eyebrow, :title, :tagline, :lines, :join, :shown_url, :facts),
        shape: shape, qr: qr, fonts: Rails.root.join("app/assets/fonts"), brand: Rails.root.join("public/brand")
      )
      page = @work.join("#{sheet[:name]}-#{shape}.html").tap { |file| file.write(html) }
      png = @work.join("#{sheet[:name]}-#{shape}.png")
      system(@chrome, "--headless=new", "--hide-scrollbars", "--force-device-scale-factor=1", "--virtual-time-budget=4000",
             "--window-size=#{width},#{height}", "--screenshot=#{png}", "file://#{page}", out: File::NULL, err: File::NULL) or raise "Chrome failed on #{page}"
      save(png, shape, sheet[:name])
    end
  end

  private

  def save(png, shape, name)
    return FileUtils.cp(png, @out.join("#{name}-portrait.png")) if shape == "portrait"

    system("sips", "-s", "format", "jpeg", "-s", "formatOptions", "88", png.to_s, "--out", @out.join("#{name}-landscape.jpg").to_s, out: File::NULL) or raise "sips failed"
  end
end
