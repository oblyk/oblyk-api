# frozen_string_literal: true

# Refuses the addresses that are not web pages (`javascript:`, `data:`…): they are displayed as links.
# An address without protocol is accepted. Only checked when it changes, so that older records can still be updated.
module WebUrlValidatable
  extend ActiveSupport::Concern

  WEB_URL = %r{\A\s*(https?:|[^:&]*([/?#]|\z))}i

  class_methods do
    def validates_web_url(column)
      validates column, format: { with: WEB_URL }, allow_blank: true, if: :"#{column}_changed?"
    end
  end
end
