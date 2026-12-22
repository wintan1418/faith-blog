# frozen_string_literal: true

require "test_helper"

# config/initializers/broadcast_host.rb only runs in production, where a mistake
# stops the app booting (it did once). Run it as production would.
class BroadcastHostTest < ActiveSupport::TestCase
  test "in production, live updates draw full URLs on the real site" do
    before = Rails.application.routes.default_url_options.dup
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      load Rails.root.join("config/initializers/broadcast_host.rb")
    end
    assert_equal({ host: "brethreign.com", protocol: "https" }, Rails.application.routes.default_url_options.slice(:host, :protocol))

    user = create_member("bh_photo")
    user.profile.avatar.attach(io: File.open(Rails.root.join("public/icon.png")), filename: "a.png", content_type: "image/png")
    html = ApplicationController.render(partial: "conversations/avatar", locals: { user: user, size: "h-7 w-7", online: false })
    assert_match %r{src="https://brethreign\.com/}, html
  ensure
    Rails.application.routes.default_url_options = before
  end
end
