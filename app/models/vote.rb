class Vote < ApplicationRecord
  # rating column: 1 to 5 stars
  STARS = (1..5)

  belongs_to :suggestion
  belongs_to :user

  validates :rating, inclusion: { in: STARS }
  validates :user_id, uniqueness: { scope: :suggestion_id }
end
