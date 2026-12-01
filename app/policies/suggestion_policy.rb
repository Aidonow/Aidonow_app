class SuggestionPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(event: Event.accessible_by(user))
    end
  end

  def index?
    true
  end

  def show?
    record.event.participant?(user)
  end
end
