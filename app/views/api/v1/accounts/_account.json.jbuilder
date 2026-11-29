account = membership.account
plan = account.current_plan

json.id account.id
json.name account.name
json.personal account.personal
json.role account.owner_id == membership.user_id ? "owner" : membership.role
json.plan do
  json.id plan.id
  json.name plan.name
end
