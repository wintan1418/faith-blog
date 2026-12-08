# frozen_string_literal: true

require "vips"

# Every status photo is re-encoded on the server, whatever the phone sent:
# turned upright, scaled to at most MAX_SIDE on its longest side, saved as
# WebP with ALL metadata dropped (camera details and GPS location never reach
# anyone), plus a tiny blurred preview shown while the full picture loads.
module StatusImage
  MAX_SIDE = 1440
  QUALITY = 82
  PLACEHOLDER_SIDE = 24
  MAX_INPUT_BYTES = 25.megabytes # before processing (phones that skipped the in-browser resize)
  MAX_PIXELS = 50_000_000 # refuse decompression bombs

  class Invalid < StandardError; end

  Result = Data.define(:io, :filename, :content_type, :width, :height, :placeholder, :byte_size)

  module_function

  def process(upload)
    raise Invalid, "Choose a photo" if upload.blank?
    path = upload.respond_to?(:path) ? upload.path : upload.to_s
    size = File.size?(path).to_i
    raise Invalid, "That photo is too large" if size > MAX_INPUT_BYTES
    raise Invalid, "That file isn't a photo we can use" if size.zero?

    image = Vips::Image.new_from_file(path)
    raise Invalid, "That photo is too large" if image.width * image.height > MAX_PIXELS

    image = image.autorot
    image = image.colourspace(:srgb) unless image.interpretation == :srgb || image.interpretation == :b_w
    scale = [ MAX_SIDE.to_f / [ image.width, image.height ].max, 1.0 ].min
    image = image.resize(scale) if scale < 1.0

    data = image.webpsave_buffer(Q: QUALITY, keep: 0, smart_subsample: true, effort: 4)
    Result.new(io: StringIO.new(data), filename: "status.webp", content_type: "image/webp",
               width: image.width, height: image.height, placeholder: placeholder(image), byte_size: data.bytesize)
  rescue Vips::Error => e
    Rails.logger.info("[StatusImage] unreadable upload: #{e.message.to_s.first(200)}")
    raise Invalid, "That file isn't a photo we can use"
  end

  # A ~24px WebP as a data: URI, blurred by the browser while the photo loads.
  def placeholder(image)
    tiny = image.thumbnail_image(PLACEHOLDER_SIDE, height: PLACEHOLDER_SIDE, size: :both)
    tiny = tiny.flatten(background: [ 0, 0, 0 ]) if tiny.has_alpha?
    "data:image/webp;base64,#{Base64.strict_encode64(tiny.webpsave_buffer(Q: 40, keep: 0))}"
  rescue Vips::Error
    nil
  end
end
