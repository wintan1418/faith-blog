# frozen_string_literal: true

namespace :storage do
  # Copies every upload still stored on Cloudinary to Cloudflare R2 under the
  # same key, then points its blob at R2. Safe to stop and run again: blobs
  # already moved are skipped. Cloudinary itself is left untouched.
  #
  #   bin/rails storage:copy_to_r2            # everything
  #   LIMIT=20 bin/rails storage:copy_to_r2   # a trial batch
  desc "Copy uploads from Cloudinary to Cloudflare R2"
  task copy_to_r2: :environment do
    r2 = ActiveStorage::Blob.services.fetch(:r2)
    blobs = ActiveStorage::Blob.where(service_name: "cloudinary").order(:id)
    blobs = blobs.limit(ENV["LIMIT"].to_i) if ENV["LIMIT"].present?
    moved = failed = 0

    blobs.find_each do |blob|
      unless r2.exist?(blob.key)
        data = blob.service.download(blob.key)
        r2.upload(blob.key, StringIO.new(data), checksum: blob.checksum, content_type: blob.content_type,
                  filename: blob.filename, disposition: :inline)
      end
      blob.update_columns(service_name: "r2")
      moved += 1
      puts "#{moved} moved" if (moved % 100).zero?
    rescue StandardError => e
      failed += 1
      puts "blob #{blob.id} (#{blob.key}) failed: #{e.class}: #{e.message}"
    end

    puts "Done: #{moved} moved, #{failed} failed, #{ActiveStorage::Blob.where(service_name: 'cloudinary').count} still on Cloudinary"
  end
end
