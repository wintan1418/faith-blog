# frozen_string_literal: true

require "test_helper"

# In the iPhone and Android apps a tap on a plain link becomes a Hotwire
# Native page visit. When the answer is a picture or a file and not a page,
# the screen fails to load (the Brethren Card picture, 25 Dec 2026, which the
# server answered 200 every time, so no error alert fired). Every link on our
# pages to a picture or file must carry a data-action that handles it in the
# apps.
class NativeFileLinksTest < ActionDispatch::IntegrationTest
  APP = { "User-Agent" => "Brethreign/1.0.27; NativeShare; NativeDownloads; Hotwire Native Android; Turbo Native Android; " \
                          "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/133.0.0.0 Mobile Safari/537.36" }.freeze
  FILE = /\.(png|jpe?g|webp|gif|pdf|vcf|zip|mp4)(\?|\z)/i

  setup do
    release = Announcement.maximum(:id).to_i
    @ada = create_member("nfl_ada", welcomed_at: Time.current, seen_release_id: release)
    @ben = create_member("nfl_ben", welcomed_at: Time.current, seen_release_id: release)
  end

  test "file and picture links on the card and profile pages are handled in the apps" do
    [ @ada, @ben ].each do |viewer|
      sign_in viewer
      [ card_path(@ada.username), user_path(@ada.username) ].each do |path|
        get path, headers: APP
        assert_response :success
        bare = css_select("a[href]").select do |a|
          href = a["href"]
          own = href.start_with?("/") || href.start_with?("http://www.example.com")
          own && href.match?(FILE) && !href.include?("/rails/active_storage/") && a["data-action"].blank?
        end
        assert_empty bare.map { |a| a["href"] }, "#{path} as #{viewer.username}: links the apps would open as a broken page"
      end
      sign_out viewer
    end
  end
end
