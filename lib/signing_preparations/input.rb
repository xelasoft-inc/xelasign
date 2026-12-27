# frozen_string_literal: true

module SigningPreparations
  class Input
    attr_reader :request_id, :name, :signers, :template_id, :fields, :pdf, :digest

    def self.validate_area!(field)
      raise Invalid unless field.is_a?(Hash)

      x, y, w, h = field.values_at('x', 'y', 'w', 'h')
      raise Invalid unless [x, y, w, h].all? { |n| n.is_a?(Numeric) && n.between?(0, 1) }
      raise Invalid unless w.positive? && h.positive? && x + w <= 1 && y + h <= 1
    end

    def initialize(data)
      keys = data.key?('template_id') ? %w[template_id] : %w[fields pdf_base64]
      exact_keys!(data, %w[name request_id signers] + keys)
      @request_id = data['request_id']
      raise Invalid unless request_id.is_a?(String) && REQUEST_ID.match?(request_id)

      @name = text!(data['name'])
      @signers = data['signers']
      validate_signers!
      if data.key?('template_id')
        @template_id = data['template_id']
        raise Invalid unless template_id.is_a?(Integer) && template_id.between?(1, (2**63) - 1)
      else
        @fields = data['fields']
        validate_fields!
        @pdf = decode(data['pdf_base64'])
      end
      @digest = Digest::SHA256.hexdigest(JSON.generate([name, template_id, signers.map(&:sort),
                                                        fields&.map(&:sort), pdf && Digest::SHA256.hexdigest(pdf)]))
    end

    def roles
      signers.pluck('role')
    end

    private

    def exact_keys!(value, keys)
      raise Invalid unless value.is_a?(Hash) && value.keys.sort == keys.sort
    end

    def text!(value)
      raise Invalid unless value.is_a?(String) && value.present? && value.size <= 120 &&
                           value == value.strip && !value.match?(/[[:cntrl:]<>]/)

      value
    end

    def validate_signers!
      raise Invalid unless signers.is_a?(Array) && signers.size.between?(1, 10)

      signers.each do |signer|
        exact_keys!(signer, %w[name email role])
        text!(signer['name'])
        text!(signer['role'])
        email = signer['email']
        raise Invalid unless email.is_a?(String) && email.size <= 254 && User::VALIDATE_EMAIL_REGEXP.match?(email)
        raise Invalid unless Submissions.normalize_email(email) == email.downcase
      end

      %w[role email].each do |key|
        raise Invalid unless signers.pluck(key).map(&:downcase).uniq.size == signers.size
      end
    end

    def validate_fields!
      raise Invalid unless fields.is_a?(Array) && fields.size.between?(1, 100)

      fields.each do |field|
        exact_keys!(field, %w[role page x y w h])
        raise Invalid unless roles.include?(field['role'])
        raise Invalid unless field['page'].is_a?(Integer) && field['page'].between?(1, MAX_PAGES)

        self.class.validate_area!(field)
      end
      raise Invalid unless (roles - fields.pluck('role')).empty?
    end

    def decode(value)
      raise Invalid unless value.is_a?(String)

      bytes = Base64.strict_decode64(value)
      raise Invalid unless bytes.start_with?('%PDF-') && bytes.bytesize <= MAX_PDF

      bytes
    rescue ArgumentError
      raise Invalid
    end
  end
end
