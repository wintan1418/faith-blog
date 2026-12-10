# frozen_string_literal: true

require "test_helper"

# Comments (comments.css) and Communities (evergreen_communities.css) both use
# the "cm-" prefix, and a few class names exist on both sides. When the
# Communities rules for those names were unscoped, every comment on the site
# wore Community page styling (a dark banner over the name, a boxed reply, a
# reply form wider than its card on phones). Each such rule must leave comments alone.
class CommentCssCollisionTest < ActiveSupport::TestCase
  COMMUNITIES = Rails.root.join("app/assets/stylesheets/evergreen_communities.css").read.gsub(%r{/\*.*?\*/}m, "")
  COMMENTS = Rails.root.join("app/assets/stylesheets/comments.css").read
  SCOPE = ":not(.cm--root *, .cm--reply *)"

  # The text right after each match of `pattern`.
  def following(pattern)
    out = []
    COMMUNITIES.scan(pattern) { out << Regexp.last_match.post_match }
    out
  end

  def class_names(css) = css.scan(/\.(cm(?:-[a-zA-Z0-9_]+)*)(?![\w-])/).flatten.uniq

  test "every class name shared with comments is scoped away from comments" do
    shared = (class_names(COMMUNITIES) & class_names(COMMENTS)) - [ "cm" ]
    assert_includes shared, "cm-head", "the shared names this test guards are gone; update it"

    shared.each do |name|
      following(/\.#{Regexp.escape(name)}(?![\w-])/).each do |rest|
        assert rest.start_with?(SCOPE), ".#{name} in evergreen_communities.css must be followed by #{SCOPE} (found .#{name}#{rest[0, 30]})"
      end
    end
  end

  test "the community page wrapper never matches a comment" do
    following(/(?:^|[\s,}])\.cm(?![\w-])/).each do |rest|
      assert rest.start_with?(":not(.cm--root, .cm--reply, .cm--held)"), "bare .cm#{rest[0, 30]} would restyle every comment"
    end
  end
end
