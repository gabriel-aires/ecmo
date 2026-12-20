# frozen_string_literal: true

require_relative 'host_info'
require_relative '../engine/client'
require_relative '../engine/store'
require_relative '../engine/scaffold'

module Ecmo
  # Presentation model for one selected alias and at most one running action.
  class Workspace
    include HostInfo

    ACTIONS = { inspect: 'Inspect', preview: 'Preview', apply: 'Apply' }.freeze
    attr_reader :host, :repository, :recipe, :message, :busy, :health, :identity, :changes, :events, :details

    def initialize(host = '', store: Store.new, client: Client.new)
      @store = store
      @client = client
      @results = Queue.new
      @saved_hosts = store.saved_hosts
      saved = store.preferences
      @host = ''
      @aliases = aliases
      select_host(host.empty? ? saved[:host].to_s : host)
      open_repository(saved[:path]) if saved[:path]
    rescue Problem => e
      @message = e.message
    end

    def open_repository(path)
      return if busy

      load_repository(Repository.new(path))
    end

    def create(path, names)
      return if busy

      load_repository(Scaffold.create(path, names.split(/[\s,]+/).reject(&:empty?)))
    end

    def add_host
      return if busy || !repository

      starters = %w[helpers.rb backups/default.rb identity/default.rb identity/templates/identity.erb].all? do |name|
        repository.files.key?("roles/#{name}")
      end
      Scaffold.add_host(repository.path, host, starter: starters)
      @message = "Created hosts/#{host}/. Review and commit the new files in Git, then reload."
    end

    def pinned?(name = host)
      @saved_hosts.include?(name)
    end

    def save_parameters(text)
      return if busy || !recipe

      repository.save_parameters(host, text)
      reset
      @message = 'Draft written. Commit node.json with Git and reload. Only committed parameters run.'
    end

    def toggle_pin
      return if busy

      pinned? ? @store.forget_host(host) : @store.save_host(host)
      @saved_hosts = @store.saved_hosts
      @message = pinned? ? 'Pinned on this workstation.' : 'Unpinned. SSH and Git entries are unchanged.'
    end

    def close_repository
      return if busy

      @repository = nil
      @store.remember(nil, host)
      select_host(host)
    end

    def trusted?
      !repository.nil? && @store.trusted?(repository)
    end

    def trust
      return if busy || !repository
      unless Repository.new(repository.path).identity == repository.identity
        raise Problem, 'HEAD changed during review. Reload and review the new revision.'
      end

      @store.trust(repository)
      @message = 'Commit trusted for this repository. Inspect a host, then preview.'
    end

    def revoke
      return if busy || !repository

      @store.revoke(repository.path)
      reset
      @message = 'Trust removed. Review this commit before running recipes.'
    end

    def hosts
      (@saved_hosts + Array(repository&.hosts) + @aliases).uniq
    end

    def recipes
      repository ? repository.recipes(host) : []
    end

    def select_host(name)
      return if busy

      @host = name
      reset
      @recipe = recipes.first
      @events = @store.history(repository&.path, host)
      @message = guidance
    end

    def choose(name)
      return if busy || !recipes.include?(name) || name == recipe

      @recipe = name
      @plan = @changes = @details = nil
      @message = 'Recipe selected. Preview changes before applying.'
    end

    def enabled?(action)
      return false if busy

      return HOST_NAME.match?(host) if action == :inspect
      return false unless ready_for_recipe?

      case action
      when :preview then true
      when :apply then !@plan.nil?
      else false
      end
    end

    def start(action)
      return unless enabled?(action)

      request = { action: action.to_s, host: host, identity: identity,
                  repository: repository&.identity, recipe: recipe, plan: @plan }
      @plan = @changes = @details = nil
      @message = { inspect: 'Inspecting', preview: 'Previewing', apply: 'Applying' }.fetch(action) + " on #{host}…"
      @busy = action
      Thread.new do
        @results << @client.request(request)
      rescue StandardError
        @results << { error: 'Worker stopped. Inspect again to confirm the host state.' }
      end
    end

    def poll
      return false if @results.empty?

      result = @results.pop
      action = busy
      @busy = nil
      reset
      if result[:error]
        @message = result[:error]
      else
        @identity, @health, @changes = result.values_at(:identity, :health, :changes)
        @details = result[:details]
        @plan = result[:plan] if action == :preview
        @message = outcome(action)
      end
      record(action)
      true
    end

    def target
      identity&.fetch(:target)
    end

    def close
      @store.close
    end

    private

    def ready_for_recipe?
      trusted? && recipe && identity
    end

    def guidance
      return 'Select an SSH alias or open a local IaC repository.' if host.empty?
      return 'Review this commit in Source before previewing any recipe.' if repository && !trusted?
      return 'No recipes for this alias. Choose Host → Add to repository.' if repository && !recipe

      'Choose Inspect to check this host.'
    end

    def reset
      @identity = @health = @plan = @changes = @details = nil
    end

    def load_repository(repo)
      @repository = repo
      select_host(repo.hosts.include?(host) ? host : repo.hosts.first)
      @store.remember(repo.path, host)
    end

    def outcome(action)
      return "Verified #{target}." if action == :inspect
      return 'No changes needed.' if changes.empty?

      summary = changes.tally.map { |type, count| "#{count} × #{type}" }.join(', ')
      "#{action == :preview ? 'Planned' : 'Applied'} on #{host}: #{summary[0, 95]}"
    end

    def record(action)
      path = repository&.path
      @store.remember(path, host)
      @store.record(path: path, host: host, action: ACTIONS.fetch(action),
                    recipe: action == :inspect ? '' : recipe, revision: repository&.revision.to_s, message: message)
      @events = @store.history(path, host)
    rescue Sequel::Error
      @message = "#{message} Activity could not be saved."
    end
  end
end
