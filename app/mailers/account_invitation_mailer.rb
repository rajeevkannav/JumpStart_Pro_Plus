class AccountInvitationMailer < ApplicationMailer
  def invite(invitation)
    @invitation = invitation
    @account_name = invitation.account.name
    @inviter_email = invitation.invited_by.email_address
    @url = invitation_acceptance_url(token: invitation.token)

    mail to: invitation.email_address, subject: default_i18n_subject(account: @account_name, app_name: I18n.t("app_name"))
  end
end
