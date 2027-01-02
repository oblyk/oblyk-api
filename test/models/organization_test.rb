# frozen_string_literal: true

require "test_helper"

class OrganizationTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @organization = organizations(:oblyk_orga)
  end

  test "valid organization" do
    assert_predicate @organization, :valid?
  end

  test "invalid without name" do
    @organization.name = nil

    assert_not @organization.valid?
    assert_predicate @organization.errors[:name], :present?
  end

  test "invalid without email" do
    @organization.email = nil

    assert_not @organization.valid?
    assert_predicate @organization.errors[:email], :present?
  end

  test "invalid with bad email format" do
    @organization.email = "bad-email"

    assert_not @organization.valid?
    assert_predicate @organization.errors[:email], :present?
  end

  test "invalid without api_usage_type" do
    @organization.api_usage_type = nil

    assert_not @organization.valid?
    assert_predicate @organization.errors[:api_usage_type], :present?
  end

  test "invalid with wrong api_usage_type" do
    @organization.api_usage_type = "wrong_type"

    assert_not @organization.valid?
    assert_predicate @organization.errors[:api_usage_type], :present?
  end

  test "name must be unique" do
    duplicate_organization = Organization.new(
      name: @organization.name,
      email: "other@mail.com",
      api_usage_type: "personal"
    )

    assert_not duplicate_organization.valid?
    assert_predicate duplicate_organization.errors[:name], :present?
  end

  test "has many users" do
    assert_operator @organization.users.count, :>=, 1
    assert_kind_of User, @organization.users.first
  end

  test "refresh_api_access_token! updates the token" do
    old_token = @organization.api_access_token
    @organization.refresh_api_access_token!

    assert_not_equal old_token, @organization.api_access_token
  end

  test "summary_to_json returns expected keys" do
    summary = @organization.summary_to_json

    assert_equal @organization.id, summary[:id]
    assert_equal @organization.name, summary[:name]
    assert_includes summary.keys, :slug_name
    assert_includes summary.keys, :api_usage_type
  end

  test "detail_to_json returns expected keys" do
    detail = @organization.detail_to_json

    assert_equal @organization.id, detail[:id]
    assert_includes detail.keys, :organization_users
    assert_includes detail.keys, :history
    assert_kind_of Array, detail[:organization_users]
  end

  test "sends email notification after create" do
    assert_enqueued_emails 1 do
      Organization.create!(
        name: "New Orga",
        email: "new@orga.com",
        api_usage_type: "personal"
      )
    end
  end

  test "from_access_token only accepts the exact key" do
    token = @organization.api_access_token

    assert_equal @organization, Organization.from_access_token(token)
    assert_nil Organization.from_access_token(token.upcase)
    assert_nil Organization.from_access_token("unknown")
    assert_nil Organization.from_access_token("")
    assert_nil Organization.from_access_token(nil)
  end

  test "a refreshed or deleted key stops working immediately, even in cache" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      old_token = @organization.api_access_token

      assert_equal @organization, Organization.from_access_token(old_token)
      assert_no_queries { Organization.from_access_token(old_token) }

      @organization.refresh_api_access_token!
      new_token = @organization.api_access_token

      assert_nil Organization.from_access_token(old_token)
      assert_equal @organization, Organization.from_access_token(new_token)

      @organization.destroy

      assert_nil Organization.from_access_token(new_token)
    end
  end

  test "third_party? depends on the environment, not on api_usage_type" do
    other = organizations(:public_orga)
    other.api_usage_type = "ecosystem"

    assert_not_predicate other, :third_party?

    with_internal_organizations(@organization) do
      assert_predicate other, :third_party?
      assert_not_predicate @organization, :third_party?
    end
  end

  test "the current organization is not shared between threads" do
    Current.organization = @organization

    assert_nil Thread.new { Current.organization }.value
  end
end
