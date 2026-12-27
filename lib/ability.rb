# frozen_string_literal: true

class Ability
  include CanCan::Ability

  def initialize(user)
    can %i[read create update], Template, Abilities::TemplateConditions.collection(user) do |template|
      Abilities::TemplateConditions.entity(template, user:, ability: 'manage')
    end

    can :destroy, Template, Abilities::TemplateConditions.collection(user) do |template|
      template.account_id == user.account_id && Abilities::TemplateConditions.entity(template, user:)
    end
    can :manage, TemplateFolder, account_id: user.account_id
    can :manage, TemplateSharing, template: { account_id: user.account_id }
    can :manage, User, account_id: user.account_id
    can :manage, EncryptedConfig, account_id: user.account_id
    can :manage, EncryptedUserConfig, user_id: user.id
    can :manage, AccountConfig, account_id: user.account_id
    can :manage, UserConfig, user_id: user.id
    can :manage, Account, id: user.account_id
    can :manage, AccessToken, user_id: user.id
    can :manage, McpToken, user_id: user.id
    can :manage, WebhookUrl, account_id: user.account_id

    can :manage, :mcp

    restrict_other_preparations(user)
  end

  private

  # Existing preparations stay private even if another operator joins later.
  def restrict_other_preparations(user)
    others = SigningPreparation.where(account_id: user.account_id).where.not(user_id: user.id)
    unless user.persisted? && others.exists?
      can :manage, Submission, account_id: user.account_id
      can :manage, Submitter, account_id: user.account_id
      return
    end

    submissions = others.select(:submission_id)
    scope = Submission.where(account_id: user.account_id).where.not(id: submissions)
    signer_scope = Submitter.where(account_id: user.account_id).where.not(submission_id: submissions)
    can :manage, Submission, scope do |record|
      record.account_id == user.account_id && !others.exists?(submission_id: record.id)
    end
    can :manage, Submitter, signer_scope do |record|
      record.account_id == user.account_id && !others.exists?(submission_id: record.submission_id)
    end
  end
end
