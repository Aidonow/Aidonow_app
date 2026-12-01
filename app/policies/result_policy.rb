class ResultPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(event: Event.accessible_by(user))
    end
  end

  def show?
    record.event.participant?(user)
  end
end
