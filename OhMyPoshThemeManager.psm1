#requires -Version 5.1

<#
.SYNOPSIS
通过统一的 pt 命令管理 Oh My Posh 主题。

.EXAMPLE
pt help

.EXAMPLE
pt set craver

.EXAMPLE
pt random

.EXAMPLE
pt preview
#>

$script:ManagerRoot = Split-Path -Parent $PSCommandPath
$script:ThemesRoot = Join-Path $script:ManagerRoot 'themes'
$script:CurrentFile = Join-Path $script:ManagerRoot 'current-theme.txt'
$script:CatalogFile = Join-Path $script:ManagerRoot 'theme-catalog.txt'
$script:PreviewUrl = 'https://ohmyposh.dev/docs/themes'
$script:OfficialThemeBaseUrl = 'https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes'
$script:RecommendedThemes = @(
    'craver', 'jandedobbeleer', 'catppuccin_mocha', 'atomic',
    'paradox', 'powerlevel10k_rainbow', 'tokyonight_storm', 'dracula',
    'bubbles', 'spaceship', 'half-life', 'night-owl'
)

function Find-PoshExecutable {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\oh-my-posh.exe'),
        (Get-Command oh-my-posh -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -First 1)
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    return $candidates | Select-Object -First 1
}

function Get-CurrentThemeName {
    if (-not (Test-Path -LiteralPath $script:CurrentFile)) { return $null }
    $name = (Get-Content -LiteralPath $script:CurrentFile -Raw).Trim()
    if ($name) { return $name }
    return $null
}

function Resolve-ThemePath {
    param([Parameter(Mandatory)][string]$Name)

    $themeName = $Name -replace '\.omp\.json$', ''
    $managedPath = Join-Path $script:ThemesRoot "$themeName.omp.json"
    if (Test-Path -LiteralPath $managedPath) { return $managedPath }

    # Compatibility with themes created before this module was installed.
    $legacyPath = Join-Path $script:ManagerRoot "$themeName.omp.json"
    if (Test-Path -LiteralPath $legacyPath) { return $legacyPath }

    return $managedPath
}

function Get-CatalogNames {
    if (-not (Test-Path -LiteralPath $script:CatalogFile)) { return @() }
    return @(Get-Content -LiteralPath $script:CatalogFile | Where-Object { $_ } | Sort-Object -Unique)
}

function Get-LocalThemeNames {
    return @(
        Get-ChildItem -LiteralPath $script:ThemesRoot -Filter '*.omp.json' -File -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Name -replace '\.omp\.json$', '' }
        Get-ChildItem -LiteralPath $script:ManagerRoot -Filter '*.omp.json' -File -ErrorAction SilentlyContinue |
            ForEach-Object { $_.Name -replace '\.omp\.json$', '' }
    ) | Sort-Object -Unique
}

function Get-ThemeInfo {
    param([Parameter(Mandatory)][string[]]$Names)

    $current = Get-CurrentThemeName
    $local = @(Get-LocalThemeNames)
    foreach ($name in ($Names | Sort-Object -Unique)) {
        [pscustomobject]@{
            Name = $name
            Installed = $local -contains $name
            Current = $current -eq $name
        }
    }
}

function Initialize-ThemeInternal {
    param([switch]$Quiet)

    $ohMyPosh = Find-PoshExecutable
    if (-not $ohMyPosh) {
        if (-not $Quiet) { Write-Warning '未找到 oh-my-posh.exe。' }
        return
    }

    $themeName = Get-CurrentThemeName
    if (-not $themeName) {
        if (-not $Quiet) { Write-Warning '尚未选择主题，请运行：pt set <主题名>' }
        return
    }

    $themePath = Resolve-ThemePath -Name $themeName
    if (-not (Test-Path -LiteralPath $themePath)) {
        if (-not $Quiet) { Write-Warning "主题 '$themeName' 尚未下载，请运行：pt set $themeName" }
        return
    }

    $env:POSH_THEME_NAME = $themeName
    (& $ohMyPosh init pwsh --config $themePath) | Invoke-Expression
}

function Install-ThemeFileInternal {
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9._-]+(?:\.omp\.json)?$')]
        [string]$Name,
        [switch]$Force
    )

    $ohMyPosh = Find-PoshExecutable
    if (-not $ohMyPosh) {
        throw 'Oh My Posh 未安装。请先运行：winget install JanDeDobbeleer.OhMyPosh'
    }

    $themeName = $Name -replace '\.omp\.json$', ''
    $themePath = Resolve-ThemePath -Name $themeName

    if (-not $Force -and (Test-Path -LiteralPath $themePath)) {
        return $themePath
    }

    New-Item -ItemType Directory -Force -Path $script:ThemesRoot | Out-Null
    $themePath = Join-Path $script:ThemesRoot "$themeName.omp.json"
    $downloadUrl = "$script:OfficialThemeBaseUrl/$themeName.omp.json"
    $temporaryPath = Join-Path $env:TEMP "$themeName.$([guid]::NewGuid().ToString('N')).omp.json"

    try {
        Write-Host "正在缓存主题 '$themeName'..." -ForegroundColor DarkGray
        Invoke-WebRequest -Uri $downloadUrl -OutFile $temporaryPath -UseBasicParsing -ErrorAction Stop
        $null = & $ohMyPosh config export --config $temporaryPath --format json 2>&1
        if ($LASTEXITCODE -ne 0) { throw "主题 '$themeName' 未通过配置验证。" }
        Move-Item -LiteralPath $temporaryPath -Destination $themePath -Force
        return $themePath
    }
    catch {
        Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
        throw "无法安装主题 '$themeName'：$($_.Exception.Message)"
    }
}

function Show-ThemePreviewsInternal {
    param(
        [Parameter(Mandatory)][string[]]$Names,
        [switch]$AllowDownload
    )

    $ohMyPosh = Find-PoshExecutable
    if (-not $ohMyPosh) { throw '未找到 oh-my-posh.exe。' }

    $current = Get-CurrentThemeName
    $savedEnvironment = @{}
    foreach ($variableName in @('POSH_CONFIG', 'POSH_SESSION_ID', 'POSH_THEME_NAME')) {
        $savedEnvironment[$variableName] = [Environment]::GetEnvironmentVariable($variableName, 'Process')
        Remove-Item -LiteralPath "Env:$variableName" -ErrorAction SilentlyContinue
    }

    try {
        foreach ($name in ($Names | Sort-Object -Unique)) {
            $themePath = Resolve-ThemePath -Name $name
            if (-not (Test-Path -LiteralPath $themePath) -and $AllowDownload) {
                try {
                    $themePath = Install-ThemeFileInternal -Name $name
                }
                catch {
                    Write-Host ""
                    Write-Host "$name  [预览下载失败]" -ForegroundColor Red
                    Write-Host $_.Exception.Message -ForegroundColor DarkRed
                    continue
                }
            }

            Write-Host ""
            Write-Host $name -NoNewline -ForegroundColor Cyan
            if ($name -eq $current) {
                Write-Host '  [当前]' -ForegroundColor Green
            }
            elseif (Test-Path -LiteralPath $themePath) {
                Write-Host '  [已安装]' -ForegroundColor DarkGray
            }
            else {
                Write-Host '  [未安装]' -ForegroundColor Yellow
            }

            if (-not (Test-Path -LiteralPath $themePath)) { continue }
            & $ohMyPosh print primary --config $themePath --shell pwsh
            if ($LASTEXITCODE -ne 0) {
                Write-Host '预览渲染失败。' -ForegroundColor Red
            }
        }
    }
    finally {
        foreach ($variableName in $savedEnvironment.Keys) {
            $value = $savedEnvironment[$variableName]
            if ($null -eq $value) {
                Remove-Item -LiteralPath "Env:$variableName" -ErrorAction SilentlyContinue
            }
            else {
                [Environment]::SetEnvironmentVariable($variableName, $value, 'Process')
            }
        }
    }
    Write-Host ""
}

function Set-ThemeInternal {
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9._-]+(?:\.omp\.json)?$')]
        [string]$Name,
        [switch]$Force
    )

    $themeName = $Name -replace '\.omp\.json$', ''
    $null = Install-ThemeFileInternal -Name $themeName -Force:$Force
    $themeName | Set-Content -LiteralPath $script:CurrentFile -Encoding UTF8
    Initialize-ThemeInternal -Quiet
    Write-Host "已切换到主题 '$themeName'。" -ForegroundColor Green
}

function Reset-CurrentThemeInternal {
    $ohMyPosh = Find-PoshExecutable

    Remove-Item -LiteralPath $script:CurrentFile -Force -ErrorAction SilentlyContinue
    foreach ($variableName in @('POSH_CONFIG', 'POSH_SESSION_ID', 'POSH_THEME_NAME')) {
        Remove-Item -LiteralPath "Env:$variableName" -ErrorAction SilentlyContinue
    }

    if ($ohMyPosh) {
        (& $ohMyPosh init pwsh) | Invoke-Expression
    }
}

function Remove-ThemeInternal {
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9._-]+(?:\.omp\.json)?$')]
        [string]$Name
    )

    $themeName = $Name -replace '\.omp\.json$', ''
    $localNames = @(Get-LocalThemeNames)

    if ($themeName -eq 'all') {
        $namesToRemove = $localNames
    }
    elseif ($localNames -contains $themeName) {
        $namesToRemove = @($themeName)
    }
    else {
        throw "本地未安装主题 '$themeName'。可运行 pt list installed 查看。"
    }

    if (-not $namesToRemove.Count) {
        Write-Host '本地没有可删除的主题。' -ForegroundColor Yellow
        return
    }

    $current = Get-CurrentThemeName
    $removesCurrent = $current -and ($namesToRemove -contains $current)
    if ($removesCurrent) {
        Reset-CurrentThemeInternal
    }

    $removedCount = 0
    foreach ($nameToRemove in $namesToRemove) {
        $paths = @(
            (Join-Path $script:ThemesRoot "$nameToRemove.omp.json"),
            (Join-Path $script:ManagerRoot "$nameToRemove.omp.json")
        ) | Where-Object { Test-Path -LiteralPath $_ }

        foreach ($path in $paths) {
            Remove-Item -LiteralPath $path -Force -ErrorAction Stop
        }
        if ($paths.Count) { $removedCount++ }
    }

    if ($themeName -eq 'all') {
        Write-Host "已删除全部本地主题，共 $removedCount 个。" -ForegroundColor Green
    }
    else {
        Write-Host "已删除本地主题 '$themeName'。" -ForegroundColor Green
    }
    if ($removesCurrent) {
        Write-Host '当前主题已被删除，已回退到 Oh My Posh 默认提示符。' -ForegroundColor Yellow
    }
}

function Update-CatalogInternal {
    $uri = 'https://api.github.com/repos/JanDeDobbeleer/oh-my-posh/contents/themes?ref=main'
    $headers = @{ 'User-Agent' = 'PowerShell-OhMyPosh-ThemeManager' }
    try {
        $items = Invoke-RestMethod -Uri $uri -Headers $headers -ErrorAction Stop
        $names = @(
            $items |
                Where-Object { $_.name -like '*.omp.json' } |
                ForEach-Object { $_.name -replace '\.omp\.json$', '' } |
                Sort-Object -Unique
        )
        $names | Set-Content -LiteralPath $script:CatalogFile -Encoding UTF8
        Write-Host "主题目录已更新，共 $($names.Count) 个主题。" -ForegroundColor Green
    }
    catch {
        throw "无法更新主题目录：$($_.Exception.Message)"
    }
}

function Open-ThemePreviewInternal {
    $edgeCandidates = @(
        (Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

    $edge = $edgeCandidates | Select-Object -First 1
    if ($edge) {
        Start-Process -FilePath $edge -ArgumentList $script:PreviewUrl
    }
    else {
        Start-Process $script:PreviewUrl
    }
}

function Invoke-ThemeSelectorInternal {
    $names = @(Get-LocalThemeNames)
    if (-not $names.Count) {
        throw '本地没有已安装的主题。'
    }

    try {
        if ([Console]::IsInputRedirected) {
            throw '当前终端不支持交互输入。'
        }
        $rawUI = $Host.UI.RawUI
    }
    catch {
        throw 'pt change 需要交互式终端；非交互环境请使用 pt set <主题名>。'
    }

    $current = Get-CurrentThemeName
    $selectedIndex = [Array]::IndexOf($names, $current)
    if ($selectedIndex -lt 0) { $selectedIndex = 0 }

    $longestName = ($names | Measure-Object -Property Length -Maximum).Maximum
    $lineWidth = [Math]::Min([Math]::Max(48, $longestName + 18), $rawUI.BufferSize.Width - 1)
    $escape = [char]27
    $selectedTheme = $null

    $renderMenu = {
        [Console]::Write(([string]$escape + '[2J' + [string]$escape + '[H'))
        Write-Host ('选择本地主题：'.PadRight($lineWidth))
        for ($index = 0; $index -lt $names.Count; $index++) {
            $prefix = if ($index -eq $selectedIndex) { '❯ ' } else { '  ' }
            $suffix = if ($names[$index] -eq $current) { '  [当前]' } else { '' }
            $line = "$prefix$($names[$index])$suffix".PadRight($lineWidth)
            if ($index -eq $selectedIndex) {
                Write-Host $line -ForegroundColor Black -BackgroundColor Cyan
            }
            else {
                Write-Host $line
            }
        }
        Write-Host ('↑/↓ 或 J/K 选择，Enter 切换，Esc 取消'.PadRight($lineWidth))
    }

    try {
        # Use the terminal's alternate screen so redraws never duplicate prior output.
        [Console]::Write(([string]$escape + '[?1049h' + [string]$escape + '[?25l'))
        & $renderMenu
        :selectionLoop while ($true) {
            $key = $rawUI.ReadKey('NoEcho,IncludeKeyDown')
            switch ($key.VirtualKeyCode) {
                38 {
                    $selectedIndex = ($selectedIndex - 1 + $names.Count) % $names.Count
                    & $renderMenu
                }
                40 {
                    $selectedIndex = ($selectedIndex + 1) % $names.Count
                    & $renderMenu
                }
                74 {
                    $selectedIndex = ($selectedIndex + 1) % $names.Count
                    & $renderMenu
                }
                75 {
                    $selectedIndex = ($selectedIndex - 1 + $names.Count) % $names.Count
                    & $renderMenu
                }
                13 {
                    $selectedTheme = $names[$selectedIndex]
                    break selectionLoop
                }
                27 {
                    break selectionLoop
                }
            }
        }
    }
    finally {
        [Console]::Write(([string]$escape + '[?25h' + [string]$escape + '[?1049l'))
    }

    if ($selectedTheme) {
        Set-ThemeInternal -Name $selectedTheme
    }
    else {
        Write-Host '已取消主题切换。' -ForegroundColor Yellow
    }
}

function Show-PoshThemeHelp {
    @'
Oh My Posh 主题管理器

用法：
  pt help                     显示帮助
  pt current                  查看当前主题
  pt set <名称>               下载并切换主题
  pt set <名称> -Force        强制重新下载后切换
  pt random                   从完整目录随机选择并切换
  pt random -i                仅从本地主题中随机切换
  pt list                     只列出精选和已安装主题名称
  pt list -Open               下载精选主题并显示终端预览
  pt list -All                显示完整主题名称目录
  pt list installed           显示已安装主题及终端预览
  pt change                   交互选择并切换本地主题
  pt rm <名称>                删除指定的本地主题
  pt rm all                   删除全部本地主题
  pt preview                  用浏览器打开官方主题预览
  pt update                   更新官方主题名称目录
  pt reload                   重新加载当前主题

提示：
  输入 pt set cat 后按 Tab，可以补全主题名称。
'@ | Write-Host
}

function Invoke-PoshTheme {
    <#
    .SYNOPSIS
    使用统一的 pt 命令管理 Oh My Posh 主题。

    .PARAMETER Action
    操作名称：help、current、set、random、list、change、rm、preview、update 或 reload。

    .PARAMETER Argument
    主题名称或列表模式。

    .EXAMPLE
    pt set catppuccin_mocha

    .EXAMPLE
    pt random

    .EXAMPLE
    pt rm craver

    .EXAMPLE
    pt preview
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('help', 'current', 'set', 'random', 'list', 'change', 'rm', 'preview', 'update', 'reload')]
        [string]$Action = 'help',

        [Parameter(Position = 1)]
        [string]$Argument,

        [switch]$Force,
        [switch]$i,
        [switch]$Open,
        [switch]$All
    )

    if ($Force -and $Action -ne 'set') {
        throw '-Force 仅适用于：pt set <主题名> -Force'
    }
    if ($i -and $Action -ne 'random') {
        throw '-i 仅适用于：pt random -i'
    }
    if (($Open -or $All) -and $Action -ne 'list') {
        throw '-Open 和 -All 仅适用于 pt list。'
    }
    if ($Action -eq 'list') {
        if ($Open -and $All) {
            throw '-Open 与 -All 不能同时使用。'
        }
        if ($Argument -and $Argument -ne 'installed') {
            throw "pt list 不再支持关键词或位置参数 '$Argument'。请使用 pt list、pt list -Open、pt list -All 或 pt list installed。"
        }
        if ($Argument -eq 'installed' -and ($Open -or $All)) {
            throw 'pt list installed 不能与 -Open 或 -All 同时使用。'
        }
    }
    elseif ($Argument -and $Action -notin @('set', 'rm')) {
        throw "pt $Action 不接受位置参数 '$Argument'。"
    }

    switch ($Action) {
        'help' { Show-PoshThemeHelp }
        'current' {
            $name = Get-CurrentThemeName
            if (-not $name) {
                Write-Host '尚未选择主题。' -ForegroundColor Yellow
                return
            }
            [pscustomobject]@{ Name = $name; Path = Resolve-ThemePath -Name $name }
        }
        'set' {
            if (-not $Argument) { throw '请提供主题名称，例如：pt set craver' }
            Set-ThemeInternal -Name $Argument -Force:$Force
        }
        'random' {
            $names = if ($i) { @(Get-LocalThemeNames) } else { @(Get-CatalogNames) }
            $current = Get-CurrentThemeName
            if ($names.Count -gt 1) { $names = @($names | Where-Object { $_ -ne $current }) }
            if (-not $names.Count) { throw '没有可供随机选择的主题。可以先运行：pt update' }

            $selected = $names | Get-Random
            Write-Host "随机选中：$selected" -ForegroundColor Cyan
            Set-ThemeInternal -Name $selected
        }
        'list' {
            $local = @(Get-LocalThemeNames)
            if ($All) {
                $names = @(Get-CatalogNames)
                Write-Host '完整主题目录：' -ForegroundColor Cyan
                Get-ThemeInfo -Names $names
                return
            }
            if ($Argument -eq 'installed') {
                Write-Host '已安装主题预览：' -ForegroundColor Cyan
                Show-ThemePreviewsInternal -Names $local
                return
            }

            if (-not $Argument) {
                $names = @($script:RecommendedThemes + $local) | Sort-Object -Unique
            }

            if (-not $names.Count) {
                Write-Host '没有匹配的主题。' -ForegroundColor Yellow
                return
            }
            if ($Open) {
                Write-Host '精选和已安装主题预览：' -ForegroundColor Cyan
                Show-ThemePreviewsInternal -Names $names -AllowDownload
            }
            else {
                Write-Host '精选和已安装主题名称（使用 pt list -Open 下载并预览）：' -ForegroundColor Cyan
                Get-ThemeInfo -Names $names
            }
        }
        'change' { Invoke-ThemeSelectorInternal }
        'rm' {
            if (-not $Argument) { throw '请提供主题名称，例如：pt rm craver；删除全部主题请运行：pt rm all' }
            Remove-ThemeInternal -Name $Argument
        }
        'preview' {
            Write-Host "正在打开官方主题预览：$script:PreviewUrl" -ForegroundColor Cyan
            Open-ThemePreviewInternal
        }
        'update' { Update-CatalogInternal }
        'reload' { Initialize-ThemeInternal }
    }
}

Register-ArgumentCompleter -CommandName Invoke-PoshTheme, pt -ParameterName Argument -ScriptBlock {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)

    if ($fakeBoundParameters.Action -eq 'set' -and (Test-Path -LiteralPath $script:CatalogFile)) {
        Get-Content -LiteralPath $script:CatalogFile |
            Where-Object { $_ -like "$wordToComplete*" } |
            ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
            }
    }
    elseif ($fakeBoundParameters.Action -eq 'list') {
        @('installed') |
            Where-Object { $_ -like "$wordToComplete*" } |
            ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
            }
    }
    elseif ($fakeBoundParameters.Action -eq 'rm') {
        @('all') + @(Get-LocalThemeNames) |
            Sort-Object -Unique |
            Where-Object { $_ -like "$wordToComplete*" } |
            ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
            }
    }
}

Set-Alias -Name pt -Value Invoke-PoshTheme
Export-ModuleMember -Function Invoke-PoshTheme -Alias pt







