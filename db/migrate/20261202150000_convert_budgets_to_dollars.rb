# Budget chips changed from € / €€ / €€€ to $ / $$ / $$$ (relative price levels, whatever the currency)
class ConvertBudgetsToDollars < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE preferences SET budgets = REPLACE(budgets, '€', '$') WHERE budgets LIKE '%€%'"
  end

  def down
    execute "UPDATE preferences SET budgets = REPLACE(budgets, '$', '€') WHERE budgets LIKE '%$%'"
  end
end
