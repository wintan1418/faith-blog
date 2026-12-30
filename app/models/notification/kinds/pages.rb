# frozen_string_literal: true

# Church and organisation pages: invites to the team, followers, verification,
# claims, mentions. Most open the page.
class Notification::Kinds::Pages < Notification::Kind
  # The invite banner is on the page.
  kind :page_invite, icon: "building", path: -> { routes.org_page_path(notifiable.page) } do
    role = notifiable.try(:role_label)&.downcase&.then { |r| r == "admin" ? "an admin" : "an #{r}" }
    "#{actor_name} invited you to help run #{page_name} as #{role || 'a member of its team'}"
  end

  kind :page_new_follower, icon: "userplus" do
    followers_text
  end

  kind :page_verified, icon: "badgecheck" do
    "#{page_name} is now verified#{e(" ✓")}"
  end

  kind :page_claimed, icon: "badgecheck" do
    "#{actor_name('Its leader')} claimed #{page_name}#{e(" 🎉")}"
  end

  kind :page_welcomed, icon: "sparkles" do
    "Welcome to Brethreign! #{page_name} is live and ready for your first post#{e(" 🎉")}"
  end

  kind :page_mentioned, icon: "megaphone", path: :post_or_alerts do
    "#{notifiable.try(:author_name) || 'Someone'} mentioned your page"
  end

  private

  def default_path = routes.org_page_path(notifiable)

  # The page an alert is about (a Page, or a PageMembership's page).
  def page_name
    page = notifiable.is_a?(Page) ? notifiable : notifiable.try(:page)
    page&.name.present? ? "“#{page.name}”" : "a page"
  end

  # "3 new people followed “Grace Chapel”": the one daily alert counts up
  # everyone who followed since it was made.
  def followers_text
    page = notifiable
    return "Your page has a new follower" unless page.is_a?(Page)

    since = created_at || Time.current
    others = page.follows.where(created_at: (since - 1.second)..).where.not(user_id: actor_id).count
    name = actor_name
    others.positive? ? "#{name} and #{others} #{others == 1 ? 'other' : 'others'} followed “#{page.name}”" : "#{name} followed “#{page.name}”"
  end
end
