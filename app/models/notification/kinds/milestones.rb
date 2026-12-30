# frozen_string_literal: true

# A badge or a new seed rank. Both open the member's own profile.
class Notification::Kinds::Milestones < Notification::Kind
  kind :badge_earned, icon: "trophy" do
    badge = notifiable.respond_to?(:info) ? notifiable.info : nil
    badge ? "You earned the #{badge[:name]} badge#{e(" #{badge[:emoji]}")}" : "You earned a new badge#{e(" ✦")}"
  end

  kind :rank_up, icon: "sprout" do
    rank = notifiable.respond_to?(:rank) ? notifiable.rank : nil
    rank ? "You're now #{rank.a_name}#{e(" #{rank.emoji}")}. Keep encouraging the brethren." : "You reached a new rank#{e(" 🌱")}"
  end

  private

  def default_path = routes.user_path(user.username)
end
