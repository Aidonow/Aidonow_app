class EventPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.accessible_by(user)
    end
  end

  def index?
    true
  end

  def show?
    record.participant?(user)
  end

  def create?
    true
  end

  def update?
    record.organizer?(user)
  end

  def destroy?
    record.organizer?(user)
  end
end
