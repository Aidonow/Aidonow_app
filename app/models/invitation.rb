class Invitation < ApplicationRecord
  belongs_to :event
  belongs_to :user

  # validate: true => erreur de validation au lieu d'une ArgumentError
  # si on passe un statut inconnu
  enum :status, { pending: "pending", accepted: "accepted", declined: "declined" },
       default: "pending", validate: true

  validates :status, presence: true
  validates :user_id, uniqueness: { scope: :event_id,
                                    message: "est déjà invité à cet événement" }

  validate :organizer_cannot_be_invited
  validate :event_must_not_be_over, on: :create

  private

  def organizer_cannot_be_invited
    return unless event && user_id == event.user_id

    errors.add(:user, "est l'organisateur de l'événement")
  end

  # Empêche d'inviter quelqu'un à un événement déjà terminé
  def event_must_not_be_over
    return unless event&.time_to.present? && event.time_to < Time.current

    errors.add(:event, "est déjà terminé")
  end
end