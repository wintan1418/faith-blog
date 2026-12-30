# frozen_string_literal: true

# Where browsers send Content Security Policy violations (the policy is in
# report-only mode, see config/initializers/content_security_policy.rb). Each
# report becomes one "[CSP]" log line; nothing is stored. Reading these is how
# we know the policy is safe to enforce.
#
# Takes the classic report-uri body ({"csp-report": {...}}) and the newer
# Reporting API list ([{"type": "csp-violation", "body": {...}}]).
class CspReportsController < ActionController::API
  MAX_BODY = 16.kilobytes
  MAX_REPORTS = 10
  FIELDS = {
    "document-uri" => "documentURL", "violated-directive" => "effectiveDirective",
    "blocked-uri" => "blockedURL", "source-file" => "sourceFile", "line-number" => "lineNumber",
    "disposition" => "disposition"
  }.freeze

  rate_limit to: 60, within: 1.minute, by: -> { request.remote_ip }, store: RateLimitStore.store,
             with: -> { head :too_many_requests }, name: "csp-reports"

  def create
    body = request.body.read(MAX_BODY + 1).to_s
    return head(:content_too_large) if body.bytesize > MAX_BODY

    reports(body).first(MAX_REPORTS).each { |report| log(report) }
    head :no_content
  end

  private

  def reports(body)
    data = JSON.parse(body)
    case data
    when Hash then [ data["csp-report"] ].compact
    when Array then data.filter_map { |entry| entry["body"] if entry.is_a?(Hash) && entry["type"] == "csp-violation" }
    else []
    end.select { |report| report.is_a?(Hash) }
  rescue JSON::ParserError
    []
  end

  def log(report)
    parts = FIELDS.map do |classic, modern|
      value = report[classic] || report[modern]
      "#{classic}=#{value.to_s.split("?").first.truncate(200).inspect}" if value.present?
    end
    Rails.logger.warn("[CSP] #{parts.compact.join(" ")}")
  end
end
