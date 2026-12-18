# frozen_string_literal: true

module ReelsHelper
  # "12", "1.2K", "3.4M": the short count shown on reels.
  def reel_count(number)
    number_to_human(number.to_i, format: "%n%u", precision: 2, significant: true,
                                 units: { thousand: "K", million: "M", billion: "B" })
  end
end
