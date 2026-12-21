# frozen_string_literal: true

require 'fiddle/import'

module Ecmo
  # LibUI exposes the native widget but no font property on text entries.
  # Only opt in for a recognized GTK 3 widget. Keep system defaults elsewhere.
  module EditorFont
    def self.apply(entry)
      return unless defined?(GTK)

      widget = ::LibUI.control_handle(entry.libui)
      widget = GTK.gtk_bin_get_child(widget) if GTK.g_type_check_instance_is_a(widget, GTK.gtk_bin_get_type).positive?
      return if GTK.g_type_check_instance_is_a(widget, GTK.gtk_text_view_get_type).zero?

      GTK.gtk_text_view_set_monospace(widget, 1)
    end

    if RUBY_PLATFORM.include?('linux')
      begin
        GTK = Module.new do
          extend Fiddle::Importer

          dlload 'libgtk-3.so.0'
          extern 'void* gtk_bin_get_child(void*)'
          extern 'size_t gtk_text_view_get_type()'
          extern 'size_t gtk_bin_get_type()'
          extern 'int g_type_check_instance_is_a(void*, size_t)'
          extern 'void gtk_text_view_set_monospace(void*, int)'
        end
      rescue Fiddle::DLError
        # An older GTK may lack gtk_text_view_set_monospace.
      end
    end
  end
end
