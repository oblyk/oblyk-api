# frozen_string_literal: true

module Embedded
  class UserSerializer < BaseSerializer
    include AttachmentsSerializerHelper

    attributes :id,
               :slug_name,
               :first_name,
               :full_name

    attribute :name, &:full_name

    def self.avatar_attachment(object)
      object.attachment_object(object.avatar)
    end

    def self.banner_attachment(object)
      object.attachment_object(object.banner)
    end
  end
end
