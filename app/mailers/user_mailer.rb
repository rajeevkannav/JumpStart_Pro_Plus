class UserMailer < ApplicationMailer
  def email_confirmation(user)
    @user = user
    @token = @user.generate_token_for(:email_confirmation)
    mail to: @user.email_address, subject: default_i18n_subject
  end
end
