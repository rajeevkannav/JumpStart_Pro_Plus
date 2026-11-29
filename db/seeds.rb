# Demo data. Nothing is seeded unless DEMO_EMAIL and DEMO_PASSWORD are set.
# Run by hand (`bin/rails db:seed`); it never runs automatically on deploy.
#
# Every record is found or created by a stable key, so running the seeds
# again creates nothing new. Only the demo user's own password is (re)set;
# demo members get a random password once, on creation, that is never printed.
email = ENV["DEMO_EMAIL"]
password = ENV["DEMO_PASSWORD"]

unless email.present? && password.present?
  puts "Skipping demo account seed: DEMO_EMAIL or DEMO_PASSWORD missing."
  return
end

user = User.find_or_initialize_by(email_address: email)
user.password = password
user.password_confirmation = password
user.email_confirmed_at ||= Time.current
# Staff only when the operator explicitly opts in.
user.staff = ENV["DEMO_STAFF"] == "true"
unless user.save
  puts "Failed to seed demo account: #{user.errors.full_messages.join(', ')}"
  return
end
puts "Demo account seeded: #{user.email_address}#{' (staff)' if user.staff?}"

ActiveRecord::Base.transaction do
  team = Account.find_or_create_by!(owner: user, personal: false, name: "Demo Team")
  team.account_users.find_or_create_by!(user: user) { |membership| membership.role = "owner" }

  { "demo-member-1@example.com" => "admin", "demo-member-2@example.com" => "member" }.each do |member_email, role|
    member = User.find_or_create_by!(email_address: member_email) do |new_user|
      random = SecureRandom.base58(24)
      new_user.password = random
      new_user.password_confirmation = random
      new_user.email_confirmed_at = Time.current
    end
    team.account_users.find_or_create_by!(user: member) { |membership| membership.role = role }
  end

  invitee = "demo-invitee@example.com"
  invitation = team.invitations.unaccepted.find_by(email_address: invitee)
  if invitation.nil?
    team.invitations.create!(email_address: invitee, invited_by: user)
  elsif invitation.expired?
    # Keep the one invitation pending rather than adding another.
    invitation.update!(expires_at: AccountInvitation::EXPIRES_IN.from_now)
  end

  Announcement.find_or_create_by!(title: "Welcome to the JumpStart Pro Plus demo") do |announcement|
    announcement.kind = "new"
    announcement.body = "This demo includes a sample team, two members and a pending invitation so you can try account features right away."
    announcement.published_at = Time.current
  end
end
puts "Demo team seeded: Demo Team"
