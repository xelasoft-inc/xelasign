# frozen_string_literal: true

module Abilities
  module TemplateConditions
    module_function

    def collection(user)
      others = SigningPreparation.where(account_id: user.account_id).where.not(user_id: user.id)
      Template.where(account_id: user.account_id).where.not(id: others.select(:template_id))
    end

    def entity(template, user:, ability: nil)
      return true if template.account_id.blank?
      if template.account_id == user.account_id
        return !template.persisted? || !SigningPreparation.where.not(user_id: user.id).exists?(template_id: template.id)
      end
      return false unless user.account.linked_account_account
      return false if template.template_sharings.to_a.blank?

      account_ids = [user.account_id, TemplateSharing::ALL_ID]

      template.template_sharings.to_a.any? do |e|
        e.account_id.in?(account_ids) && (ability.nil? || e.ability == 'manage' || e.ability == ability)
      end
    end
  end
end
