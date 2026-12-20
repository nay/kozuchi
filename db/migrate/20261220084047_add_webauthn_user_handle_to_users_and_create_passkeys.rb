class AddWebauthnUserHandleToUsersAndCreatePasskeys < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :webauthn_user_handle, :string
    add_index :users, :webauthn_user_handle, unique: true

    create_table :passkeys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false, index: { unique: true }
      t.string :public_key, null: false
      t.bigint :sign_count, null: false, default: 0
      t.string :name, null: false
      t.datetime :last_used_at
      t.timestamps
    end
  end
end
