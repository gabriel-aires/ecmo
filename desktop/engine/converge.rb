# frozen_string_literal: true

require_relative 'change_set'
require_relative 'connection'
require_relative 'repository'
require_relative 'store'
require_relative 'health'
require_relative 'recipe_runner'

module Ecmo
  # Bind one reviewed recipe to one verified destination and one plan.
  class Converge
    def self.call(request, connection: nil)
      action, host = request.values_at(:action, :host)
      raise Problem, 'Unknown action.' unless %w[inspect preview apply].include?(action)

      recipe = action != 'inspect'
      reviewed(request.fetch(:repository)) if recipe
      (connection || Connection.new(host)).open do |remote, target, key|
        identity = { target: target, key: key }
        raise Problem, 'SSH destination or host key changed. Inspect again.' if recipe && identity != request[:identity]

        result = { identity: identity, health: Health.read(remote) }
        next result unless recipe

        result.merge(run_entry(request, remote))
      end
    end

    def self.run_entry(request, remote)
      context = request.fetch_values(:repository, :host, :recipe, :identity)
      if request[:action] == 'apply' && !request[:plan].is_a?(String)
        raise Problem, 'Preview the recipe before applying.'
      end

      preview = with_snapshot(request, remote) { |job| job.preview(context) }
      return preview if request[:action] == 'preview'

      unless request[:plan] == preview[:plan]
        raise Problem, 'The plan changed. Inspect and preview again before applying.'
      end

      with_snapshot(request, remote, &:execute)
    end

    # A connection or dry run can take minutes. Recheck the checkout and
    # approval after each wait and never execute a dry run's working files.
    def self.with_snapshot(request, remote)
      repo = reviewed(request.fetch(:repository))
      repo.materialize(request.fetch(:host), request.fetch(:recipe)) do |file, nodes|
        yield new(remote, file, nodes)
      end
    end

    def self.reviewed(identity)
      repo = Repository.new(identity.fetch(:path))
      store = Store.new
      unless repo.identity == identity && store.trusted?(repo)
        raise Problem, 'Repository changed or trust revoked. Reload and review the commit.'
      end

      repo
    ensure
      store&.close
    end

    def initialize(remote, file, nodes)
      @remote = remote
      @file = file
      @nodes = nodes
    end

    def preview(context)
      changes = run(preview: true)
      changes.summary.merge(plan: changes.plan_for(context))
    end

    def execute
      run(preview: false).summary
    end

    private

    def run(preview:)
      changes = ChangeSet.new
      run_recipe(changes, preview)
      changes
    rescue SyntaxError, LoadError
      raise Problem, 'Cannot load the recipe. Check Ruby syntax and required libraries.'
    rescue JSON::ParserError
      raise Problem, 'Invalid node.json. Use a JSON object with non-secret parameters.'
    rescue Itamae::Recipe::NotFoundError
      raise Problem, 'A recipe include is missing. Check paths in the reviewed commit.'
    rescue Timeout::Error, Net::SSH::Exception, Problem
      raise
    rescue StandardError, SystemExit
      raise Problem, 'Itamae failed. Check resources, permissions and verification. Inspect before retrying.'
    end

    def run_recipe(changes, preview)
      RecipeRunner.open(@remote, preview: preview, nodes: @nodes) do |runner|
        runner.handler.register_instance(changes)
        Dir.chdir(File.dirname(@file)) do
          runner.load_recipes([@file])
          runner.run
        end
      end
    end
  end
end
