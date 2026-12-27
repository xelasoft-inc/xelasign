# frozen_string_literal: true

module SigningPreparations
  class BuildTemplate
    STATIC_TYPES = %w[signature initials text date number checkbox radio select].freeze

    def initialize(user, input)
      @user = user
      @input = input
    end

    def call
      template = @input.template_id ? copy_saved : import_pdf
      template.update!(shared_link: false, preferences: { 'documents_copy_email_enabled' => false,
                                                          'completed_notification_email_enabled' => false })
      template
    end

    private

    def copy_saved
      ids = ENV.fetch('XELASIGN_PREPARE_TEMPLATE_IDS', '').split(',')
      raise ActiveRecord::RecordNotFound unless ids.include?(@input.template_id.to_s)

      original = Template.active.lock.find_by!(id: @input.template_id, account: @user.account,
                                               author: @user, shared_link: false)
      validate_saved!(original)
      copy = Templates::Clone.call(original, author: @user, name: @input.name)
      copy.source = :api
      Templates::CloneAttachments.call(template: copy, original_template: original)
      copy
    end

    def validate_saved!(template)
      raise Invalid if template.variables_schema.present? || template.template_sharings.exists? ||
                       template.template_accesses.exists?
      raise Invalid unless template.submitters.pluck('name') == @input.roles
      raise Invalid unless template.submitters.all? { |s| (s.keys - %w[name uuid]).empty? }
      raise Invalid if template.preferences.except('documents_copy_email_enabled',
                                                   'completed_notification_email_enabled').compact_blank.present?
      raise Invalid if template.schema.empty? || template.schema.any? { |s| s['dynamic'] || s['conditions'].present? }
      raise Invalid unless template.schema_documents.size == template.schema.size &&
                           template.schema_documents.all? { |doc| doc.content_type == 'application/pdf' }

      validate_signatures!(template)
    end

    def validate_signatures!(template)
      signature_roles = template.fields.filter_map do |field|
        raise Invalid unless STATIC_TYPES.include?(field['type'])
        raise Invalid if field['conditions'].present? || field.dig('preferences', 'formula').present?
        next unless field['type'] == 'signature'

        raise Invalid if field['readonly'] || field['default_value'].present? || field['areas'].blank?

        field['submitter_uuid'] if field['required']
      end
      raise Invalid unless (template.submitters.pluck('uuid') - signature_roles).empty?
    end

    def import_pdf
      validate_pdf!
      parties = @input.roles.map { |name| { 'name' => name, 'uuid' => SecureRandom.uuid } }
      template = Template.create!(account: @user.account, author: @user, source: :api, name: @input.name,
                                  shared_link: false, submitters: parties)
      upload = ActionDispatch::Http::UploadedFile.new(tempfile: StringIO.new(@input.pdf),
                                                      filename: 'agreement.pdf', type: 'application/pdf')
      docs, = Templates::CreateAttachments.call(template, { files: [upload] }, extract_fields: false)
      uuid = docs.fetch(0).uuid
      template.schema = [{ 'attachment_uuid' => uuid, 'name' => @input.name }]
      template.fields = @input.fields.map.with_index do |field, index|
        signer = parties.find { |party| party['name'] == field['role'] }
        area = field.slice('x', 'y', 'w', 'h').merge('uuid' => SecureRandom.uuid, 'page' => field['page'] - 1,
                                                     'attachment_uuid' => uuid)
        { 'uuid' => SecureRandom.uuid, 'type' => 'signature', 'required' => true, 'areas' => [area],
          'name' => "Signature #{index + 1}", 'submitter_uuid' => signer['uuid'] }
      end
      template
    end

    def validate_pdf!
      doc = Pdfium::Document.open_bytes(@input.pdf)
      raise Invalid if doc.form?
      raise Invalid if doc.encrypted? || doc.signature_count.positive? || !doc.page_count.between?(1, MAX_PAGES)
      raise Invalid if @input.fields.any? { |field| field['page'] > doc.page_count }

      doc.page_count.times do |index|
        width, height = doc.page_size(index)
        raise Invalid unless width&.positive? && height&.positive? && (height / width).between?(0.2, 5)
      end
    rescue Pdfium::PdfiumError
      raise Invalid
    ensure
      doc&.close
    end
  end
end
