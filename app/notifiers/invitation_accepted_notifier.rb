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
      "#{params[:member_email]} accepted your invitation to join #{account&.name}."
    end
  end
end
