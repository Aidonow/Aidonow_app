# Record is the signed-in user: everyone changes only their own picture
class AvatarPolicy < ApplicationPolicy
  def show?
    record == user
  end

  def update?
    show?
  end
end
