require "test_helper"

class NativeMenuTest < ActionDispatch::IntegrationTest
  APP_AGENT = "Mozilla/5.0 (iPhone) Hotwire Native iOS; Turbo Native iOS"

  setup { @user = create_member("drawer_member") }

  test "inside the apps a signed-in page carries the side menu" do
    sign_in @user
    get bookmarks_path, headers: { "User-Agent" => APP_AGENT }
    assert_response :success
    menu = JSON.parse(css_select("script#native-menu").first.children.to_s)

    assert_equal "@#{@user.username}", menu["user"]["handle"]
    assert_equal %w[Connections Followers], menu["user"]["stats"].map { |s| s["label"] }
    rows = menu["sections"].flatten
    assert rows.all? { |r| r["title"].present? && r["icon"].present? && r["d"].present? }, "every row needs a title and an icon"
    assert rows.all? { |r| r["path"].to_s.start_with?("/") || r["action"].present? }
    assert_includes rows.map { |r| r["title"] }, "Bookmarks"
    assert_equal "/remote-work", rows.find { |r| r["title"] == "Remote AI work" }["path"]
    assert_equal "bible", rows.find { |r| r["title"] == "Open Bible" }["action"]
    assert_equal "/developers", rows.find { |r| r["title"] == "Posting API" }["path"]
  end

  test "the website itself and signed-out app pages do not carry it" do
    sign_in @user
    get bookmarks_path
    assert_select "script#native-menu", count: 0

    sign_out @user
    get root_path, headers: { "User-Agent" => APP_AGENT }
    assert_select "script#native-menu", count: 0
  end

  test "only admins get the admin row" do
    sign_in @user
    get bookmarks_path, headers: { "User-Agent" => APP_AGENT }
    titles = JSON.parse(css_select("script#native-menu").first.children.to_s)["sections"].flatten.map { |r| r["title"] }
    assert_not_includes titles, "Admin Dashboard"
  end
end
