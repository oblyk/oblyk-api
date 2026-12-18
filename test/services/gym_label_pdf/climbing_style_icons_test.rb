# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class ClimbingStyleIconsTest < ActiveSupport::TestCase
    test "every climbing style has an icon and a label in each locale" do
      assert_equal ClimbingStyle::STYLE_LIST.sort, ClimbingStyleIcons::PATHS.keys.sort

      %i[fr en].each do |locale|
        ClimbingStyle::STYLE_LIST.each do |style|
          assert I18n.exists?("climbing_style.#{style}", locale), "#{locale} label of #{style} is missing"
        end
      end
    end
  end
end
