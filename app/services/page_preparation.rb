# frozen_string_literal: true

# Admin → Outreach → Prepare a page: Brethreign sets up a page for a church,
# ministry or organisation from public information, with its first posts
# waiting as drafts, and makes the claim link for its leader. The page stays
# hidden (prepared) until they claim it (PageClaim#claim!).
class PagePreparation
  Draft = Struct.new(:text, :image, keyword_init: true)

  attr_reader :page, :claim

  def initialize(prepared_by:, page_attrs:, leader_name:, keep_helper: true, drafts: [])
    @prepared_by = prepared_by
    @page_attrs = page_attrs.to_h.symbolize_keys
    @leader_name = leader_name.to_s.squish.presence
    @keep_helper = ActiveModel::Type::Boolean.new.cast(keep_helper) != false
    @drafts = Array(drafts).map { |d| d.is_a?(Draft) ? d : Draft.new(**d.to_h.symbolize_keys.slice(:text, :image)) }
                           .select { |d| d.text.to_s.strip.present? }
  end

  # Returns true, or false with errors on #page.
  def save
    raise ArgumentError, "only super admins prepare pages" unless @prepared_by&.super_admin?

    @page = Page.new(@page_attrs.merge(status: :prepared, created_by: @prepared_by))
    @page.staff_override = true
    Page.transaction do
      @page.save!
      @page.memberships.create!(user: @prepared_by, role: :owner, status: :active, accepted_at: Time.current)
      @drafts.each { |draft| add_draft!(draft) }
      @claim = @page.claims.create!(prepared_by: @prepared_by, leader_name: @leader_name, keep_helper: @keep_helper)
    end
    true
  rescue ActiveRecord::RecordInvalid => e
    @page.errors.add(:base, e.record.errors.full_messages.to_sentence) unless e.record == @page
    false
  rescue ActiveRecord::RecordNotUnique
    @page.errors.add(:handle, "has just been taken")
    false
  end

  # A fresh claim link (the old ones are switched off).
  def self.new_link!(page, by:)
    page.claims.live.update_all(revoked_at: Time.current)
    last = page.claims.recent.first
    page.claims.create!(prepared_by: by, leader_name: last&.leader_name, keep_helper: last ? last.keep_helper : true)
  end

  private

  def add_draft!(draft)
    html = draft.text.to_s.strip.split(/\n{2,}/).map { |para| ERB::Util.html_escape(para).gsub("\n", "<br>") }.join("<br><br>")
    post = @page.posts.new(user: @prepared_by, kind: :breath, status: :draft, allow_comments: true, content: "<div>#{html}</div>")
    post.images.attach(draft.image) if draft.image.present?
    post.save!
  end
end
