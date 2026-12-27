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

  context 'with a private preparation' do
    let(:api_headers) { { 'X-Auth-Token' => user.access_token.token } }
    let(:submission) { SigningPreparation.find_by!(request_id: input[:request_id]).submission }
    let(:url) { "/api/submissions/#{submission.id}" }

    before { post endpoint, params: input, headers:, as: :json }

    it 'keeps expired links expired when an API user clears or extends the deadline' do
      expiry = submission.expire_at
      travel_to(expiry + 1.minute) do
        [nil, 1.day.from_now.iso8601].each do |value|
          put url, params: { submission: { expire_at: value } }, headers: api_headers, as: :json
          expect(response).to have_http_status(:forbidden)
          expect(submission.reload.expire_at).to eq(expiry)
        end
        expect(submission).to be_expired
        post endpoint, params: input, headers:, as: :json
        expect(response).to have_http_status(:conflict)
      end
    end

    it 'allows revocation and refuses both API archive aliases and dashboard restore' do
      put url, params: { archived: true }, headers: api_headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(submission.reload.archived_at).to be_present
      [{ archived: false }, { archived_at: 'false' }].each do |attrs|
        put url, params: attrs, headers: api_headers, as: :json
        expect(response).to have_http_status(:forbidden)
      end
      sign_in user
      post submission_unarchive_index_path(submission)
      expect(response).to have_http_status(:forbidden)
      expect(submission.reload.archived_at).to be_present
    end

    it 'preserves revocation when the template is restored' do
      template = submission.template
      template.update!(archived_at: Time.current)
      template.update!(archived_at: nil)
      expect(submission.reload.archived_at).to be_present
      expect(submission.update(archived_at: nil)).to be(false)
      expect(submission.reload.update(expire_at: nil)).to be(false)
    end
  end
end
