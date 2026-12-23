# frozen_string_literal: true

# Brethren Card stats: how many people opened the card, saved the contact
# (the vCard) and scanned its QR code. Each person counts once a day per kind;
# the owner and bots never count.
module CardStats
  module_function

  def record!(owner:, kind:, viewer: nil, guest_key: nil, today: Date.current)
    return if owner.nil?
    return if viewer && viewer.id == owner.id
    return if viewer.nil? && guest_key.blank?

    attrs = { owner: owner, kind: kind, happened_on: today }
    if viewer
      attrs[:viewer] = viewer
    else
      attrs[:guest_key] = Digest::SHA256.hexdigest(guest_key.to_s)[0, 40]
    end
    CardEvent.create!(attrs)
  rescue ActiveRecord::RecordNotUnique
    nil # already counted today
  end

  # { view: 12, save: 3, scan: 5 } over the last `days` days.
  def totals(owner, days: 30, today: Date.current)
    counts = CardEvent.where(owner: owner, happened_on: (today - (days - 1))..today).group(:kind).count
    CardEvent.kinds.keys.to_h { |k| [ k.to_sym, counts[k].to_i ] }
  end
end
