# frozen_string_literal: true

class SigningPreparation < ApplicationRecord
  belongs_to :submission
  belongs_to :template
  belongs_to :user
  belongs_to :account

  def scoped_submission!
    Submission.find_by!(id: submission_id, template_id:, account_id:, created_by_user_id: user_id)
  end
end
