# frozen_string_literal: true

# Brings a Slack workspace's history into a community from the .zip Slack
# makes with "Export data" (Workspace settings → Import/Export). Each Slack
# channel lands in the community channel with the same name (#general goes
# to General; others are made if they don't exist yet, as private channels
# when they were private in Slack). Threads stay threads. Every message keeps
# the name of whoever wrote it and its date. Nobody is alerted.
#
# Direct messages in an export (dms.json / mpims.json) are left out: they
# were never shared with the whole team.
class Community::SlackImport
  MAX_ZIP_BYTES = 150.megabytes
  MAX_FILE_BYTES = 25.megabytes        # one day of one channel, uncompressed
  MAX_TOTAL_BYTES = 400.megabytes      # everything read from the zip
  MAX_MESSAGES = 30_000
  OVERFLOW_CHANNEL = "Slack history"   # used when the community is out of channels
  SKIP_SUBTYPES = %w[
    channel_join channel_leave channel_purpose channel_topic channel_name channel_archive channel_unarchive
    group_join group_leave group_purpose group_topic group_name group_archive group_unarchive
    bot_add bot_remove pinned_item unpinned_item tombstone reminder_add joiner_notification_for_inviter
    sh_room_created huddle_thread
  ].freeze
  # Slack writes emoji as :name: in exports. The common ones become the
  # emoji itself (a skin tone, written :name::skin-tone-3:, is dropped);
  # anything not in this list is left as Slack wrote it.
  EMOJI = {
    "pray" => "🙏",
    "raised_hands" => "🙌",
    "joy" => "😂",
    "tada" => "🎉",
    "grin" => "😁",
    "star-struck" => "🤩",
    "dancer" => "💃",
    "pleading_face" => "🥺",
    "palms_up_together" => "🤲",
    "relaxed" => "☺️",
    "fire" => "🔥",
    "flushed" => "😳",
    "smiling_face_with_tear" => "🥲",
    "heart" => "❤️",
    "point_down" => "👇",
    "green_heart" => "💚",
    "astonished" => "😲",
    "sleepy" => "😪",
    "smile" => "😄",
    "disappointed" => "😞",
    "face_holding_back_tears" => "🥹",
    "pensive" => "😔",
    "shaking_face" => "🫨",
    "smiling_face_with_3_hearts" => "🥰",
    "face_with_monocle" => "🧐",
    "face_with_raised_eyebrow" => "🤨",
    "thinking_face" => "🤔",
    "purple_heart" => "💜",
    "christmas_tree" => "🎄",
    "exploding_head" => "🤯",
    "point_right" => "👉",
    "cat" => "🐱",
    "heart_eyes" => "😍",
    "eyes" => "👀",
    "muscle" => "💪",
    "face_with_cowboy_hat" => "🤠",
    "cry" => "😢",
    "door" => "🚪",
    "iphone" => "📱",
    "confetti_ball" => "🎊",
    "nauseated_face" => "🤢",
    "+1" => "👍",
    "thumbsup" => "👍",
    "-1" => "👎",
    "thumbsdown" => "👎",
    "clap" => "👏",
    "ok_hand" => "👌",
    "wave" => "👋",
    "sob" => "😭",
    "rofl" => "🤣",
    "slightly_smiling_face" => "🙂",
    "wink" => "😉",
    "blush" => "😊",
    "sweat_smile" => "😅",
    "laughing" => "😆",
    "smiley" => "😃",
    "grinning" => "😀",
    "white_check_mark" => "✅",
    "heavy_check_mark" => "✔️",
    "x" => "❌",
    "warning" => "⚠️",
    "rocket" => "🚀",
    "100" => "💯",
    "sparkles" => "✨",
    "star" => "⭐",
    "bulb" => "💡",
    "memo" => "📝",
    "calendar" => "📅",
    "link" => "🔗",
    "point_up" => "☝️",
    "point_left" => "👈",
    "see_no_evil" => "🙈",
    "hugging_face" => "🤗",
    "partying_face" => "🥳",
    "smirk" => "😏",
    "neutral_face" => "😐",
    "expressionless" => "😑",
    "upside_down_face" => "🙃",
    "sunglasses" => "😎",
    "innocent" => "😇",
    "rolling_eyes" => "🙄",
    "handshake" => "🤝",
    "writing_hand" => "✍️",
    "computer" => "💻",
    "moneybag" => "💰",
    "dart" => "🎯",
    "blue_heart" => "💙",
    "yellow_heart" => "💛",
    "sparkling_heart" => "💖",
    "broken_heart" => "💔",
    "coffee" => "☕",
    "birthday" => "🎂",
    "gift" => "🎁",
    "trophy" => "🏆",
    "medal" => "🏅",
    "zap" => "⚡",
    "sun_with_face" => "🌞",
    "pushpin" => "📌",
    "hourglass_flowing_sand" => "⏳",
    "alarm_clock" => "⏰",
    "money_mouth_face" => "🤑",
    "nerd_face" => "🤓",
    "sleeping" => "😴",
    "scream" => "😱",
    "angry" => "😠",
    "rage" => "😡",
    "relieved" => "😌",
    "kissing_heart" => "😘",
    "sweat" => "😓",
    "worried" => "😟",
    "confused" => "😕",
    "open_mouth" => "😮",
    "hushed" => "😯",
    "zipper_mouth_face" => "🤐",
    "salute" => "🫡",
    "melting_face" => "🫠",
    "saluting_face" => "🫡",
    "heart_hands" => "🫶",
    "folded_hands" => "🙏",
    "pray_tone" => "🙏"
  }.freeze
  DAY_FILE = %r{\A([^/]+)/\d{4}-\d{2}-\d{2}\.json\z}

  Message = Struct.new(:folder, :ts, :thread_ts, :name, :body, keyword_init: true) do
    def at = Time.at(ts.to_r).utc
    def reply? = thread_ts.present? && thread_ts != ts
  end
  Result = Struct.new(:count, :replies, :people, :channels, :channel, :error, keyword_init: true)
  class Invalid < StandardError; end

  def self.slack_export?(upload)
    return false unless upload.respond_to?(:path) && upload.path && File.exist?(upload.path)

    Zip::File.open(upload.path) { |zip| zip.find_entry("channels.json").present? }
  rescue Zip::Error, ArgumentError
    false
  end

  def initialize(community, by:)
    @community = community
    @by = by
    @read_bytes = 0
  end

  def call(upload)
    return Result.new(error: "Choose the .zip file Slack exported.") unless upload.respond_to?(:path) && upload.path
    return Result.new(error: "That file is too large to bring across here (the limit is 150 MB).") if upload.size > MAX_ZIP_BYTES

    messages, folders = read(upload.path)
    return Result.new(error: "No messages found in that Slack export.") if messages.empty?

    save(messages.sort_by(&:ts).last(MAX_MESSAGES), folders)
  rescue Zip::Error
    Result.new(error: "That doesn't look like a Slack export. Choose the .zip Slack emailed you.")
  rescue Invalid => e
    Result.new(error: e.message)
  end

  # Reads the export: who's who, which channels, then every day's messages.
  # Returns [messages, { folder => private? }].
  def read(path)
    Zip::File.open(path) do |zip|
      @users = people(json(zip, "users.json") || [])
      folders = {}
      Array(json(zip, "channels.json")).each { |c| folders[c["name"].to_s] = false if c.is_a?(Hash) }
      Array(json(zip, "groups.json")).each { |c| folders[c["name"].to_s] = true if c.is_a?(Hash) }
      raise Invalid, "That doesn't look like a Slack export. Choose the .zip Slack emailed you." if folders.empty?

      messages = []
      zip.each do |entry|
        folder = entry.name.dup.force_encoding("UTF-8").scrub("")[DAY_FILE, 1] or next # zip names arrive as raw bytes
        next unless folders.key?(folder)

        Array(json(zip, entry.name)).each do |raw|
          message = build(raw, folder)
          messages << message if message
        end
      end
      [ messages, folders ]
    end
  end

  private

  def save(messages, folders)
    top, replies = messages.partition { |m| !m.reply? }
    tops_by_ts = top.index_by(&:ts)
    orphans, replies = replies.partition { |m| !tops_by_ts.key?(m.thread_ts) } # the thread started before the export
    top = (top + orphans).sort_by(&:ts)

    channels = channel_map(top.map(&:folder).uniq, folders)
    now = Time.current
    ids = {}
    top.each_slice(500) do |slice|
      rows = slice.map do |m|
        { community_id: @community.id, user_id: @by.id, channel_id: channels[m.folder]&.id, body: m.body,
          imported_name: m.name, imported_from: "slack", created_at: m.at, updated_at: now }
      end
      CommunityBreath.insert_all(rows, returning: %w[id]).rows.flatten.each_with_index { |id, i| ids[slice[i].ts] = id }
    end

    replies.each_slice(500) do |slice|
      CommunityReply.insert_all(slice.map do |m|
        { community_breath_id: ids.fetch(m.thread_ts), user_id: @by.id, body: m.body, imported_name: m.name, created_at: m.at, updated_at: now }
      end)
    end
    CommunityBreath.where(id: ids.values).update_all(
      "replies_count = (SELECT COUNT(*) FROM community_replies WHERE community_replies.community_breath_id = community_breaths.id)"
    )

    landing = channels.values.compact.max_by { |c| top.count { |m| channels[m.folder] == c } }
    Result.new(count: top.size, replies: replies.size, people: messages.map(&:name).uniq.size,
               channels: channels.values.uniq.size, channel: landing)
  end

  # Slack folder → community channel (nil is General). Matches by name, else
  # makes the channel, private when it was private in Slack. When the
  # community has no room for more, the rest share one overflow channel.
  def channel_map(names, folders)
    names.index_with do |folder|
      next nil if folder == "general"

      slug = folder.parameterize.presence || "channel"
      @community.channels.find_by(slug: slug) || new_channel(folder, private: folders[folder])
    end
  end

  def new_channel(folder, private:)
    if @community.channels.count >= CommunityChannel::LIMIT
      return @community.channels.find_by(name: OVERFLOW_CHANNEL) ||
             @community.channels.create!(name: OVERFLOW_CHANNEL, posting: :leaders, private: false, position: 99)
    end

    name = folder.tr("-_", "  ").squish.first(30).presence || "Slack"
    @community.channels.create!(name: name.sub(/\A\w/, &:upcase), private: private, position: 50 + @community.channels.count)
  end

  def build(raw, folder)
    return unless raw.is_a?(Hash) && raw["type"] == "message" && raw["ts"].present?
    return if SKIP_SUBTYPES.include?(raw["subtype"])

    body = clean(raw["text"].to_s)
    files = Array(raw["files"]).filter_map { |f| f.is_a?(Hash) && (f["title"].presence || f["name"].presence) }
    body = [ body.presence, *files.map { |f| "📎 #{f}" } ].compact.join("\n")
    return if body.blank?

    Message.new(folder: folder, ts: raw["ts"].to_s, thread_ts: raw["thread_ts"].to_s.presence,
                name: author(raw), body: body.first(2_000))
  end

  def author(raw)
    profile = raw["user_profile"].is_a?(Hash) ? raw["user_profile"] : {}
    name = @users[raw["user"]] || profile["real_name"].presence || profile["display_name"].presence ||
           raw["username"].presence || raw.dig("bot_profile", "name").presence || "Someone"
    name.to_s.squish.first(40)
  end

  def people(list)
    list.each_with_object({}) do |u, map|
      next unless u.is_a?(Hash)

      profile = u["profile"].is_a?(Hash) ? u["profile"] : {}
      map[u["id"]] = (u["real_name"].presence || profile["real_name"].presence || profile["display_name"].presence || u["name"]).to_s
    end
  end

  # Slack's markup into plain words: <@U1> becomes @Name, <#C1|team> #team,
  # <https://x|label> "label (https://x)", and &amp; & again.
  def clean(text)
    text.gsub(/<@([A-Z0-9]+)(?:\|([^>]*))?>/) { "@#{@users[$1].presence || $2.presence || 'someone'}" }
        .gsub(/<#[A-Z0-9]+\|([^>]*)>/) { "##{$1}" }
        .gsub(/<!(channel|here|everyone)(?:\|[^>]*)?>/) { "@#{$1}" }
        .gsub(/<!subteam\^[A-Z0-9]+\|([^>]*)>/) { $1 }
        .gsub(/<!date\^\d+\^[^|>]*\|([^>]*)>/) { $1 }
        .gsub(/<(mailto:)?([^>|]+)\|([^>]+)>/) { $3 == $2 ? $2 : "#{$3} (#{$2})" }
        .gsub(/<(?:mailto:)?([^>]+)>/) { $1 }
        .gsub("&lt;", "<").gsub("&gt;", ">").gsub("&amp;", "&")
        .gsub(/:([a-z0-9_+\-]+):(?::skin-tone-\d:)?/) { EMOJI.fetch($1, $&) }
        .strip
  end

  def json(zip, name)
    entry = zip.find_entry(name) or return nil
    raise Invalid, "A file in that export is too large to read." if entry.size > MAX_FILE_BYTES

    @read_bytes += entry.size
    raise Invalid, "That export is too large to bring across here." if @read_bytes > MAX_TOTAL_BYTES

    data = entry.get_input_stream.read(MAX_FILE_BYTES + 1).to_s
    raise Invalid, "A file in that export is too large to read." if data.bytesize > MAX_FILE_BYTES

    JSON.parse(data.force_encoding("UTF-8").scrub(""))
  rescue JSON::ParserError
    nil
  end
end
