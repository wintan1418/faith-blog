# frozen_string_literal: true

require "test_helper"

# bin/build-css joins the files in config/css_bundles.json, in order, into one
# stylesheet per layout. A misspelt or deleted name would break the build.
class CssBundlesTest < ActiveSupport::TestCase
  BUNDLES = JSON.parse(Rails.root.join("config/css_bundles.json").read).reject { |name, _| name.start_with?("_") }

  test "every file in a bundle exists, once" do
    BUNDLES.each do |bundle, files|
      assert_equal files.uniq, files, "#{bundle} lists a file twice"
      files.each do |name|
        path = name == "application" ? "app/assets/stylesheets/application.tailwind.css" : "app/assets/stylesheets/#{name}.css"
        assert Rails.root.join(path).exist?, "#{bundle} lists #{name}, but #{path} is missing"
      end
    end
  end

  test "each layout links its bundle and nothing else" do
    { "application" => "app_bundle", "admin" => "admin_bundle" }.each do |layout, bundle|
      source = Rails.root.join("app/views/layouts/#{layout}.html.erb").read
      tags = source.scan(/stylesheet_link_tag\s+(.+?)%>/m).flatten
      assert_equal 1, tags.size, "#{layout} layout links one stylesheet tag"
      assert_match(/\A"#{bundle}",/, tags.first.strip)
    end
  end
end
