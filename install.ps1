param(
    [string]$ManifestUrl = "https://raw.githubusercontent.com/matteuzdev/konig-ide-installer/master/manifest-beta.json",
    [string]$ManifestPath = "",
    [string]$ThemeSourcePath = "",
    [switch]$NoInstall,
    [switch]$Force,
    [switch]$SkipKonigCustomization,
    [switch]$SkipAiBootstrap
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host "[Konig IDE] $Message" -ForegroundColor Cyan
}

function Get-ExpectedSha256 {
    param([string]$ShaUrl)
    $response = Invoke-WebRequest -Uri $ShaUrl -UseBasicParsing
    $content = $response.Content
    if ($content -is [byte[]]) {
        $raw = [System.Text.Encoding]::UTF8.GetString($content).Trim()
    } else {
        $raw = ([string]$content).Trim()
    }
    if ([string]::IsNullOrWhiteSpace($raw)) {
        throw "Arquivo de hash vazio: $ShaUrl"
    }
    return ($raw -split "\s+")[0].ToUpperInvariant()
}

function Install-Executable {
    param(
        [string]$InstallerPath,
        [string]$InstallerArgs
    )
    Write-Step "Executando instalador..."
    $p = Start-Process -FilePath $InstallerPath -ArgumentList $InstallerArgs -Wait -PassThru
    if ($p.ExitCode -ne 0) {
        throw "Instalador retornou codigo $($p.ExitCode)."
    }
}

function Install-Zip {
    param(
        [string]$ZipPath,
        [string]$TargetDir
    )
    if (Test-Path -LiteralPath $TargetDir) {
        Remove-Item -LiteralPath $TargetDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $TargetDir | Out-Null
    Expand-Archive -Path $ZipPath -DestinationPath $TargetDir -Force
}

function New-KonigShim {
    $appExe = Get-KonigExecutable
    if (-not $appExe) {
        Write-Step "Nao foi possivel criar atalho 'konigide': executavel nao encontrado."
        return
    }

    $shimDir = Join-Path $env:LOCALAPPDATA "Microsoft\\WindowsApps"
    New-Item -ItemType Directory -Path $shimDir -Force | Out-Null
    $shimPath = Join-Path $shimDir "konigide.cmd"
    $shimContent = "@echo off`r`n`"$appExe`" %*`r`n"
    Set-Content -LiteralPath $shimPath -Value $shimContent -Encoding ASCII

    Write-Step "Atalho criado: $shimPath"
}

function Get-KonigExecutable {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\\Konig IDE\\Konig IDE.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\\KonigIDE\\KonigIDE.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\\KonigIDE\\Konig IDE.exe")
    )

    return ($candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
}

function Resolve-KonigThemeSource {
    param([string]$RequestedPath)
    if (-not [string]::IsNullOrWhiteSpace($RequestedPath)) {
        return $RequestedPath
    }

    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $repoRoot = Split-Path -Path $PSScriptRoot -Parent
        $candidate = Join-Path $repoRoot "extensions\\theme-konig-neon"
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    return ""
}

function Get-KonigExtensionsDir {
    $candidates = @(
        (Join-Path $env:USERPROFILE ".vscode-oss\\extensions"),
        (Join-Path $env:USERPROFILE ".vscode\\extensions")
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    return $candidates[0]
}

function Install-KonigTheme {
    param([string]$ThemeDir)

    if ([string]::IsNullOrWhiteSpace($ThemeDir) -or -not (Test-Path -LiteralPath $ThemeDir)) {
        Write-Step "Tema Konig Neon nao encontrado localmente. Seguindo sem theme sideload."
        return
    }

    $extensionsDir = Get-KonigExtensionsDir
    New-Item -ItemType Directory -Path $extensionsDir -Force | Out-Null
    $targetDir = Join-Path $extensionsDir "konig.theme-konig-neon-0.1.0"

    if (Test-Path -LiteralPath $targetDir) {
        Remove-Item -LiteralPath $targetDir -Recurse -Force
    }

    New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    Copy-Item -Path (Join-Path $ThemeDir "*") -Destination $targetDir -Recurse -Force

    Write-Step "Tema Konig Neon instalado em: $targetDir"
}

function Get-KonigSettingsPath {
    $candidates = @(
        (Join-Path $env:APPDATA "Konig IDE\\User\\settings.json"),
        (Join-Path $env:APPDATA "KonigIDE\\User\\settings.json")
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }

    return $candidates[0]
}

function Set-JsonProperty {
    param(
        [Parameter(Mandatory = $true)][object]$Object,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)]$Value
    )

    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property) {
        $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
    } else {
        $property.Value = $Value
    }
}

function Apply-KonigSettings {
    $settingsPath = Get-KonigSettingsPath
    $settingsDir = Split-Path -Path $settingsPath -Parent
    New-Item -ItemType Directory -Path $settingsDir -Force | Out-Null

    $settings = [pscustomobject]@{}
    if (Test-Path -LiteralPath $settingsPath) {
        $raw = Get-Content -LiteralPath $settingsPath -Raw
        if (-not [string]::IsNullOrWhiteSpace($raw)) {
            try {
                $settings = $raw | ConvertFrom-Json
            } catch {
                $backupPath = "$settingsPath.bak.$((Get-Date).ToString('yyyyMMddHHmmss'))"
                Copy-Item -LiteralPath $settingsPath -Destination $backupPath -Force
                Write-Step "settings.json invalido, backup criado: $backupPath"
                $settings = [pscustomobject]@{}
            }
        }
    }

    Set-JsonProperty -Object $settings -Name "workbench.colorTheme" -Value "Konig Neon"
    Set-JsonProperty -Object $settings -Name "window.title" -Value "Konig IDE - `${activeEditorShort}`${separator}`${rootName}`${separator}`${appName}"
    Set-JsonProperty -Object $settings -Name "window.commandCenter" -Value $true
    Set-JsonProperty -Object $settings -Name "workbench.startupEditor" -Value "welcomePage"
    Set-JsonProperty -Object $settings -Name "workbench.tips.enabled" -Value $false

    $settings | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $settingsPath -Encoding UTF8
    Write-Step "Configuracoes iniciais aplicadas em: $settingsPath"
}

function Install-AiBootstrap {
    if ($SkipAiBootstrap) {
        Write-Step "SkipAiBootstrap ativado. Pulando bootstrap de IA."
        return
    }

    $appExe = Get-KonigExecutable
    if (-not $appExe) {
        Write-Step "Executavel nao encontrado para bootstrap de IA."
        return
    }

    $extensionId = "Continue.continue"
    Write-Step "Instalando extensao de IA: $extensionId"
    try {
        $p = Start-Process -FilePath $appExe -ArgumentList @("--install-extension", $extensionId, "--force") -Wait -PassThru
        $installedExtensions = & $appExe --list-extensions
        $isInstalled = ($installedExtensions | Where-Object { $_ -eq $extensionId } | Select-Object -First 1)

        if ($p.ExitCode -eq 0 -and $isInstalled) {
            Write-Step "Extensao de IA instalada."
        } else {
            Write-Step "Nao foi possivel confirmar instalacao da extensao de IA. Instale manualmente no painel Extensions."
        }
    } catch {
        Write-Step "Falha ao instalar extensao de IA automaticamente. Instale manualmente no painel Extensions."
    }

    $continueDir = Join-Path $env:USERPROFILE ".continue"
    $continueConfigPath = Join-Path $continueDir "config.yaml"
    if (-not (Test-Path -LiteralPath $continueConfigPath)) {
        New-Item -ItemType Directory -Path $continueDir -Force | Out-Null
        $config = @"
name: Konig IDE Default
version: 1.0.0
models: []
context:
  - provider: code
"@
        Set-Content -LiteralPath $continueConfigPath -Value $config -Encoding UTF8
        Write-Step "Template de configuracao IA criado em: $continueConfigPath"
    }
}

function Apply-KonigCustomization {
    if ($SkipKonigCustomization) {
        Write-Step "SkipKonigCustomization ativado. Pulando customizacao Konig."
        return
    }

    $themeDir = Resolve-KonigThemeSource -RequestedPath $ThemeSourcePath
    Install-KonigTheme -ThemeDir $themeDir
    Apply-KonigSettings
    Install-AiBootstrap
}

if (-not [string]::IsNullOrWhiteSpace($ManifestPath)) {
    Write-Step "Lendo manifesto local: $ManifestPath"
    $manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
} else {
    Write-Step "Baixando manifesto: $ManifestUrl"
    $manifest = Invoke-RestMethod -Uri $ManifestUrl -UseBasicParsing
}

if ($null -eq $manifest.artifact) {
    throw "Manifesto invalido: campo 'artifact' ausente."
}

$artifactUrl = [string]$manifest.artifact.url
$shaUrl = [string]$manifest.artifact.sha256Url
$artifactType = ([string]$manifest.artifact.type).ToLowerInvariant()
$releaseVersion = [string]$manifest.version

if ([string]::IsNullOrWhiteSpace($artifactUrl) -or [string]::IsNullOrWhiteSpace($shaUrl) -or [string]::IsNullOrWhiteSpace($artifactType)) {
    throw "Manifesto invalido: artifact.url, artifact.sha256Url e artifact.type sao obrigatorios."
}

$tmpDir = Join-Path $env:TEMP "konig-ide-install"
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
$artifactName = [System.IO.Path]::GetFileName($artifactUrl)
$artifactPath = Join-Path $tmpDir $artifactName

Write-Step "Baixando hash oficial..."
$expectedHash = Get-ExpectedSha256 -ShaUrl $shaUrl

Write-Step "Baixando artefato: $artifactName"
Invoke-WebRequest -Uri $artifactUrl -OutFile $artifactPath -UseBasicParsing

Write-Step "Validando SHA256..."
$actualHash = (Get-FileHash -Path $artifactPath -Algorithm SHA256).Hash.ToUpperInvariant()
if ($actualHash -ne $expectedHash) {
    throw "Hash invalido. Esperado: $expectedHash | Atual: $actualHash"
}

Write-Step "Hash valido. Versao: $releaseVersion"

if ($NoInstall) {
    Write-Step "NoInstall ativado. Download e validacao concluidos."
    exit 0
}

if ($artifactType -eq "exe") {
    $silentArgs = if ($Force) { "/VERYSILENT /NORESTART /SP-" } else { "/SILENT /NORESTART /SP-" }
    Install-Executable -InstallerPath $artifactPath -InstallerArgs $silentArgs
} elseif ($artifactType -eq "zip") {
    $target = Join-Path $env:LOCALAPPDATA "Programs\\Konig IDE"
    Write-Step "Extraindo pacote zip em: $target"
    Install-Zip -ZipPath $artifactPath -TargetDir $target
} else {
    throw "Tipo de artefato nao suportado: $artifactType"
}

New-KonigShim
Apply-KonigCustomization

Write-Step "Instalacao concluida."
Write-Step "Se necessario, reinicie o terminal para atualizar atalhos no PATH."
