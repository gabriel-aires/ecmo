# frozen_string_literal: true

module Ecmo
  # Translate workspace outcomes to bounded local history. Never log a
  # request payload, a plan token or the output of a remote command.
  module Activity
    ACTIONS = { inspect: 'Inspect', preview: 'Preview', apply: 'Apply' }.freeze

    private

    def unconfirmed_apply?
      events.first&.last == Store::UNCONFIRMED
    end

    def outcome(action)
      return "Verified #{target}." if action == :inspect
      return 'No changes needed.' if changes.empty?

      summary = changes.tally.map { |type, count| "#{count} × #{type}" }.join(', ')
      "#{action == :preview ? 'Planned' : 'Applied'} on #{host}: #{summary[0, 95]}"
    end

    def log_action(action, text)
      path = repository&.path
      @store.remember(path, host)
      @store.record(path: path, host: host, action: ACTIONS.fetch(action),
                    recipe: action == :inspect ? '' : recipe, revision: repository&.revision.to_s, message: text)
    end

    def record(action)
      action == :apply ? @store.finish_apply(@apply_id, message) : log_action(action, message)
      @events = @store.history(repository&.path, host)
    rescue Sequel::Error
      @message = "#{message} Activity could not be saved."
    end
  end
end
