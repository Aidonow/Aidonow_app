class Vote < ApplicationRecord
  # rating column: 2 = 👍 Love it, 1 = 👌 Fine by me, 0 = ❌ No
  RATINGS = { "love" => 2, "fine" => 1, "no" => 0 }.freeze

  belongs_to :suggestion
  belongs_to :user

  validates :rating, inclusion: { in: RATINGS.values }
  validates :user_id, uniqueness: { scope: :suggestion_id }

  def choice
    RATINGS.key(rating)
  end
end
