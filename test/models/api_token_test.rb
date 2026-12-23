# frozen_string_literal: true

require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @user = create_member("tok_owner")
  end

  test "issue! returns the plain token once and stores only its digest" do
    token = ApiToken.issue!(user: @user, name: "GoHighLevel")

    assert token.plain_token.start_with?("brk_")
    assert_equal ApiToken.digest(token.plain_token), token.token_digest
    assert_equal token.plain_token.last(4), token.token_hint
    assert_not_includes ApiToken.find(token.id).attributes.values.map(&:to_s), token.plain_token
    assert_nil ApiToken.find(token.id).plain_token
    assert_equal "posts:write posts:read", token.scopes
  end

  test "authenticate finds a live token and refuses revoked, unknown and malformed ones" do
    token = ApiToken.issue!(user: @user, name: "Zapier")

    assert_equal token, ApiToken.authenticate(token.plain_token)
    assert_equal token, ApiToken.authenticate("  #{token.plain_token} ")
    assert_nil ApiToken.authenticate("brk_#{'x' * 40}")
    assert_nil ApiToken.authenticate(token.token_digest)
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate(nil)

    token.revoke!
    assert token.revoked?
    assert_nil ApiToken.authenticate(token.plain_token)
  end

  test "a token stops working when its owner's account isn't active" do
    token = ApiToken.issue!(user: @user, name: "Make")
    @user.update_column(:active, false)

    assert_nil ApiToken.authenticate(token.plain_token)
  end

  test "needs a name" do
    assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: @user, name: " ") }
  end

  test "can only be tied to a page the member helps run" do
    page = Page.create!(name: "Tok Page", handle: "tokpage", category: "church", created_by: @user)
    stranger = create_member("tok_stranger")

    assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: stranger, name: "Nope", page: page) }

    page.memberships.create!(user: @user, role: :owner, status: :active)
    assert_equal page, ApiToken.issue!(user: @user.reload, name: "As page", page: page).page
  end

  test "a member can have at most ten live tokens" do
    ApiToken::MAX_PER_USER.times { |i| ApiToken.issue!(user: @user, name: "Tool #{i}") }
    error = assert_raises(ActiveRecord::RecordInvalid) { ApiToken.issue!(user: @user, name: "One more") }
    assert_match(/up to 10 tokens/, error.message)

    @user.api_tokens.first.revoke!
    assert ApiToken.issue!(user: @user, name: "Now it fits")
  end

  test "touch_used! records use at most once a minute" do
    token = ApiToken.issue!(user: @user, name: "Script")
    token.touch_used!
    first = token.reload.last_used_at
    assert first

    travel 30.seconds do
      token.touch_used!
      assert_equal first.to_i, token.reload.last_used_at.to_i
    end
    travel 2.minutes do
      token.touch_used!
      assert_operator token.reload.last_used_at, :>, first
    end
  end

  test "deleting the member deletes their tokens" do
    token = ApiToken.issue!(user: @user, name: "Gone")
    @user.destroy
    assert_not ApiToken.exists?(token.id)
  end
end
