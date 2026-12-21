# frozen_string_literal: true

require_relative 'host_info'
require_relative 'activity'
require_relative '../engine/client'
require_relative '../engine/store'
require_relative '../engine/scaffold'

module Ecmo
  # Presentation model for one selected alias and at most one running action.
  class Workspace
    include HostInfo
    include Activity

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
      path = saved[:path]
      open_repository(path) if path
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
      return unless repository_idle?

      Scaffold.add_host(repository.path, host, available: repository.files.keys)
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

    def repository_open?
      !repository.nil?
    end

    def trusted?
      return false unless repository_open?

      @store.trusted?(repository)
    end

    def trust
      return unless repository_idle?
      unless Repository.new(repository.path).identity == repository.identity
        raise Problem, 'HEAD changed during review. Reload and review the new revision.'
      end

      @store.trust(repository)
      clear_recipe_result
      @message = identity ? 'Commit trusted. Preview changes before applying.' : 'Commit trusted. Inspect a host first.'
    end

    def revoke
      return unless repository_idle?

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

    def entry_path
      "hosts/#{host}/#{recipe}" if recipe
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
      clear_recipe_result
      @message = 'Recipe selected. Preview changes before applying.'
    end

    # A render can share one trust read. Starting an action always checks again.
    def available_actions(trusted: trusted?)
      return [] if busy

      actions = []
      actions << :inspect if HOST_NAME.match?(host)
      return actions unless recipe && identity && trusted

      actions << :preview
      actions << :apply if @plan
      actions
    end

    def enabled?(action)
      available_actions.include?(action)
    end

    def start(action)
      return unless enabled?(action)

      request = { action: action.to_s, host: host, identity: identity,
                  repository: repository&.identity, recipe: recipe, plan: @plan }
      clear_recipe_result
      @apply_id = log_action(action, Store::UNCONFIRMED, status: 'Unconfirmed') if action == :apply
      @message = { inspect: 'Inspecting', preview: 'Previewing', apply: 'Applying' }.fetch(action) + " on #{host}…"
      @busy = action
      @started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
      Thread.new do
        @results << @client.request(request)
      rescue StandardError
        @results << { error: 'Worker stopped. Inspect again to confirm the host state.' }
      end
    rescue Sequel::Error
      reset
      @message = 'Nothing started. Check local storage, then inspect and preview again.'
      nil
    end

    def poll
      return false if @results.empty?

      result = @results.pop
      action = busy
      @busy = nil
      reset
      @message = result[:error] || accept_result(action, result)
      @message = "#{message} Check host state before retrying." if action == :apply && result[:error]
      record(action, failed: !result[:error].nil?)
      true
    end

    def previewed?
      !@plan.nil?
    end

    def target
      identity&.fetch(:target)
    end

    def close
      @store.close
    end

    private

    def repository_idle?
      repository_open? && !busy
    end

    def accept_result(action, result)
      @identity, @health, @changes, @details = result.values_at(:identity, :health, :changes, :details)
      @plan = result[:plan] if action == :preview
      outcome(action)
    end

    def guidance
      return 'Select an SSH alias or open a local IaC repository.' if host.empty?
      return Store::UNCONFIRMED if unconfirmed_apply?
      return 'Review this commit in Source before previewing any recipe.' if repository && !trusted?
      return 'No recipes for this alias. Choose Host → Add to repository.' if repository && !recipe

      'Choose Inspect to check this host.'
    end

    def reset
      @identity = @health = nil
      clear_recipe_result
    end

    def clear_recipe_result
      @plan = @changes = @details = nil
    end

    def load_repository(repo)
      @repository = repo
      names = repo.hosts
      select_host(names.include?(host) ? host : names.first)
      @store.remember(repo.path, host)
    end
  end
end
