class PreferencePolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    def resolve
      scope.where(user: user)
    end
  end

  # A participant edits only their own preference
  def update?
    record.user == user && record.event.participant?(user)
  end

  # ...and can withdraw it, then share again
  def destroy?
    update?
  end
end
