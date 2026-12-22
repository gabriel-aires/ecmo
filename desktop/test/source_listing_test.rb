# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../ui/source_listing'

class SourceListingTest < Minitest::Test
  def test_json_keys_strings_numbers_and_constants_have_distinct_colors
    listing = Ecmo::SourceListing.new('node.json', '{"name":"café","port":443,"enabled":true}')
    colors = listing.runs.to_h.fetch_values('"name"', '"café"', '443', 'true')
    assert_equal 4, colors.uniq.size
  end

  def test_multiline_tokens_tabs_blank_lines_and_utf8
    listing = Ecmo::SourceListing.new('a.rb', "# hello\r\n\r\n\tputs \"café\nworld\"\n")
    assert_equal "  1   # hello\n  2   \n  3       puts \"café\n  4   world\"", listing.runs.map(&:first).join
    assert_equal 4, listing.height
    assert_operator listing.runs.map(&:last).uniq.length, :>=, 3
  end

  def test_long_lines_keep_their_number
    source = "#{'あ' * 70}z\ntwo"
    listing = Ecmo::SourceListing.new('a.txt', source)
    assert_equal "  1   #{'あ' * 70}\n  ↳   z\n  2   two", listing.runs.map(&:first).join
    wide = Ecmo::SourceListing.new('a.txt', source, columns: Ecmo::SourceListing::MAX_COLUMNS)
    assert_equal 71, wide.width
    ruby = Ecmo::SourceListing.new('a.rb', "#{' ' * 68}value")
    assert_includes ruby.runs.map(&:first).join, '↳   value'
    assert_equal 2, wide.height
    assert_equal "  1   #{source.sub("\n", "\n  2   ")}", wide.runs.map(&:first).join
  end

  def test_wrapping_keeps_all_bytes_and_physical_line_numbers
    source = %({"name":"#{'café ' * 40}", "n":22}\n\n{}).freeze
    [1, 4, 7, 70, 2000].each do |width|
      listing = Ecmo::SourceListing.new('node.json', source, columns: width)
      rows = listing.runs.map(&:first).join.lines(chomp: true)
      assert_equal %w[1 2 3], rows.map { |row| row[0, 3].strip } - ['↳']
      reconstructed = rows.map { |row| row.start_with?('  ↳') ? row[6..] : "\n#{row[6..]}" }.join
      assert_equal "\n#{source}", reconstructed
      assert_operator listing.width, :<=, width
    end
  end

  def test_invalid_widths_cannot_stall_wrapping_or_exceed_the_canvas
    [0, -1, 1.5, 2001].each do |width|
      assert_raises(ArgumentError) { Ecmo::SourceListing.new('a.rb', 'x', columns: width) }
    end
  end

  def test_no_silent_truncation
    ["\n" * 901, 'a' * 32_769].each do |source|
      assert_equal Ecmo::SourceListing::LIMIT, Ecmo::SourceListing.new('a.rb', source).runs.first.first
    end
    json = "[#{(['12'] * 1300).join(',')}]"
    listing = Ecmo::SourceListing.new('a.json', json)
    assert_equal json, listing.runs.map(&:first).join.gsub(/^.{6}|\n/, '')
  end
end
