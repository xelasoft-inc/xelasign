# frozen_string_literal: true

class CreateSigningPreparations < ActiveRecord::Migration[8.1]
  def change
    # Keep a non-identifying retry tombstone even if the underlying document is later removed.
    create_table :signing_preparations do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.string :request_id, null: false
      t.string :payload_digest, null: false
      t.bigint :submission_id, null: false
      t.bigint :template_id, null: false
      t.timestamps

      t.index %i[account_id request_id], unique: true
      t.index :submission_id, unique: true
      t.index :template_id, unique: true
    end
  end
end
