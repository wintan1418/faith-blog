# frozen_string_literal: true

require "test_helper"

# Reliability and ops: the Content Security Policy (report-only), its report
# endpoint, and the rate limits on starting chats and emailing community invites.
class OpsHealthTest < ActionDispatch::IntegrationTest
  setup do
    @me = create_member("ops_me", welcomed_at: Time.current, tour_completed_at: Time.current, onboarding_dismissed_at: Time.current)
  end

  # ── Content Security Policy ──

  test "pages send the policy in report-only mode with a script nonce" do
    get new_user_session_path
    assert_response :success
    assert_nil response.headers["Content-Security-Policy"], "not enforced yet"
    policy = response.headers["Content-Security-Policy-Report-Only"]
    assert policy.present?
    assert_match "report-uri /csp-reports", policy
    assert_match "object-src 'none'", policy
    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]
    assert nonce.present?, "script-src carries a nonce"

    # Every executable inline or bundled script on the page carries that nonce.
    scripts = css_select("script").reject { |s| s["type"].to_s.include?("json") }
    assert scripts.any?
    scripts.each { |s| assert_equal nonce, s["nonce"], "script without the nonce: #{s.to_html.first(120)}" }
    assert_select "meta[name=csp-nonce][content=?]", nonce
  end

  test "the signed-in layout's scripts carry the nonce too" do
    sign_in @me
    get root_path
    follow_redirect! while response.redirect?
    nonce = response.headers["Content-Security-Policy-Report-Only"][/'nonce-([^']+)'/, 1]
    css_select("script").reject { |s| s["type"].to_s.include?("json") }.each do |s|
      assert_equal nonce, s["nonce"], "script without the nonce: #{s.to_html.first(120)}"
    end
  end

  test "no view uses inline event handlers, which the policy would report" do
    offenders = Dir[Rails.root.join("app/views/**/*.erb")].select do |path|
      File.read(path).gsub(/<%#.*?%>/m, "").match?(/\son(click|change|focus|load|submit|input|error|blur)=/)
    end
    assert_empty offenders.map { |p| p.delete_prefix("#{Rails.root}/") }
  end

  test "violation reports are logged, not stored" do
    report = { "csp-report" => { "document-uri" => "https://brethreign.com/feed?token=secret", "violated-directive" => "script-src-elem",
                                 "blocked-uri" => "https://evil.example/x.js" } }
    logged = capture_log { post csp_reports_path, params: report.to_json, headers: { "CONTENT_TYPE" => "application/csp-report" } }
    assert_response :no_content
    assert_match "[CSP]", logged
    assert_match "evil.example", logged
    assert_no_match "secret", logged, "query strings are dropped"
  end

  test "Reporting API bodies are read and junk is ignored" do
    body = [ { "type" => "csp-violation", "body" => { "documentURL" => "https://brethreign.com/", "effectiveDirective" => "img-src",
                                                     "blockedURL" => "https://img.example/a.png" } } ]
    logged = capture_log { post csp_reports_path, params: body.to_json, headers: { "CONTENT_TYPE" => "application/reports+json" } }
    assert_response :no_content
    assert_match "img.example", logged

    post csp_reports_path, params: "not json", headers: { "CONTENT_TYPE" => "application/csp-report" }
    assert_response :no_content
    post csp_reports_path, params: "x" * 20_000, headers: { "CONTENT_TYPE" => "application/csp-report" }
    assert_response :content_too_large
  end

  test "the report endpoint is rate limited per address" do
    60.times { post csp_reports_path, params: "{}", headers: { "CONTENT_TYPE" => "application/csp-report" } }
    post csp_reports_path, params: "{}", headers: { "CONTENT_TYPE" => "application/csp-report" }
    assert_response :too_many_requests
  end

  # ── Rate limits ──

  test "starting new conversations is rate limited" do
    them = create_member("ops_them")
    ConnectionRequest.new(sender: @me, receiver: them, status: :accepted).save!(validate: false)
    sign_in @me
    20.times { post conversations_path, params: { recipient_id: them.id } }
    assert_response :redirect
    post conversations_path, params: { recipient_id: them.id }, as: :turbo_stream
    assert_response :too_many_requests
  end

  test "community email invites are rate limited" do
    sign_in @me
    post communities_path, params: { community: { name: "Ops Circle", kind: "founders" } }
    community = Community.find_by!(name: "Ops Circle")
    10.times { |i| post community_invites_path(community), params: { community_invite: { emails: "friend#{i}@example.com" } } }
    assert_no_enqueued_emails do
      post community_invites_path(community), params: { community_invite: { emails: "one-more@example.com" } }
    end
    assert_match "doing that a lot", flash[:alert]
  end

  private

  def capture_log
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io)
    Rails.logger.broadcast_to(logger)
    yield
    io.string
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end
end
