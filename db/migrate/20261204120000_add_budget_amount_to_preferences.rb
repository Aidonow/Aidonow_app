# Exact budget typed with the "+" button: a maximum per person for a meal or an activity,
# in any currency (the AI converts it to the destination's currency).
class AddBudgetAmountToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :budget_amount, :bigint # 10 digits for currencies like VND
    add_column :preferences, :budget_currency, :string, limit: 3
  end
end
