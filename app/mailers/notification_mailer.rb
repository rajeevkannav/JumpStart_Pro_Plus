# Emails one in-app notification to its recipient (see
# ApplicationNotifier#email_notifications). The switch is checked again at
# send time, so turning a type off also stops emails still in the queue.
class NotificationMailer < ApplicationMailer
  def notification
    @notification = params.fetch(:notification)
    @user = @notification.recipient
    return unless @user.is_a?(User) && @user.email_notification?(@notification.event.class)

    @message = @notification.message
    @link = absolute_url(@notification.url)
    mail to: @user.email_address, subject: default_i18n_subject(message: @message.truncate(120))
  end

  private
    # Notification#url is a path; emails need the full URL.
    def absolute_url(path)
      URI.join(root_url, path).to_s
    end
end
