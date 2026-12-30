# frozen_string_literal: true

# What one type of alert says, where it links and the icon it wears on the
# site. The types live in families under app/models/notification/kinds/, each
# described in one place:
#
#   kind :post_liked, icon: "heart" do
#     "#{actor_name} reacted to your post"
#   end
#
# The block is the text; e(" 🎉") adds an emoji to the push and email copy
# only. path: is a method name or a block (left out, the family's
# default_path). icon: is a name or a block. A type nobody describes falls
# back to this class: a plain line, the alerts page and a bell.
class Notification::Kind
  Definition = Data.define(:text, :path, :icon)

  class << self
    def kind(type, icon:, path: nil, &text)
      definitions[type] = Definition.new(text: text, path: path, icon: icon)
    end

    def definitions = @definitions ||= {}

    def for(notification)
      type = notification.notification_type.to_sym
      (Notification::Kind.registry[type] || Notification::Kind).new(notification, type)
    end

    # type => family class, from every file in kinds/ (loaded here, so a new
    # family is just a new file).
    def registry
      @registry ||= begin
        Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/models/notification/kinds"))
        descendants.each_with_object({}) do |family, all|
          family.definitions.each_key do |type|
            raise ArgumentError, "#{type} is described twice (#{all[type]} and #{family})" if all.key?(type)

            all[type] = family
          end
        end
      end
    end
  end

  attr_reader :notification

  delegate :notifiable, :notifiable_id, :actor, :actor_id, :user, :created_at, :underlying_post,
           :community_name_suffix, to: :notification

  def initialize(notification, type)
    @notification = notification
    @definition = self.class.definitions[type]
  end

  def text(emoji:)
    return "You have a new notification" unless @definition

    @emoji = emoji
    instance_exec(&@definition.text)
  end

  def path
    run(@definition&.path || :default_path)
  end

  def icon
    run(@definition&.icon || "bell")
  end

  private

  attr_reader :emoji

  def run(value)
    case value
    when Proc then instance_exec(&value)
    when Symbol then send(value)
    else value
    end
  end

  # The mark on push and email; nothing on the site, where the icon does its job.
  def e(mark) = emoji ? mark : ""

  def actor_name(fallback = "Someone") = actor&.display_name || fallback

  def routes = Rails.application.routes.url_helpers

  def default_path = routes.notifications_path

  # The breath the alert is about, else the alerts page.
  def post_or_alerts
    post = underlying_post
    post ? routes.post_path(post) : routes.notifications_path
  end
end
