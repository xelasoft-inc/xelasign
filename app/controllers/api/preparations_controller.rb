# frozen_string_literal: true

module Api
  # Deliberately separate from ApiBaseController. Neither browser sessions nor general API
  # credentials grant this capability. The preparation token cannot authorize any other route.
  class PreparationsController < ActionController::API
    wrap_parameters false
    before_action :authorize_preparation!

    rescue_from SigningPreparations::Invalid, with: -> { head :unprocessable_content }
    rescue_from SigningPreparations::Conflict, with: -> { head :conflict }
    rescue_from SigningPreparations::Unavailable, with: -> { head :service_unavailable }
    rescue_from ActiveRecord::RecordNotFound, with: -> { head :not_found }

    def show
      render json: result.summary
    end

    def create
      input = SigningPreparations::Input.new(request.request_parameters)
      output, created = SigningPreparation.transaction do
        record, fresh = SigningPreparations::Prepare.new(@operator, input).call
        [SigningPreparations::Result.new(record).summary(input:, origin: @origin), fresh]
      end
      render json: output, status: created ? :created : :ok
    end

    def evidence
      render json: result.evidence
    end

    private

    def result
      id = request.path_parameters.fetch(:id)
      raise ActiveRecord::RecordNotFound unless SigningPreparations::REQUEST_ID.match?(id)

      record = SigningPreparation.find_by!(user: @operator, account_id: @operator.account_id, request_id: id)
      SigningPreparations::Result.new(record)
    end

    def authorize_preparation!
      response.set_header('Cache-Control', 'private, no-store')
      response.set_header('Referrer-Policy', 'no-referrer')
      revision = ENV.fetch('XELASIGN_SOURCE_REVISION', nil)
      if revision&.match?(/\A[0-9a-f]{40}\z/)
        response.set_header('Link', %(<https://github.com/xelasoft-inc/xelasign/tree/#{revision}>; rel="describedby"))
      end
      return head :not_found unless request.env[PreparationGate::KEY] && !Docuseal.multitenant?

      @origin = ENV['XELASIGN_PREPARE_ORIGIN'].to_s
      return head :service_unavailable unless @origin.match?(%r{\Ahttps://[a-z0-9.-]+\z}) &&
                                              @origin == Rails.application.routes.url_helpers.root_url(
                                                **Docuseal.default_url_options
                                              ).delete_suffix('/') && ENV['VIPS_BLOCK_UNTRUSTED'] == '1'

      @operator = User.active.find_by(id: ENV.fetch('XELASIGN_PREPARE_USER_ID', nil),
                                      account_id: ENV.fetch('XELASIGN_PREPARE_ACCOUNT_ID', nil))
      return head :unauthorized unless @operator&.active_for_authentication? && !@operator.account.archived_at?

      return head :forbidden if @operator.account.users.active.where.not(id: @operator.id).exists?

      ability = Ability.new(@operator)
      head :forbidden unless ability.can?(:create, Template) && ability.can?(:create, Submission)
    end
  end
end
