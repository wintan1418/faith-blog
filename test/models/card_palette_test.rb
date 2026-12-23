# frozen_string_literal: true

require "test_helper"

# Every Brethren Card palette keeps every text role readable, and the CSS
# carries exactly the colours CardPalette worked out.
class CardPaletteTest < ActiveSupport::TestCase
  CSS = Rails.root.join("app/assets/stylesheets/card_v2.css").read

  test "every text role passes 4.5:1 on the spot it sits on" do
    CardPalette::ALL.each do |palette|
      t = palette.tokens
      { k: :paper, km: :paper, l: :deep, lm: :deep, lbl: :c3 }.each do |role, ground|
        ratio = CardPalette.contrast(t[role], t[ground])
        assert_operator ratio, :>=, 4.5, "#{palette.name}: #{role} #{t[role]} on #{ground} #{t[ground]} is #{ratio.round(2)}:1"
      end
    end
  end

  test "the stylesheet has every palette with the same colours" do
    CardPalette::ALL.each do |palette|
      block = CSS[/^\.bc--#{palette.id} \{(.*?)\}/m, 1]
      assert block, "card_v2.css has no .bc--#{palette.id}"
      palette.tokens.each do |key, value|
        assert_includes block, "--#{key}: #{value};", "#{palette.id}: --#{key} should be #{value}"
      end
    end
  end

  test "old card colours map to a palette, and unknown ones fall back to the default" do
    CardPalette::LEGACY.each_value { |id| assert_includes CardPalette::IDS, id }
    assert_equal CardPalette::DEFAULT, CardPalette.find("neon").id
    assert_equal 11, CardPalette::ALL.size
  end
end
