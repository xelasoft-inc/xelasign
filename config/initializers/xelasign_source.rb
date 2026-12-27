# frozen_string_literal: true

if Rails.env.production? && !ENV['XELASIGN_SOURCE_REVISION'].to_s.match?(/\A[0-9a-f]{40}\z/)
  raise ArgumentError, 'Set XELASIGN_SOURCE_REVISION to the published build commit'
end
