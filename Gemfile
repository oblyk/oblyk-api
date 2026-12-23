# frozen_string_literal: true

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby "3.4.13"

# Bundle edge Rails instead: gem 'rails', github: 'rails/rails'
gem "rails", "8.1.4.1"
# Use sqlite3 as the database for Active Record
gem "mysql2"
# Use Puma as the app server
gem "puma"
# Use Redis adapter to run Action Cable in production
gem "redis"
# Redis gem for cache
gem "hiredis"
# Use Active Model has_secure_password
gem "bcrypt"

# Keep connection pool under version 3.0 (delete this when upgrade to Rails 8.0.5)
gem "connection_pool"

# Convert Video (from .mov to .mp4 by example)
gem "streamio-ffmpeg"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Use Rack CORS for handling Cross-Origin Resource Sharing (CORS), making cross-origin AJAX possible
gem "jwt"
gem "rack-cors"

# Block and throttle abusive requests
gem "rack-attack"

# Addressable is an alternative implementation to the URI implementation
gem "addressable"

# Active storage validation
gem "activestorage-validator"

# Active Storage variant && Analyze image
gem "image_processing"
gem "ruby-vips"

# Analyze user agent
gem "useragent"

# Pagination
gem "kaminari"

# Sidekiq
gem "sidekiq"

# Track changes
gem "paper_trail"

# Simple Rest Client
gem "rest-client"

# Monitoring rails performance with RoR vs Wild
gem "rorvswild"

# Gem for export to csv
gem "csv"

# Gem for markdown
gem "redcarpet"

# Sitemap gem
gem "sitemap_generator"

# Dalli for memcached
gem "dalli"

# MeiliSearch
gem "meilisearch-rails"

# Brevo email sdk
gem "brevo"

# Generate PDF from html
gem "wicked_pdf"
gem "wkhtmltopdf-binary"

# Generate circular chart PDFs
gem "prawn"
gem "prawn-svg"
gem "prawn-emoji", require: "prawn/emoji"

# Generate QrCode
gem "rqrcode"

# Google Cloud storage
gem "google-cloud-storage", require: false

# Aws sdk s3 for Cloudflare R2 object storage
gem "aws-sdk-s3"

# A fast JSON parser and Object marshaller as a Ruby gem.
gem "oj"

# Zip gen
gem "rubyzip"

# Manage money with rails
gem "money-rails"

# Stripe (payment webhook)
gem "stripe"

# JSON API serializer https://github.com/jsonapi-serializer/jsonapi-serializer
gem "jsonapi-serializer"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[mingw mswin x64_mingw jruby]

group :development, :test do
  # Ruby static code analyzer
  gem "rubocop"
  gem "rubocop-capybara"
  gem "rubocop-faker"
  gem "rubocop-minitest"
  gem "rubocop-performance"
  gem "rubocop-rails"
  gem "rubocop-rails-omakase"
  # Call 'byebug' anywhere in the code to stop execution and get a debugger console
  gem "byebug", platforms: %i[mri mingw x64_mingw]
  # Small gem which causes rails console to open pry
  gem "pry-doc"
  gem "pry-rails"
end

group :development do
  gem "listen"
  # Spring speeds up development by keeping your application running in the background. Read more: https://github.com/rails/spring
  gem "spring"
  gem "spring-watcher-listen"

  # Open mail in browser rather than send real email
  gem "letter_opener"

  # Capistrano
  gem "capistrano"
  gem "capistrano3-puma"
  gem "capistrano-bundler"
  gem "capistrano-rails"
  gem "capistrano-rbenv"
  gem "capistrano-sidekiq"
  # Deployment whit ed25519
  gem "bcrypt_pbkdf"
  gem "ed25519"

  # Security vulnerability scanner
  gem "brakeman", require: false
  gem "bundler-audit", require: false
end

group :test do
  gem "minitest"
  gem "minitest-mock"
  # Test coverage : https://github.com/simplecov-ruby/simplecov
  gem "simplecov", require: false
end
