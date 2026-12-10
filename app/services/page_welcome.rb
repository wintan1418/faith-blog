# frozen_string_literal: true

# Brethreign's welcome to a page whose leader has just claimed it: a public
# post from the official page, an alert to the people who run the page, and a
# personal note from the founder in the owner's inbox. Once per page
# (pages.welcomed_at). Each part stands alone: one failing never stops the others.
class PageWelcome
  def self.deliver(page)
    return false unless page.active? && page.welcomed_at.nil?
    # Claim it first, so two runs at once can't welcome the same page twice.
    return false unless Page.where(id: page.id, welcomed_at: nil).update_all(welcomed_at: Time.current) == 1

    new(page).deliver
    true
  end

  def initialize(page)
    @page = page
    @owner = page.owner
  end

  def deliver
    attempt("public post") { announce }
    attempt("alerts") { alert_managers }
    attempt("inbox note") { send_inbox_note }
  end

  def post_title = "Welcome, #{@page.name}"

  def post_html
    link = ActionController::Base.helpers.link_to(@page.name, routes.org_page_path(@page))
    lines = [ "Please welcome #{link} to Brethreign." ]
    lines << ERB::Util.html_escape(@page.tagline) if @page.tagline.present?
    lines << "Follow the page to see what they share, and say hello when their first post lands."
    lines.map { |line| "<p>#{line}</p>" }.join
  end

  def inbox_text
    # The name the page was prepared for ("Harry Bryans"), else their profile name.
    name = @page.claims.where(claimed_by_id: @owner.id).order(:id).last&.leader_first_name ||
           @owner.display_name.to_s.split.first.presence || @owner.username
    drafts = @page.posts.where(status: :draft).exists?
    <<~TEXT.strip
      Hi #{name},

      Welcome to Brethreign, and thank you for bringing #{@page.name} here. The page is yours now and it is live: #{page_url}

      The platform is ready for what you have to share. #{drafts ? 'Your first posts are waiting as drafts on the page for you to review and publish, and you' : 'You'} can post as #{@page.name} whenever you like. We have also told the community you are here.

      If anything is unclear or you would like a hand setting something up, reply to this message. It comes straight to me.

      #{sender&.display_name}
      Brethreign
    TEXT
  end

  private

  def announce
    official = Page.by_handle(OfficialPage::HANDLE).first
    return if official.nil? || official.id == @page.id

    writer = official.owner or return
    Post.create!(user: writer, page: official, kind: :breath, status: :published,
                 title: post_title, content: post_html, tag_list: "welcome")
  end

  def alert_managers
    @page.managers.find_each do |manager|
      Notification.create!(user: manager, notifiable: @page, notification_type: :page_welcomed)
    end
  end

  def send_inbox_note
    from = sender
    return if from.nil? || @owner.nil? || from == @owner

    Conversation.find_or_create_between!(from, @owner).messages.create!(sender: from, body: inbox_text)
  end

  def sender = @sender ||= WelcomeNote.sender

  def page_url
    host = Rails.application.config.action_mailer.default_url_options&.dig(:host) || "brethreign.com"
    "https://#{host}#{routes.org_page_path(@page)}"
  end

  def routes = Rails.application.routes.url_helpers

  def attempt(what)
    yield
  rescue StandardError => e
    Rails.logger.warn("[PageWelcome] #{what} for page #{@page.id} failed: #{e.class}: #{e.message}")
  end
end
