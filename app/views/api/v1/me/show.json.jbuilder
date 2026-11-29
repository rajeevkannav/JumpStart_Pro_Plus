json.id @user.id
json.name @user.display_name
json.email @user.email_address
json.two_factor_enabled @user.two_factor_enabled?
json.created_at @user.created_at.iso8601
