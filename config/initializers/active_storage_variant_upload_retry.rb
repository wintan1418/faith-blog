# frozen_string_literal: true

# Resized copies (variants) are recorded in the database before their file
# reaches storage. If R2 answers that upload with a blip (InternalError, 21 Dec
# 2026), the record stays behind with no file, and the picture is a 404 for
# everyone from then on. Here a failed upload removes its half-made record and
# tries again; after the last try it still cleans up, so the next view remakes it.
module VariantUploadRetry
  ATTEMPTS = 3

  # Looked up each time: aws-sdk-s3 loads only once the R2 service is first used.
  def self.storage_errors
    [
      ("Aws::S3::Errors::ServiceError".safe_constantize),
      ("Seahorse::Client::NetworkingError".safe_constantize),
      Errno::ECONNRESET, Net::ReadTimeout, Net::OpenTimeout
    ].compact
  end

  private

  def create_or_find_record(image:)
    attempts = 0
    begin
      attempts += 1
      super
    rescue *VariantUploadRetry.storage_errors => error
      blob.variant_records.where(variation_digest: variation.digest).destroy_all
      @record = nil
      Rails.logger.warn("[ActiveStorage] variant upload for blob #{blob.id} failed (#{error.class}), try #{attempts} of #{ATTEMPTS}")
      raise if attempts >= ATTEMPTS

      image[:io].rewind if image[:io].respond_to?(:rewind)
      sleep(0.25 * attempts)
      retry
    end
  end
end

Rails.application.config.to_prepare do
  ActiveStorage::VariantWithRecord.prepend(VariantUploadRetry) unless ActiveStorage::VariantWithRecord < VariantUploadRetry
end
