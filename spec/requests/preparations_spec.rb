# frozen_string_literal: true

describe 'Private document preparation' do
  let(:user) { create(:user) }
  let(:token) { SecureRandom.hex(32) }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }
  let(:endpoint) { '/api/preparations' }
  let(:input) do
    doc = HexaPDF::Document.new
    doc.pages.add
    data = StringIO.new(''.b)
    doc.write(data)
    { request_id: SecureRandom.uuid, name: 'Example', pdf_base64: Base64.strict_encode64(data.string),
      signers: [{ name: 'Test', role: 'Buyer', email: 'buyer@example.org' }],
      fields: [{ role: 'Buyer', page: 1, x: 0.1, y: 0.2, w: 0.3, h: 0.1 }] }
  end

  around do |example|
    config = { 'XELASIGN_PREPARE_ENABLED' => 'true', 'XELASIGN_PREPARE_SHA256' => Digest::SHA256.hexdigest(token),
               'XELASIGN_PREPARE_ORIGIN' => 'https://fixture.invalid', 'VIPS_BLOCK_UNTRUSTED' => '1' }
    saved = ENV.to_h.slice(*config.keys, 'XELASIGN_PREPARE_USER_ID', 'XELASIGN_PREPARE_ACCOUNT_ID')
    ENV.update(config)
    example.run
  ensure
    (config.keys + %w[XELASIGN_PREPARE_USER_ID XELASIGN_PREPARE_ACCOUNT_ID]).each { |k| ENV[k] = saved[k] }
  end

  before do
    ENV['XELASIGN_PREPARE_USER_ID'] = user.id.to_s
    ENV['XELASIGN_PREPARE_ACCOUNT_ID'] = user.account_id.to_s
    allow(Docuseal).to receive(:default_url_options).and_return(host: 'fixture.invalid', protocol: 'https')
  end

  it 'denies ordinary credentials and defaults to disabled' do
    post endpoint, params: input, as: :json, headers: { 'X-Auth-Token' => user.access_token.token }
    expect(response).to have_http_status(:unauthorized)
    ENV.delete('XELASIGN_PREPARE_ENABLED')
    post endpoint, params: input, headers:, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it 'rejects completion or delivery inputs without storing documents' do
    expect do
      post endpoint, params: input.merge(send_email: true), headers:, as: :json
    end.not_to change(Template, :count)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it 'issues unsent links once, conceals links in status and refuses changed retries' do
    post endpoint, params: input, headers:, as: :json
    expect(response).to have_http_status(:created)
    first = response.parsed_body
    expect(first['signers'].first['url']).to start_with('https://fixture.invalid/s/')
    expect(SendSubmitterInvitationEmailJob.jobs).to be_empty
    expect do
      post endpoint, params: input, headers:, as: :json
    end.not_to change(Submission, :count)
    expect(response.parsed_body).to eq(first)
    get "#{endpoint}/#{input[:request_id]}", headers: headers
    expect(response.parsed_body['signers'].first).not_to have_key('url')
    post endpoint, params: input.merge(name: 'Other'), headers:, as: :json
    expect(response).to have_http_status(:conflict)
  end
end
