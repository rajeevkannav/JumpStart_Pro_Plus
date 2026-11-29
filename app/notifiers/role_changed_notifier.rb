# Tells a member that the owner changed their role (see Account#change_role!).
class RoleChangedNotifier < ApplicationNotifier
  required_params :role

  notification_methods do
    def message
      key = params[:role].to_s == "admin" ? "admin" : "member"
      I18n.t("notifiers.role_changed.#{key}", account: account&.name)
    end
  end
end
