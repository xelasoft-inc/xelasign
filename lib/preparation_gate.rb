# frozen_string_literal: true

# Authenticate and bound uploads before Rails parses or logs the JSON request body.
class PreparationGate
  KEY = 'xelasign.preparation_authorized'
  MAX_BODY = 12 * 1024 * 1024
  PATH = %r{\A/api/preparations(?:/|\.|\z)}

  def initialize(app)
    @app = app
  end

  def call(env)
    return @app.call(env) unless PATH.match?(env['PATH_INFO'])
    return reject(404) unless ENV['XELASIGN_PREPARE_ENABLED'] == 'true'

    token = env['HTTP_AUTHORIZATION'].to_s[/\ABearer ([0-9a-f]{64})\z/, 1]
    digest = ENV['XELASIGN_PREPARE_SHA256'].to_s
    return reject(401) unless token && ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(token),
                                                                                   digest)

    if env['REQUEST_METHOD'] == 'POST'
      return reject(415) unless env['CONTENT_TYPE'].to_s.split(';').first == 'application/json'
      return reject(411) unless /\A\d+\z/.match?(env['CONTENT_LENGTH'])
      return reject(413) if env['CONTENT_LENGTH'].to_i > MAX_BODY
    end

    env[KEY] = true
    @app.call(env)
  end

  private

  def reject(status)
    [status, { 'cache-control' => 'private, no-store', 'content-type' => 'application/json' }, ['{}']]
  end
end
