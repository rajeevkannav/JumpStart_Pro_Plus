module AccountsHelper
  # "Owner", "Admin" or "Member" for a membership role ("" when there is none).
  def role_name(role)
    role.present? ? t("account_roles.#{role}") : ""
  end
end
