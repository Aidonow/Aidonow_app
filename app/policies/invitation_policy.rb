class InvitationPolicy < ApplicationPolicy
  class Scope < ApplicationPolicy::Scope
    # Invitations of events the user can access
    def resolve
      scope.where(event: Event.accessible_by(user))
    end
  end

  # Only the organizer invites people — until the vote is launched: the AI has planned for the group
  def create?
    record.event.organizer?(user) && !record.event.vote_launched?
  end

  # Only the organizer removes someone from the trip
  def destroy?
    record.event.organizer?(user)
  end

  # Anyone holding the link can join, except the organizer.
  # Once the vote is launched, only people already on the trip get through (to the trip page).
  def join?
    return false if record.event.organizer?(user)

    !record.event.vote_launched? || (record.persisted? && !record.declined?)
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
