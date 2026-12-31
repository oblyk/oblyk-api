# frozen_string_literal: true

require "test_helper"

class WebUrlValidatableTest < ActiveSupport::TestCase
  RECORDS = {
    url: -> { [ links(:link_1), guide_book_webs(:guide_book_web_1), place_of_sales(:one) ] },
    web_site: -> { [ gyms(:my_gym) ] },
    website: -> { [ Organization.first ] }
  }.freeze

  test "refuses an address that is not a web page" do
    [ "javascript:alert(1)", " JavaScript:alert(1)", "java\nscript:alert(1)", "data:text/html,x", "vbscript:x" ].each do |url|
      each_record do |record, column|
        record.public_send("#{column}=", url)

        assert_predicate record, :invalid?, "#{record.class} #{url.inspect}"
        assert_includes record.errors.attribute_names, column
      end
    end
  end

  test "accepts web addresses, with or without protocol" do
    [ "https://oblyk.org/a?b=c:d", "HTTP://oblyk.org", "www.oblyk.org", "oblyk.org/topo:1" ].each do |url|
      each_record do |record, column|
        record.public_send("#{column}=", url)
        record.valid?

        assert_not_includes record.errors.attribute_names, column, "#{record.class} #{url.inspect}"
      end
    end
  end

  test "does not prevent the update of a record already saved with a wrong address" do
    link = links(:link_1)
    link.update_column :url, "javascript:alert(1)"

    assert link.reload.update(name: "New name")
  end

  private

  def each_record
    RECORDS.each { |column, records| instance_exec(&records).each { |record| yield record, column } }
  end
end
