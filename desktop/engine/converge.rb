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

      repo = reviewed(request.fetch(:repository)) unless action == 'inspect'
      (connection || Connection.new(host)).open do |remote, target, key|
        identity = { target: target, key: key }
        raise Problem, 'SSH destination or host key changed. Inspect again.' if repo && identity != request[:identity]

        result = { identity: identity, health: Health.read(remote) }
        next result unless repo

        result.merge(run_entry(repo, request, remote))
      end
    end

    def self.run_entry(repo, request, remote)
      host, recipe = request.values_at(:host, :recipe)
      repo.materialize(host, recipe) do |file, nodes|
        job = new(remote, file, nodes)
        context = [repo.identity, host, recipe, request.fetch(:identity)]
        case request.fetch(:action)
        when 'preview' then job.preview(context)
        when 'apply' then job.apply(context, request[:plan])
        end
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

    def apply(context, expected)
      unless expected.is_a?(String) && expected == preview(context)[:plan]
        raise Problem, 'The plan changed. Inspect and preview again before applying.'
      end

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
