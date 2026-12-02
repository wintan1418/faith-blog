# frozen_string_literal: true

# The brand typefaces for server-drawn images (libvips/Pango), shipped in
# vendor/fonts so every server draws them the same: Author for titles and
# labels, Sora for text, Fraunces for display moments (Brand Identity Manual).
module BrandFonts
  DIR = Rails.root.join("vendor/fonts")
  FILES = {
    "Author Bold" => "Author-Bold.ttf", "Author" => "Author-Semibold.ttf",
    "Sora Bold" => "Sora-Bold.ttf", "Sora SemiBold" => "Sora-SemiBold.ttf", "Sora" => "Sora-Regular.ttf",
    "Fraunces Italic" => "Fraunces-Italic.ttf", "Fraunces" => "Fraunces-Bold.ttf"
  }.freeze

  # The font file for a Pango description such as "Sora Bold" or "Fraunces Italic 40".
  def self.file_for(description)
    desc = description.to_s
    family = %w[Author Sora Fraunces].find { |f| desc.include?(f) } || "Sora"
    style = desc[/\b(Bold|SemiBold|Semibold|Medium|Italic)\b/, 1].to_s
    key = case [ family, style ]
    in [ "Sora", "SemiBold" | "Semibold" | "Medium" ] then "Sora SemiBold"
    in [ "Fraunces", "Italic" ] then "Fraunces Italic"
    in [ _, "Bold" ] then "#{family} Bold"
    else family
    end
    DIR.join(FILES.fetch(key) { FILES.fetch(family) }).to_s
  end
end
