<#
.SYNOPSIS
    Builds and deploys Dayforce.LocalSdkResolver to MSBuild SdkResolvers folders.

.DESCRIPTION
    Compiles the resolver in Release configuration, then copies the DLL and
    an XML manifest to the SdkResolvers directories for both dotnet CLI and
    Visual Studio (if installed). Requires an elevated (Administrator) shell.

.PARAMETER Uninstall
    Remove Dayforce.LocalSdkResolver from all SdkResolvers directories instead of deploying.
#>
[CmdletBinding()]
param(
    [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$resolverName = 'Dayforce.LocalSdkResolver'
$manifest = "<SdkResolver><Path>$resolverName.dll</Path></SdkResolver>"

# --- Collect target directories ---------------------------------------------------

$targets = @()

# dotnet CLI — deploy to ALL installed SDK versions
$dotnetCmd = Get-Command dotnet -ErrorAction SilentlyContinue
if ($dotnetCmd)
{
    $dotnetRoot = Split-Path $dotnetCmd.Source   # e.g. C:\Program Files\dotnet
    $sdksDir = Join-Path $dotnetRoot 'sdk'
    if (Test-Path $sdksDir)
    {
        foreach ($sdkDir in Get-ChildItem $sdksDir -Directory)
        {
            $resolversDir = Join-Path $sdkDir.FullName "SdkResolvers"
            if (Test-Path $resolversDir)
            {
                $targets += Join-Path $resolversDir $resolverName
            }
        }
    }
}

# Visual Studio (via vswhere)
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (Test-Path $vswhere)
{
    $vsPath = & $vswhere -latest -property installationPath 2>$null
    if ($vsPath)
    {
        $targets += Join-Path $vsPath "MSBuild\Current\Bin\SdkResolvers\$resolverName"
    }
}

if ($targets.Count -eq 0)
{
    Write-Error 'Could not find any dotnet SDK or Visual Studio installation.'
}

# --- Uninstall --------------------------------------------------------------------

if ($Uninstall)
{
    foreach ($dir in $targets)
    {
        if (Test-Path $dir)
        {
            Remove-Item $dir -Recurse -Force
            Write-Host "Removed: $dir" -ForegroundColor Yellow
        }
        else
        {
            Write-Host "Not found (skipped): $dir" -ForegroundColor DarkGray
        }
    }
    Write-Host "`nUninstall complete." -ForegroundColor Green
    return
}

# --- Build ------------------------------------------------------------------------

$scriptDir = $PSScriptRoot
Push-Location $scriptDir
try
{
    Write-Host "Building $resolverName..." -ForegroundColor Cyan
    & dotnet build -c Release
    if ($LASTEXITCODE -ne 0) { Write-Error 'Build failed.' }
}
finally
{
    Pop-Location
}

$dll = Join-Path $scriptDir "bin\Release\net9.0\$resolverName.dll"
if (-not (Test-Path $dll))
{
    Write-Error "Build output not found: $dll"
}

# --- Deploy -----------------------------------------------------------------------

foreach ($dir in $targets)
{
    New-Item $dir -ItemType Directory -Force | Out-Null
    Copy-Item $dll $dir -Force
    $manifest | Set-Content (Join-Path $dir "$resolverName.xml")
    Write-Host "Deployed to: $dir" -ForegroundColor Green
}

Write-Host "`nDone. Set LOCAL_SDK_ROOTS to start resolving local SDKs." -ForegroundColor Green
