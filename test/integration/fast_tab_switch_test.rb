# frozen_string_literal: true

require "test_helper"

# Switching tabs on a phone took seconds on the Feed (Dec 2026). Two server-side
# parts of the fix: Turbo draws only the fresh Feed (no stale copy first), and
# every page carries the composer unbuilt, in a <template>.
class FastTabSwitchTest < ActionDispatch::IntegrationTest
  setup { sign_in create_member("tab_switcher", welcomed_at: Time.current) }

  test "the feed asks Turbo not to draw its kept copy before the fresh one" do
    get feed_path
    assert_response :success
    assert_select "head meta[name='turbo-cache-control'][content='no-preview']"
  end

  test "the composer pop-up arrives as a template, with no editor built" do
    get rooms_path
    assert_response :success
    assert_select "dialog.fc-composer-dialog > .fc-composer-panel > template[data-composer-modal-target='template']"
    page = Nokogiri::HTML5(response.body)
    live = page.xpath("//dialog[contains(@class, 'fc-composer-dialog')]//trix-editor[not(ancestor::template)]")
    assert_empty live, "no live editor outside the template"
    assert_includes page.at_css("dialog.fc-composer-dialog template").inner_html, "trix-editor"
  end
end
