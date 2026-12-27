# frozen_string_literal: true

require 'securerandom'
require 'digest'
require 'rack/test'

origin = 'https://example.invalid'
abort unless ENV.fetch('APP_URL') == origin && ENV.fetch('DATABASE_HOST') == '/pgsocket' &&
             ENV.fetch('DATABASE_NAME') == 'smoke' && ENV.fetch('RUN_MIGRATIONS') == 'false' &&
             File.readlines('/proc/net/route').one? && Process.uid == 2000
token = SecureRandom.hex(32)
ENV.update('XELASIGN_PREPARE_ENABLED' => 'true', 'XELASIGN_PREPARE_ORIGIN' => origin,
           'XELASIGN_PREPARE_SHA256' => Digest::SHA256.hexdigest(token))
require '/app/config/environment'
require 'sidekiq/testing'

Sidekiq.testing!(:fake)
ActionMailer::Base.delivery_method = :test
abort unless Rails.env.production? && ActiveRecord::Base.connection.select_value('SELECT current_database()') == 'smoke'
abort if ActiveRecord::Base.connection_pool.migration_context.needs_migration? || Account.exists?

account = Account.create!(name: 'Fixture', locale: 'en-US', timezone: 'UTC')
operator = User.create!(account:, email: 'test@example.org', password: SecureRandom.hex(20),
                        first_name: 'Test', last_name: 'Only')
ENV.update('XELASIGN_PREPARE_USER_ID' => operator.id.to_s, 'XELASIGN_PREPARE_ACCOUNT_ID' => account.id.to_s)
pdf = HexaPDF::Document.new
pdf.pages.add
payload = { request_id: SecureRandom.uuid, name: 'Example', pdf_base64: Base64.strict_encode64(pdf.write_to_string),
            signers: [{ name: 'Test', role: 'Buyer', email: 'buyer@example.org' }],
            fields: [{ role: 'Buyer', page: 1, x: 0.1, y: 0.2, w: 0.3, h: 0.1 }] }
client = Rack::Test::Session.new(Rails.application)
client.header('Authorization', "Bearer #{token}")
client.header('Accept', 'application/json')
client.header('Content-Type', 'application/json')
Sidekiq::Job.clear_all
original = nil
[201, 200].each do |status|
  response = client.post("#{origin}/api/preparations", JSON.generate(payload))
  abort "unexpected HTTP #{response.status}" unless response.status == status
  data = JSON.parse(response.body)
  abort unless data.dig('signers', 0, 'url').start_with?("#{origin}/s/") && data['status'] == 'pending'
  original ||= data
  abort unless data == original
end
abort unless SigningPreparation.count == 1 && Submission.count == 1 && Submitter.sole.sent_at.nil?
abort unless ActionMailer::Base.deliveries.empty? && Sidekiq::Job.jobs.empty?

puts 'PASS production image boot, migration, preparation and replay without delivery'
