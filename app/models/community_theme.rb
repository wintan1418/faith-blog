# frozen_string_literal: true

# The looks a person can give their community workspaces: the side menu, the
# chat's background and its mood. It is theirs alone (users.community_theme);
# nobody else sees it, and the community keeps its own accent colour.
# The styles are in community_themes.css (.csl.is-theme-<slug>).
module CommunityTheme
  Theme = Data.define(:slug, :name, :blurb)

  ALL = [
    Theme.new("evergreen", "Evergreen", "Brethreign's own deep green"),
    Theme.new("daylight", "Daylight", "Light and airy, all day"),
    Theme.new("midnight", "Midnight", "Dark and easy on the eyes"),
    Theme.new("ocean", "Ocean", "Deep blue, calm and cool"),
    Theme.new("sunset", "Sunset", "Warm plum and evening glow"),
    Theme.new("graphite", "Graphite", "Quiet and focused, no colour")
  ].freeze

  DEFAULT = "evergreen"

  # How large the conversation reads (users.community_text_size). The whole
  # message list and the message box scale together, so names, times and
  # links grow with the words. Styles: .csl.is-text-<slug>.
  Size = Data.define(:slug, :name, :sample)

  SIZES = [
    Size.new("small", "Small", "Aa"),
    Size.new("standard", "Standard", "Aa"),
    Size.new("large", "Large", "Aa"),
    Size.new("xlarge", "Extra large", "Aa")
  ].freeze

  DEFAULT_SIZE = "standard"

  def self.size_slugs = SIZES.map(&:slug)
  def self.size_for(slug) = SIZES.find { |size| size.slug == slug.to_s } || SIZES[1]

  def self.slugs = ALL.map(&:slug)
  def self.valid?(slug) = slugs.include?(slug.to_s)
  def self.for(slug) = ALL.find { |theme| theme.slug == slug.to_s } || ALL.first
end
