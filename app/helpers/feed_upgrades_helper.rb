# frozen_string_literal: true

# The feed's small touches: the verse on the "You're all caught up" line, the
# best reply shown under a breath, and the faces of people praying for a
# prayer request. Replies and faces are loaded once per feed page
# (FeedController#preload_feed_extras), never per card.
module FeedUpgradesHelper
  # Short KJV verses about rest and peace, one a day, under "You're all caught
  # up". Checked word for word against the app's KJV text.
  CAUGHT_UP_VERSES = [
    [ "Psalm 46:10", "Be still, and know that I am God: I will be exalted among the heathen, I will be exalted in the earth." ],
    [ "Matthew 11:28", "Come unto me, all ye that labour and are heavy laden, and I will give you rest." ],
    [ "Isaiah 26:3", "Thou wilt keep him in perfect peace, whose mind is stayed on thee: because he trusteth in thee." ],
    [ "Psalm 4:8", "I will both lay me down in peace, and sleep: for thou, LORD, only makest me dwell in safety." ],
    [ "Psalm 23:2", "He maketh me to lie down in green pastures: he leadeth me beside the still waters." ],
    [ "Philippians 4:7", "And the peace of God, which passeth all understanding, shall keep your hearts and minds through Christ Jesus." ],
    [ "Psalm 62:1", "Truly my soul waiteth upon God: from him cometh my salvation." ],
    [ "Exodus 14:14", "The LORD shall fight for you, and ye shall hold your peace." ]
  ].freeze

  def caught_up_verse(date = Time.zone.today)
    CAUGHT_UP_VERSES[date.yday % CAUGHT_UP_VERSES.size]
  end

  # The most-liked reply under this breath (then the earliest), if the feed
  # loaded one for it.
  def top_reply_for(post) = @feed_top_replies&.[](post.id)

  # Up to three people praying for this request (newest first).
  def praying_faces_for(post) = @feed_praying_faces&.[](post.id) || []
end
