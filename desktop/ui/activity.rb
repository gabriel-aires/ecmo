# frozen_string_literal: true

module Ecmo
  # Translate workspace outcomes to bounded local history. Never log a
  # request payload, a plan token or the output of a remote command.
  module Activity
    ACTIONS = { inspect: 'Inspect', preview: 'Preview', apply: 'Apply' }.freeze

    private

    def unconfirmed_apply?
      events.first&.message == Store::UNCONFIRMED
    end

    def outcome(action, error)
      return ['Failed', "#{error} Check host state before retrying."] if error && action == :apply
      return ['Failed', error] if error
      return ['Verified', "Verified #{target}."] if action == :inspect
      return ['No changes', 'No changes needed.'] if changes.empty?

      status = action == :preview ? 'Planned' : 'Applied'
      [status, "#{status} on #{host}: #{change_summary}"]
    end

    def change_summary
      changes.tally.map { |type, count| "#{count} × #{type}" }.join(', ')[0, 95]
    end

    def log_action(action, text, **metrics)
      path = repository&.path
      @store.remember(path, host)
      @store.record(path: path, host: host, action: ACTIONS.fetch(action),
                    recipe: action == :inspect ? '' : recipe, revision: repository&.revision.to_s,
                    message: text, **metrics)
    end

    def begin_apply
      pending = log_action(:apply, Store::UNCONFIRMED, status: 'Unconfirmed')
      @apply_id = pending.id
      @events = [pending, *events].first(Store::HISTORY_LIMIT)
    end

    def record(action, error)
      status, @message = outcome(action, error)
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - @started_at
      metrics = { status: status, duration_ms: elapsed }
      if action == :apply
        @store.finish_apply(@apply_id, message, **metrics)
      else
        log_action(action, message, **metrics)
      end
      @events = @store.history(repository&.path, host)
    rescue Sequel::Error
      @message = "#{message} Activity could not be saved."
    end
  end
end
