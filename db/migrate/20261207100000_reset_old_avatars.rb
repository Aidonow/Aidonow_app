# The 12 old pictures (surfeur, safari...) were replaced by 50 new ones:
# users who had an old one go back to their initial.
class ResetOldAvatars < ActiveRecord::Migration[8.1]
  OLD = %w[citadine enfant nomade photographe plagiste plongeur
           polaire randonneuse routard safari senior surfeur].freeze

  def up
    execute "UPDATE users SET avatar = NULL WHERE avatar IN (#{OLD.map { |a| connection.quote(a) }.join(', ')})"
  end

  def down; end
end
