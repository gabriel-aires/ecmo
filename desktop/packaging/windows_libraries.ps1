# Read the build Ruby's module list after exercising all native dependencies.
param([int]$BuildProcess, [string]$Destination, [string]$RubyBin)
$ErrorActionPreference = 'Stop'
$ruby = Get-Item -LiteralPath $RubyBin
$roots = @($ruby.Parent.FullName)
if ($env:RI_DEVKIT) { $roots += (Get-Item -LiteralPath "$env:RI_DEVKIT\ucrt64\bin").FullName }
Write-Host "Trusted runtime roots: $($roots -join ', ')"
$imports = (Get-Process -Id $BuildProcess).Modules
foreach ($module in $imports) {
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
