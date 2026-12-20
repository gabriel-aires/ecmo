$ErrorActionPreference = 'Stop'
$env:ECMO_DATA_DIR = Join-Path $env:RUNNER_TEMP 'ECMO state'
$check = 'require_relative "engine/store"; Ecmo::Store.new.close'
# Pipe static Ruby to avoid quoting differences across PowerShell versions.
$check | bundle exec ruby
if ($LASTEXITCODE) { throw 'Cannot create private state' }
$check | bundle exec ruby
if ($LASTEXITCODE) { throw 'Cannot reopen private state' }

icacls $env:ECMO_DATA_DIR /grant '*S-1-1-0:(R)'
if ($LASTEXITCODE) { throw 'Could not prepare ACL test' }
$negative = @'
require_relative 'engine/store'
begin
  Ecmo::Store.new.close
  abort 'Shared state accepted'
rescue Ecmo::Problem => error
  raise unless error.message.include?('private Windows storage')
end
'@
$negative | bundle exec ruby
if ($LASTEXITCODE) { throw 'ACL refusal test failed' }
