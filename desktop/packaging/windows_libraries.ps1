# Read the build Ruby's module list after exercising all native dependencies.
param([int]$BuildProcess, [string]$Destination, [string]$RubyBin)
$ErrorActionPreference = 'Stop'
$roots = @((Resolve-Path -LiteralPath "$RubyBin\..").Path)
if ($env:RI_DEVKIT) { $roots += (Resolve-Path -LiteralPath "$env:RI_DEVKIT\ucrt64\bin").Path }
$imports = (Get-Process -Id $BuildProcess).Modules
foreach ($module in $imports) {
    $path = $module.FileName
    $name = $module.ModuleName
    if ($name -notlike '*.dll' -or $path.StartsWith("$env:SystemRoot\", 'OrdinalIgnoreCase')) { continue }
    Write-Host "Native dependency $name from $path"
    if ($name -eq 'libui.dll' -or $name -eq 'x64-ucrt-ruby400.dll') { continue }
    if (!($roots | Where-Object { $path.StartsWith("$_\", 'OrdinalIgnoreCase') })) {
        throw "Unexpected dependency origin for $name"
    }
    Copy-Item -LiteralPath $path -Destination $Destination
}
