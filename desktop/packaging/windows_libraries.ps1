# Read the build Ruby's module list after exercising all native dependencies.
param([int]$BuildProcess, [string]$Destination)
$ErrorActionPreference = 'Stop'
# Ruby setup uses a junction on hosted runners. Windows reports the physical
# path for both the executable and its modules, while RbConfig uses the alias.
$builder = Get-Process -Id $BuildProcess
$ruby = (Get-Item -LiteralPath $builder.MainModule.FileName).Directory
$roots = @($ruby.FullName, (Join-Path $ruby.Parent.FullName 'lib\ruby'),
    (Join-Path $ruby.Parent.FullName 'msys64\ucrt64\bin'))
if ($env:RI_DEVKIT) { $roots += (Get-Item -LiteralPath "$env:RI_DEVKIT\ucrt64\bin").FullName }
Write-Host "Trusted runtime roots: $($roots -join ', ')"
foreach ($module in $builder.Modules) {
    $path = $module.FileName
    $name = $module.ModuleName
    if ($name -notlike '*.dll' -or $path.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')) { continue }
    Write-Host "Native dependency $name from $path"
    if ($name -eq 'libui.dll' -or $name -eq 'x64-ucrt-ruby400.dll') { continue }
    if (!($roots | Where-Object { $path.StartsWith(($_ + '\'), 'OrdinalIgnoreCase') })) {
        throw "Unexpected dependency origin for $name"
    }
    if ($path.StartsWith(($ruby.FullName + '\ruby_builtin_dlls\'), 'OrdinalIgnoreCase')) { continue }
    Copy-Item -LiteralPath $path -Destination $Destination
}
