# frozen_string_literal: true

require 'rouge'

module Ecmo
  # Bound layout work independently of Git's file limit. Number physical
  # lines once, even when a token spans lines or a long line wraps.
  class SourceListing
    LANGUAGES = { '.rb' => 'ruby', '.erb' => 'erb', '.json' => 'json' }.freeze
    LIMIT = 'Large file. Open Plain text or Edit JSON for the full file.'
    WRAPPED_COLUMNS = 70
    MAX_COLUMNS = 2000
    INK = '#202d42'
    MUTED = '#596c80'
    PALETTE = {
      'Comment' => MUTED, 'Keyword' => '#8037a2', 'Operator' => '#9b3154',
      'Literal.String' => '#066451', 'Literal.Number' => '#994318',
      'Name.Constant' => '#944220', 'Name.Builtin' => '#1656ac', 'Name' => '#164991'
    }.freeze

    attr_reader :runs, :height, :width

    def initialize(path, source, columns: WRAPPED_COLUMNS)
      raise ArgumentError, 'Invalid line width' unless columns.is_a?(Integer) && columns.between?(1, MAX_COLUMNS)

      @runs = []
      @height = @width = @column = @number = 0
      @limit = columns
      catch(:oversized) do
        throw :oversized if source.bytesize > 32_768
        text = source.gsub("\r\n", "\n").tr("\r", '␍')
        tokenize(path, text).each { |token, part| append(part, color(token)) }
        return
      end
      @runs = [[LIMIT, INK]]
      @height = 1
      @width = LIMIT.length
    end

    private

    def tokenize(path, text)
      language = LANGUAGES.fetch(File.extname(path.to_s), 'plaintext')
      tokens = Rouge::Lexer.find(language).new.lex(text).take(2501)
      return tokens if tokens.length <= 2500 && tokens.map(&:last).join == text

      [[nil, text]]
    rescue StandardError
      [[nil, text]]
    end

    def color(token)
      name = token&.qualname.to_s
      PALETTE.each { |key, ink| return ink if name.start_with?(key) }
      INK
    end

    def append(part, ink)
      part.gsub("\t", '    ').each_line do |line|
        if @column.zero?
          @number += 1
          start_line(@number.to_s)
        end
        write(line.chomp, ink)
        @column = 0 if line.end_with?("\n")
      end
    end

    def start_line(prefix)
      @height += 1
      throw :oversized if @height > 900

      separator = "\n" if @height > 1
      @runs << ["#{separator}#{prefix.rjust(3)}   ", MUTED]
      @column = 0
    end

    def write(text, ink)
      until text.empty?
        length = text.length
        remaining = @limit - @column
        # Keep short tokens together. Split longer ones across as many rows as needed.
        start_line('↳') if remaining.zero? || (length <= @limit && length > remaining)
        fragment = text.slice!(0, @limit - @column)
        @runs << [fragment, ink]
        @column += fragment.length
        @width = [@width, @column].max
      end
    end
  end
end
