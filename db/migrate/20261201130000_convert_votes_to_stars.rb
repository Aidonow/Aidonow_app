# Votes become a 1-5 star rating.
# Old scale: 2 = 👍 Love it, 1 = 👌 Fine by me, 0 = ❌ No
class ConvertVotesToStars < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE votes SET rating = CASE rating WHEN 2 THEN 5 WHEN 1 THEN 3 ELSE 1 END"
  end

  def down
    execute "UPDATE votes SET rating = CASE WHEN rating >= 4 THEN 2 WHEN rating = 3 THEN 1 ELSE 0 END"
  end
end
