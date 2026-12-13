# frozen_string_literal: true

class CommunityInviteMailer < ApplicationMailer
  def invite
    @invite = params.fetch(:invite)
    @note = params[:note]
    @community = @invite.community
    @inviter = @invite.inviter
    @join_url = community_invite_url(code: @community.invite_code)

    mail(to: @invite.email, subject: "#{@inviter.display_name.presence || @inviter.username} invited you to #{@community.name}")
  end
end
