# frozen_string_literal: true

# Brings a WhatsApp group's history into a community from the text file
# WhatsApp makes with "Export chat" (without media). Each message keeps the
# name of whoever wrote it and its date. Phone numbers that stand in for a
# name are masked, so nobody's number is carried across. Messages go into
# one channel, without alerting anyone.
#
# Reads both of WhatsApp's layouts:
#   [12/01/2024, 14:23:45] Ada: Good morning     (iPhone)
#   12/01/2024, 14:23 - Ada: Good morning        (Android)
class Community::WhatsappImport
  MAX_BYTES = 8.megabytes
  MAX_MESSAGES = 5_000
  CHANNEL_NAME = "WhatsApp history"

  LINE = %r{\A\u200e?\[?(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4}),?\s+(\d{1,2})[:.](\d{2})(?:[:.](\d{2}))?\s*([AaPp])?\.?\s?[Mm]?\.?\]?\s*(?:-\s)?(.*)\z}m
  SKIP = /<Media omitted>|\A\u200e?(image|video|audio|sticker|GIF|document) omitted|This message was deleted|You deleted this message|\A\u200e?<attached:/i
  PHONE = /\A\+?[\d\s().\-\u00a0\u202a\u202c]{7,}\z/

  Message = Struct.new(:name, :at, :body)
  Result = Struct.new(:count, :people, :channel, :error, keyword_init: true)

  def initialize(community, by:)
    @community = community
    @by = by
  end

  def call(upload)
    return Result.new(error: "Choose the .txt file WhatsApp exported.") unless upload.respond_to?(:read)
    return Result.new(error: "That file is too large. Export the chat without media and try again.") if upload.size > MAX_BYTES

    messages = parse(upload.read.force_encoding("UTF-8").scrub(""))
    return Result.new(error: "No messages found. Use the .txt file from WhatsApp's “Export chat”, without media.") if messages.empty?

    messages = messages.last(MAX_MESSAGES)
    channel = @community.channels.find_by(name: CHANNEL_NAME) || @community.channels.create!(name: CHANNEL_NAME, posting: :leaders, position: 99)
    now = Time.current
    messages.each_slice(500) do |slice|
      CommunityBreath.insert_all(slice.map do |m|
        { community_id: @community.id, user_id: @by.id, channel_id: channel.id, body: m.body, imported_name: m.name, created_at: m.at, updated_at: now }
      end)
    end
    Result.new(count: messages.size, people: messages.map(&:name).uniq.size, channel: channel)
  end

  def parse(text)
    rows = text.lines.map { |line| line.delete("\r").chomp }
    day_first = day_first?(rows)
    messages = []
    rows.each do |row|
      match = LINE.match(row)
      if match && (message = build(match, day_first))
        messages << message
      elsif match.nil? && messages.any? && row.present?
        messages.last.body = "#{messages.last.body}\n#{row}".first(2_000) # a message that runs over several lines
      end
    end
    messages.reject { |m| m.body.blank? || m.body.match?(SKIP) }
  end

  private

  # 13/01 can only be day first; 01/13 can only be month first. Most of the
  # world writes the day first, so that is the answer when nothing says.
  def day_first?(rows)
    rows.first(2_000).each do |row|
      match = LINE.match(row) or next
      return true if match[1].to_i > 12
      return false if match[2].to_i > 12
    end
    true
  end

  def build(match, day_first)
    name, body = match[8].to_s.split(": ", 2)
    return if body.nil? || name.blank? || name.length > 60 # a system line ("Ada added Tunde") has no "name: words"

    day, month = day_first ? [ match[1], match[2] ] : [ match[2], match[1] ]
    year = match[3].to_i
    year += 2000 if year < 100
    hour = match[4].to_i
    hour = (hour % 12) + (match[7].to_s.downcase == "p" ? 12 : 0) if match[7]
    at = Time.utc(year, month.to_i, day.to_i, hour, match[5].to_i, match[6].to_i)
    return if at > 1.day.from_now

    Message.new(clean_name(name), at, body.strip.first(2_000))
  rescue ArgumentError
    nil
  end

  # A contact that was never saved shows as a phone number. Keep the last
  # two digits so people can be told apart, and nothing more.
  def clean_name(name)
    name = name.delete("\u200e\u202a\u202c~").strip
    return name.first(40) unless name.match?(PHONE)

    "Member ••#{name.gsub(/\D/, '').last(2)}"
  end
end
