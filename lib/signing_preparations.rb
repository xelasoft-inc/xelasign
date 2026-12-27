# frozen_string_literal: true

module SigningPreparations
  Invalid = Class.new(StandardError)
  Conflict = Class.new(StandardError)
  Unavailable = Class.new(StandardError)
  REQUEST_ID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
  MAX_PDF = 8.megabytes
  MAX_PAGES = 15
end
