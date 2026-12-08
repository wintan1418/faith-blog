# frozen_string_literal: true

require "test_helper"

class StatusImageTest < ActiveSupport::TestCase
  FIXTURE = Rails.root.join("test/fixtures/files/status-photo.jpg")

  test "re-encodes as WebP with every bit of metadata (GPS included) removed" do
    original = Vips::Image.new_from_file(FIXTURE.to_s)
    assert original.get_fields.any? { |f| f.include?("GPS") }, "fixture should carry GPS"

    result = StatusImage.process(FIXTURE.to_s)
    data = result.io.read
    out = Vips::Image.new_from_buffer(data, "")
    assert_equal "image/webp", result.content_type
    assert_empty out.get_fields.grep(/exif|xmp|iptc|GPS/i)
    assert_equal [ 800, 600 ], [ result.width, result.height ]
    assert_operator result.byte_size, :<, File.size(FIXTURE)
    assert_match(%r{\Adata:image/webp;base64,}, result.placeholder)
    assert_operator result.placeholder.bytesize, :<, 1_000
  end

  test "scales big photos down to 1440 on the longest side" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "big.jpg")
      Vips::Image.black(3000, 2000).add(120).cast(:uchar).bandjoin([ Vips::Image.black(3000, 2000).add(60).cast(:uchar), Vips::Image.black(3000, 2000).add(30).cast(:uchar) ]).jpegsave(path)
      result = StatusImage.process(path)
      assert_equal [ 1440, 960 ], [ result.width, result.height ]
    end
  end

  test "refuses files that aren't photos" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "fake.jpg")
      File.write(path, "<html>not a photo</html>")
      assert_raises(StatusImage::Invalid) { StatusImage.process(path) }
    end
  end
end
