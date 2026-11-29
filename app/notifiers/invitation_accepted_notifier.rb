# Tells whoever sent an invitation that it was accepted (see
# AccountInvitation#accept!). Only sent while the inviter is still an active
# member of the account, and never to the person who accepted.
class InvitationAcceptedNotifier < ApplicationNotifier
  required_params :member_email

  def self.notify_inviter(invitation, member:)
    inviter = invitation.invited_by
    return if inviter.nil? || inviter.id == member.id
    return unless invitation.account.account_users.exists?(user_id: inviter.id)

    notify(account: invitation.account, recipient: inviter, member_email: member.email_address)
  end

  notification_methods do
    def message
      I18n.t("notifiers.invitation_accepted.message", email: params[:member_email], account: account&.name)
    end
  end
end
