# Record is a User: `authorize @user, policy_class: ProfilePolicy`
class ProfilePolicy < ApplicationPolicy
  def update?
    record == user
  end
end
