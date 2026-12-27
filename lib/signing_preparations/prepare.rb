# frozen_string_literal: true

module SigningPreparations
  class Prepare
    SILENT = { 'send_email' => false, 'send_sms' => false }.freeze

    def initialize(user, input)
      @user = user
      @input = input
    end

    def call
      raise Unavailable unless SigningPreparation.connection.adapter_name == 'PostgreSQL'

      SigningPreparation.transaction do
        # Serialize competing requests before storing the PDF. The unique index is a second guard.
        key = Digest::SHA256.digest("xelasign:#{@user.account_id}:#{@input.request_id}").unpack1('q>')
        SigningPreparation.connection.exec_query('SELECT pg_advisory_xact_lock($1::bigint)::text', 'Lock', [key])
        record = SigningPreparation.find_by(account_id: @user.account_id, request_id: @input.request_id)
        if record
          raise Conflict unless record.user_id == @user.id && record.payload_digest == @input.digest

          [record, false]
        else
          [create!, true]
        end
      end
    end

    private

    def create!
      raise Unavailable if WebhookUrls.for_account_id(@user.account_id, WebhookUrl::EVENTS).present?

      template = BuildTemplate.new(@user, @input).call
      submitters = @input.signers.map { |s| s.merge(SILENT).with_indifferent_access }
      submission = Submissions.create_from_submitters(
        template:, user: @user, source: :api, submitters_order: 'random',
        submissions_attrs: { submitters: }.with_indifferent_access, params: SILENT.with_indifferent_access
      ).sole

      # Freeze the signer's document before returning a link, even if the template is later edited.
      submission.update!(template_fields: template.fields, template_schema: template.schema,
                         preferences: submission.preferences.merge('karrel_prepared' => true),
                         expire_at: 7.days.from_now)
      SigningPreparation.create!(user: @user, account: @user.account, request_id: @input.request_id,
                                 payload_digest: @input.digest, template:, submission:)
    end
  end
end
