# frozen_string_literal: true

require "test_helper"
require "aws-sdk-s3"

class VariantUploadRetryTest < ActiveSupport::TestCase
  setup do
    @blob = ActiveStorage::Blob.create_and_upload!(io: file_fixture("status-photo.jpg").open, filename: "photo.jpg",
                                                   content_type: "image/jpeg")
    @r2_blip = Aws::S3::Errors::InternalError.new(nil, "We encountered an internal error. Please try again.")
  end

  test "a storage blip while saving a resized copy is retried, and the copy is really there" do
    calls = 0
    blip = @r2_blip
    original = ActiveStorage::Blob.instance_method(:upload_without_unfurling)
    ActiveStorage::Blob.define_method(:upload_without_unfurling) do |io|
      calls += 1
      raise blip if calls == 1
      original.bind_call(self, io)
    end

    variant = @blob.variant(resize_to_limit: [ 100, 100 ]).processed

    assert_equal 2, calls
    assert_equal 1, @blob.variant_records.count
    assert variant.image.blob.service.exist?(variant.image.blob.key), "the resized file is stored"
  ensure
    ActiveStorage::Blob.define_method(:upload_without_unfurling, original)
  end

  test "when storage keeps failing, no half-made record is left to 404 forever" do
    blip = @r2_blip
    original = ActiveStorage::Blob.instance_method(:upload_without_unfurling)
    ActiveStorage::Blob.define_method(:upload_without_unfurling) { |_io| raise blip }

    assert_raises(Aws::S3::Errors::InternalError) { @blob.variant(resize_to_limit: [ 100, 100 ]).processed }
    assert_equal 0, @blob.variant_records.count
  ensure
    ActiveStorage::Blob.define_method(:upload_without_unfurling, original)
  end
end
