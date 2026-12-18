# frozen_string_literal: true

# Uploaded images, resized and compressed instead of sending the full original.
# Images still on Cloudinary are resized by its CDN; everything else (Cloudflare
# R2) gets an Active Storage WebP variant made once by vips on our server.
module ImagesHelper
  # Profile photo cropped square around the face. `px` is the pixel size to fetch;
  # use about twice the displayed size so it stays sharp on phone screens.
  def avatar_src(profile, px = 96)
    resized_image_src(profile.avatar, width: px, height: px, crop: "fill", gravity: "face")
  end

  # True for a picture that is clearly taller than it is wide (a flyer, a
  # phone photo), so it can be given a tall frame and not be cut in half.
  # Unknown sizes count as not tall.
  def tall_image?(attachment)
    meta = (attachment.try(:blob) || attachment).try(:metadata) || {}
    width, height = meta["width"].to_i, meta["height"].to_i
    width.positive? && height >= width * 1.15
  end

  # True for a strip at least twice as tall as it is wide (a Brethreign Toons
  # episode drawn one panel under another). Read top to bottom, it is shown
  # whole on its post and as a teaser of its top in the feed.
  def strip_image?(attachment)
    meta = (attachment.try(:blob) || attachment).try(:metadata) || {}
    width, height = meta["width"].to_i, meta["height"].to_i
    width.positive? && height >= width * 2
  end

  # A post or message photo, no wider than `width` (never upscaled).
  def photo_src(attachment, width: 1080)
    resized_image_src(attachment, width: width, crop: "limit")
  end

  def resized_image_src(attachment, width:, crop:, height: nil, gravity: nil)
    blob = attachment.try(:blob) || attachment
    return attachment unless blob.is_a?(ActiveStorage::Blob) && blob.image?
    return resized_variant(attachment, width: width, height: height, crop: crop) unless cloudinary_service?(blob.service)

    blob.service.url(
      blob.key, filename: blob.filename, content_type: blob.content_type,
      transformation: [ { width: width, height: height, crop: crop, gravity: gravity,
                          quality: "auto", fetch_format: "auto" }.compact ]
    )
  rescue StandardError => e
    Rails.logger.warn("[images] falling back to original: #{e.class}: #{e.message}")
    attachment
  end

  private

  # "fill" crops to exactly width x height around the most interesting part of
  # the picture (a face, usually); anything else only shrinks to the width.
  def resized_variant(attachment, width:, height:, crop:)
    return attachment unless attachment.respond_to?(:variant) && attachment.variable?

    if crop == "fill" && height
      attachment.variant(resize_to_fill: [ width, height, { crop: :attention } ], format: :webp, saver: { quality: 80 })
    else
      attachment.variant(resize_to_limit: [ width, nil ], format: :webp, saver: { quality: 80 })
    end
  end

  def cloudinary_service?(service)
    service.class.name == "ActiveStorage::Service::CloudinaryService"
  end
end
