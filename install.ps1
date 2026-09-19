param(
    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string]$DefaultTheme = 'craver'
)

$ErrorActionPreference = 'Stop'
$managerRoot = Join-Path $env:USERPROFILE '.config\ohmyposh'
$themesRoot = Join-Path $managerRoot 'themes'
$sourceModule = Join-Path $PSScriptRoot 'OhMyPoshThemeManager.psm1'
$sourceCatalog = Join-Path $PSScriptRoot 'theme-catalog.txt'
$targetModule = Join-Path $managerRoot 'OhMyPoshThemeManager.psm1'
$targetCatalog = Join-Path $managerRoot 'theme-catalog.txt'
$currentTheme = Join-Path $managerRoot 'current-theme.txt'

$ohMyPoshCandidates = @(
    (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\oh-my-posh.exe'),
    (Get-Command oh-my-posh -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -First 1)
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
if (-not $ohMyPoshCandidates) {
    throw 'Oh My Posh 未安装。请先运行：winget install JanDeDobbeleer.OhMyPosh'
}

New-Item -ItemType Directory -Force -Path $managerRoot, $themesRoot | Out-Null
Copy-Item -LiteralPath $sourceModule -Destination $targetModule -Force
Copy-Item -LiteralPath $sourceCatalog -Destination $targetCatalog -Force
if (-not (Test-Path -LiteralPath $currentTheme)) {
    $DefaultTheme | Set-Content -LiteralPath $currentTheme -Encoding UTF8
}

$profilePaths = @(
    $PROFILE.CurrentUserCurrentHost,
    (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1')
) | Sort-Object -Unique

$profileBlock = @'
# Oh My Posh theme manager
$poshThemeModule = "$env:USERPROFILE\.config\ohmyposh\OhMyPoshThemeManager.psm1"
if (Test-Path -LiteralPath $poshThemeModule) {
    Import-Module $poshThemeModule -Force
    pt reload
}
'@

foreach ($profilePath in $profilePaths) {
    $profileDirectory = Split-Path -Parent $profilePath
    New-Item -ItemType Directory -Force -Path $profileDirectory | Out-Null
    $existingContent = if (Test-Path -LiteralPath $profilePath) {
        Get-Content -LiteralPath $profilePath -Raw
    } else { '' }

    $oldPattern = '(?ms)^# Oh My Posh theme manager\r?\n\$poshTheme(?:Manager|Module)\s*=.*?^\}\r?\n?'
    $existingContent = [regex]::Replace($existingContent, $oldPattern, '').TrimEnd()
    $updatedContent = $existingContent + [Environment]::NewLine + [Environment]::NewLine + $profileBlock
    Set-Content -LiteralPath $profilePath -Value $updatedContent.TrimStart() -Encoding UTF8
}

Import-Module $targetModule -Force
pt set $DefaultTheme
Write-Host ''
Write-Host '安装完成。使用 pt help 查看帮助。' -ForegroundColor Green
Write-Host '打开新的 PowerShell 窗口，或运行：. $PROFILE'

