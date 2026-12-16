# frozen_string_literal: true

module CommunitiesHelper
  URL = %r{https?://[^\s<]+[^\s<.,;:!?)\]]}

  # A community post as safe HTML: **bold**, *italic*, "- " lists, links,
  # @mentions of members, #channel links (only channels the reader can see)
  # and, when `everyone` is set (the writer is allowed to use it), @everyone. Everything is escaped first, so
  # nothing a member types can run as markup. A handle or channel that does
  # not exist in this community is left as plain text.
  def community_text(body, community = @community, everyone: false)
    @community_text_for = community
    @community_text_everyone = everyone
    blocks = body.to_s.strip.split(/\n{2,}/).map do |block|
      lines = block.split("\n")
      if lines.all? { |l| l.match?(/\A\s*[-•]\s+/) }
        tag.ul(safe_join(lines.map { |l| tag.li(community_inline(l.sub(/\A\s*[-•]\s+/, ""))) }), class: "cw-ul")
      else
        tag.p(safe_join(lines.map { |l| community_inline(l) }, tag.br))
      end
    end
    safe_join(blocks)
  end

  private

  def community_inline(text)
    html = ERB::Util.html_escape(text)
    html = html.gsub(URL) { |url| %(<a href="#{url}" target="_blank" rel="noopener nofollow">#{url}</a>) }
    html = html.gsub(/\*\*(?=\S)(.+?)(?<=\S)\*\*/, "<strong>\\1</strong>")
    html = html.gsub(/(?<![*\w])\*(?=\S)([^*]+?)(?<=\S)\*(?![*\w])/, "<em>\\1</em>")
    html = community_links(html, @community_text_for) if @community_text_for
    html.html_safe
  end

  # Turns @handles of members and #names of channels into links. Runs on text
  # that is already escaped, and never inside a link that is already there.
  def community_links(html, community)
    handles = community_handles(community)
    channels = community_channel_slugs(community)
    html.split(%r{(<a .*?</a>)}).map do |part|
      next part if part.start_with?("<a ")

      part = part.gsub(CommunityMentions::HANDLE) do
        if Regexp.last_match(1).casecmp?("everyone")
          next @community_text_everyone ? %(<span class="cw-mention is-everyone">@everyone</span>) : Regexp.last_match(0)
        end

        name = handles[Regexp.last_match(1).downcase]
        name ? %(<a class="cw-mention" href="#{user_path(name)}">@#{name}</a>) : Regexp.last_match(0)
      end
      part.gsub(/(?<![\w#&])#([A-Za-z0-9][A-Za-z0-9-]{0,29})/) do
        channel = channels[Regexp.last_match(1).downcase]
        channel ? %(<a class="cw-chanlink" href="#{community_path(community, channel: channel.slug)}"># #{ERB::Util.html_escape(channel.name)}</a>) : Regexp.last_match(0)
      end
    end.join
  end

  # { "lowercase handle" => "Handle" } for a community's members, loaded once a page.
  def community_handles(community)
    (@community_handles ||= {})[community.id] ||= community.members.pluck(:username).index_by(&:downcase)
  end

  # Channels by slug and by name without spaces, so #prayer and #Prayer both work.
  def community_channel_slugs(community)
    (@community_channel_slugs ||= {})[community.id] ||= community.visible_channels(current_user).flat_map { |c|
      [ [ c.slug.downcase, c ], [ c.name.downcase.delete(" "), c ] ]
    }.to_h
  end

  # A tool button on a community message (save, pin, must-read, remove).
  # Rather than a form of its own on every message (each with its own
  # security token), it points at one shared form that
  # community_actions_controller.js fills in and sends. Hundreds of forms on a
  # long channel made phones stutter.
  def community_act_button(url, method: :post, stream: false, confirm: nil, **options, &block)
    data = (options.delete(:data) || {}).merge(action: "community-actions#act", url: url, method: method.to_s)
    data[:stream] = "1" if stream
    data[:confirm] = confirm if confirm
    button_tag(type: "button", data: data, **options, &block)
  end
end
