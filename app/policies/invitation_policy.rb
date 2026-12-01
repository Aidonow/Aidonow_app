class InvitationPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    # Invitations of events the user can access
    def resolve
      scope.where(event: Event.accessible_by(user))
    end
  end

  # Only the organizer invites people
  def create?
    record.event.organizer?(user)
  end

  # Only the invited user answers (accept / decline)
  def update?
    record.user == user
  end

  # Only the organizer sends reminders
  def remind?
    record.event.organizer?(user)
  end
end
