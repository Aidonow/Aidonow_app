# Record is the user's profile (a Preference without event):
# `authorize @profile, policy_class: ProfilePolicy`
class ProfilePolicy < ApplicationPolicy
  def show?
    record.profile? && record.user == user
  end

  def update?
    show?
  end
end
