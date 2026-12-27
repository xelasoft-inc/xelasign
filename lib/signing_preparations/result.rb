# frozen_string_literal: true

module SigningPreparations
  class Result
    def initialize(record)
      @record = record
      @submission = record.scoped_submission!
      @signers = @submission.submitters.order(:id).to_a
      raise Conflict unless @submission.preferences['karrel_prepared'] && @submission.template &&
                            @submission.template.account_id == record.account_id && @signers.any? &&
                            @signers.all? { |s| s.account_id == record.account_id }
    end

    def summary(input: nil, origin: nil)
      raise Conflict if input && (status != 'pending' || @signers.any?(&:completed_at?) ||
                                  @signers.size != input.signers.size || @submission.template.shared_link?)

      parties = @signers.map.with_index do |signer, index|
        role = @submission.template_submitters.find { |s| s['uuid'] == signer.uuid }&.fetch('name')
        output = { role:, email: signer.email }
        if input
          expected = input.signers.fetch(index)
          raise Conflict unless role == expected['role'] && signer.email == expected['email'].downcase &&
                                signer.name == expected['name'] && !signer.sent_at? &&
                                signer.preferences.values_at('send_email', 'send_sms') == [false, false]

          output[:url] = origin + Rails.application.routes.url_helpers.submit_form_path(slug: signer.slug)
        end
        output
      end
      { request_id: @record.request_id, submission_id: @submission.id, status:, signers: parties,
        expires_at: @submission.expire_at&.iso8601 }
    end

    def evidence
      raise Conflict unless status == 'completed' && @signers.all?(&:completed_at?)

      completed_ids = @submission.submission_events.where(event_type: 'complete_form').pluck(:submitter_id)
      raise Conflict unless completed_ids.sort == @signers.map(&:id).sort

      last = @signers.max_by(&:completed_at)
      audit = @submission.audit_trail_attachment
      files = last.documents_attachments.includes(:blob).to_a
      raise Conflict unless audit && files.present? && files.size == @submission.template_schema.size
      raise Unavailable if files.sum { |f| f.blob.byte_size } + audit.blob.byte_size > 40.megabytes

      documents = files.map.with_index do |file, index|
        { name: "signed-#{index + 1}.pdf", pdf_base64: Base64.strict_encode64(file.download) }
      end
      events = @submission.submission_events.order(:id).as_json(only: %i[id submitter_id event_type event_timestamp])
      { documents:, audit_base64: Base64.strict_encode64(audit.download), events: }
    end

    private

    def status
      return 'archived' if @submission.archived_at? || @submission.template.archived_at?
      return 'completed' if @submission.completed_at?
      return 'declined' if @signers.any?(&:declined_at?)

      @submission.expired? ? 'expired' : 'pending'
    end
  end
end
