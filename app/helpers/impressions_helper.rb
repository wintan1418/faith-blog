# frozen_string_literal: true

module ImpressionsHelper
  # X-style compact count: 999, 1.2K, 34K, 3.4M.
  def compact_count(number)
    n = number.to_i
    return n.to_s if n < 1000

    value, suffix = n >= 1_000_000 ? [ n / 1_000_000.0, "M" ] : [ n / 1000.0, "K" ]
    text = value >= 100 ? value.floor.to_s : format("%.1f", (value * 10).floor / 10.0).sub(/\.0\z/, "")
    "#{text}#{suffix}"
  end
end
