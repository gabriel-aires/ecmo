$ErrorActionPreference = 'Stop'
$archive = 'dist/ecmo-desktop-windows-x86_64.zip'
$tar = Join-Path ([Environment]::SystemDirectory) 'tar.exe'
& $tar -a -cf $archive -C build ecmo-desktop
if ($LASTEXITCODE) { throw 'Archive failed' }

$dest = Join-Path $env:RUNNER_TEMP 'ECMO extracted'
New-Item -ItemType Directory -Path $dest | Out-Null
& $tar -xf $archive -C $dest
if ($LASTEXITCODE) { throw 'Extraction failed' }

$launcher = Join-Path $dest 'ecmo-desktop\ecmo-desktop.exe'
$env:LIBUIDIR = 'C:\invalid'
$env:RUBYOPT = '-rmissing'
$check = Start-Process -FilePath $launcher -ArgumentList '--check' -Wait -PassThru -NoNewWindow
if ($check.ExitCode -ne 0) { throw "Self-check exited $($check.ExitCode)" }
$bad = Start-Process -FilePath $launcher -ArgumentList '-e' -Wait -PassThru -NoNewWindow
if ($bad.ExitCode -ne 2) { throw 'Unexpected command line accepted' }
