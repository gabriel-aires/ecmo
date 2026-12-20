# Read the build Ruby's module list after exercising all native dependencies.
param([int]$BuildProcess, [string]$Destination, [string]$RubyBin)
$ErrorActionPreference = 'Stop'
# The executable and core DLLs use the physical path. Modules loaded by Ruby
# may instead use the junction reported by RbConfig on hosted runners.
$builder = Get-Process -Id $BuildProcess
$ruby = (Get-Item -LiteralPath $builder.MainModule.FileName).Directory
$roots = foreach ($bin in @($ruby, (Get-Item -LiteralPath $RubyBin))) {
    $bin.FullName
    Join-Path $bin.Parent.FullName 'lib\ruby'
    Join-Path $bin.Parent.FullName 'msys64\ucrt64\bin'
}
if ($env:RI_DEVKIT) { $roots += (Get-Item -LiteralPath "$env:RI_DEVKIT\ucrt64\bin").FullName }
Write-Host "Trusted runtime roots: $($roots -join ', ')"
$dependencies = $builder.Modules | Where-Object {
    $_.ModuleName -like '*.dll' -and !$_.FileName.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')
}
foreach ($module in $dependencies) { Write-Host "Native dependency $($module.FileName)" }
foreach ($module in $dependencies) {
    $path = $module.FileName
    $name = $module.ModuleName
    if ($name -eq 'libui.dll' -or $name -eq 'x64-ucrt-ruby400.dll') { continue }
    if (!($roots | Where-Object { $path.StartsWith(($_ + '\'), 'OrdinalIgnoreCase') })) {
        throw "Unexpected dependency origin for $name"
    }
    if ($path.StartsWith(($ruby.FullName + '\ruby_builtin_dlls\'), 'OrdinalIgnoreCase')) { continue }
    Copy-Item -LiteralPath $path -Destination $Destination
}
