# frozen_string_literal: true

require "test_helper"
require "minitest/mock"
require "active_storage/service/cloudinary_service"

class ImagesHelperTest < ActionView::TestCase
  PNG = Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")

  def blob
    @blob ||= ActiveStorage::Blob.create_and_upload!(io: StringIO.new(PNG), filename: "face.png", content_type: "image/png")
  end

  test "Cloudinary images get a resized, auto-compressed CDN link" do
    cloudinary = ActiveStorage::Service::CloudinaryService.new(cloud_name: "demo", secure: true)
    blob.stub(:service, cloudinary) do
      url = resized_image_src(blob, width: 96, height: 96, crop: "fill", gravity: "face")
      assert_match %r{\Ahttps://res\.cloudinary\.com/demo/image/upload/}, url
      assert_includes url, "w_96"
      assert_includes url, "h_96"
      assert_includes url, "c_fill"
      assert_includes url, "f_auto"
      assert_includes url, "q_auto"
    end
  end

  test "images stored elsewhere (Cloudflare R2) get a WebP variant made on our server" do
    avatar = resized_image_src(blob, width: 96, height: 96, crop: "fill", gravity: "face")
    assert_respond_to avatar, :variation
    assert_equal [ 96, 96, { crop: :attention } ], avatar.variation.transformations[:resize_to_fill]
    assert_equal :webp, avatar.variation.transformations[:format]

    photo = photo_src(blob, width: 1080)
    assert_equal [ 1080, nil ], photo.variation.transformations[:resize_to_limit]
  end

  test "files that can't be resized fall back to the original" do
    pdf = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("%PDF-1.4"), filename: "a.pdf", content_type: "application/pdf")
    assert_same pdf, resized_image_src(pdf, width: 96, crop: "fill")
  end

  test "a comic strip is told apart from a tall flyer" do
    sized = ->(w, h) { blob.tap { |b| b.metadata = { "width" => w, "height" => h } } }
    assert strip_image?(sized.(1080, 4070)), "a toon drawn panel under panel"
    assert_not strip_image?(sized.(1080, 1350)), "a 4:5 poster is tall, not a strip"
    assert tall_image?(sized.(1080, 1350))
    assert_not strip_image?(sized.(0, 0)), "unknown sizes are not strips"
  end
end
