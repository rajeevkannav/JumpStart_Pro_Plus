# Tells a member that the owner changed their role (see Account#change_role!).
class RoleChangedNotifier < ApplicationNotifier
  required_params :role

  notification_methods do
    def message
      role = params[:role].to_s
      "Your role in #{account&.name} is now #{role == "admin" ? "admin" : "member"}."
    end
  end
end
