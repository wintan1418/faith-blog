# frozen_string_literal: true

# The link-preview image (og:image, 1200x630 JPEG) for a breath with a photo.
# The whole photo sits in the middle on a blurred, darkened copy of itself, so
# a tall flyer isn't cropped to a strip, the way WhatsApp and X frame a
# portrait.
#
# Served from /og/posts/<slug>.jpg like PostOgCard, never from /rails/, which
# robots.txt closes to crawlers: X won't load a preview image that robots.txt
# blocks, and showed a broken-camera card instead.
class PostOgPhoto
  WIDTH = 1200
  HEIGHT = 630

  def initialize(post)
    @post = post
  end

  def blob
    @blob ||= @post.images.first&.blob
  end

  # Changes when the first photo changes, so crawlers fetch a fresh image.
  def version
    "p#{blob.checksum.to_s.delete('^A-Za-z0-9').first(10)}"
  end

  def jpeg
    photo = Vips::Image.new_from_buffer(blob.download, "").autorot
    photo = photo.flatten(background: [ 255, 255, 255 ]) if photo.has_alpha?
    photo = photo.colourspace(:srgb) unless photo.interpretation == :srgb

    backdrop = cover(photo).gaussblur(28).linear(0.55, 0)
    front = photo.resize([ WIDTH.to_f / photo.width, HEIGHT.to_f / photo.height ].min)
    left = (WIDTH - front.width) / 2
    top = (HEIGHT - front.height) / 2
    backdrop.insert(front, left, top).crop(0, 0, WIDTH, HEIGHT).cast(:uchar)
            .jpegsave_buffer(Q: 85, strip: true, interlace: true)
  end

  private

  def cover(photo)
    scaled = photo.resize([ WIDTH.to_f / photo.width, HEIGHT.to_f / photo.height ].max)
    scaled.crop((scaled.width - WIDTH) / 2, (scaled.height - HEIGHT) / 2, WIDTH, HEIGHT)
  end
end
