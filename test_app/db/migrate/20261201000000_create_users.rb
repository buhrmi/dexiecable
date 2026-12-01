class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :name, null: false
      t.timestamps
    end

    add_reference :messages, :user, foreign_key: true
  end
end
