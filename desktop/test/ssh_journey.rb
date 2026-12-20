# frozen_string_literal: true

# Opt-in. Only run on two disposable hosts with dedicated test accounts.
require 'tmpdir'
require_relative '../ui/workspace'

abort 'Pass two disposable SSH aliases and set ECMO_DISPOSABLE_LAB=yes.' unless
  ENV['ECMO_DISPOSABLE_LAB'] == 'yes' && ARGV.uniq.size == 2 && ARGV.size == 2 &&
  ARGV.all? { |name| Ecmo::HOST_NAME.match?(name) }

def step(workspace, action, failure: nil)
  thread = workspace.start(action)
  raise "Disabled #{action}" unless thread

  thread.join
  workspace.poll
  puts "#{workspace.host} · #{action} · #{workspace.message}"
  if failure
    raise 'Unexpected failure mode' unless workspace.message.include?(failure)
  else
    raise 'Action failed' unless workspace.identity
  end
end

def commit(path)
  Ecmo::Repository.git(path, 'add', '--', 'hosts')
  Ecmo::Repository.git(path, '-c', 'user.name=Lab', '-c', 'user.email=lab@localhost', 'commit', '-m', 'Custom recipe')
end

Dir.mktmpdir('ecmo-journey-') do |dir|
  ENV['ECMO_DATA_DIR'] = File.join(dir, 'state')
  path = File.join(dir, 'infra')
  Dir.mkdir(path)
  ui = Ecmo::Workspace.new(ARGV.first)
  begin
    ui.create(path, ARGV.join(','))
    node = JSON.parse(ui.repository.parameters(ARGV.first))
    node['roles'] = ['identity']
    node['settings']['identity']['label'] = 'Edge'
    node['tasks']['staging']['name'] = 'ecmo-imports'
    node['tasks']['staging']['mode'] = '0750'
    ui.save_parameters("#{JSON.pretty_generate(node)}\n")
    entry = File.join(path, 'hosts', ARGV.first, 'custom.rb')
    File.write(entry, <<~RECIPE)
      directory 'ecmo-journey' do
        mode '0700'
        verify 'test "$(stat -c %a ecmo-journey)" = 700'
      end
    RECIPE
    commit(path)
    ui.open_repository(path)
    ui.trust
    step(ui, :inspect)
    ui.choose('custom.rb')
    step(ui, :preview)
    raise 'Start with a fresh test directory' unless ui.enabled?(:apply)

    File.write(entry, "#{File.read(entry)}# A new revision\n")
    commit(path)
    step(ui, :apply, failure: 'Repository changed')
    ui.open_repository(path)
    raise 'Unexpected trust' if ui.trusted?

    ui.trust
    step(ui, :inspect)
    ui.choose('custom.rb')
    step(ui, :preview)
    step(ui, :apply)
    step(ui, :preview)
    raise 'Custom recipe failed to converge' if ui.enabled?(:apply)

    ARGV.each do |host|
      ui.select_host(host)
      step(ui, :inspect)
      step(ui, :preview)
      step(ui, :apply) if ui.enabled?(:apply)
      step(ui, :preview)
      raise 'Default recipe failed to converge' if ui.enabled?(:apply)
      next unless host == ARGV.first

      ui.choose('staging.rb')
      step(ui, :preview)
      step(ui, :apply) if ui.enabled?(:apply)
      step(ui, :preview)
      raise 'Host task failed to converge' if ui.enabled?(:apply)
    end
  ensure
    ui.close
  end
end
