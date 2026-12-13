# frozen_string_literal: true

module CommunitiesHelper
  URL = %r{https?://[^\s<]+[^\s<.,;:!?)\]]}

  # A community post as safe HTML: **bold**, *italic*, "- " lists and links.
  # Everything is escaped first, so nothing a member types can run as markup.
  def community_text(body)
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
    html.html_safe
  end
end
