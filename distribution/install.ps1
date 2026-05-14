param(
    [string]$ManifestUrl = "https://raw.githubusercontent.com/matteuzdev/konig-ide-installer/main/manifest-beta.json",
    [string]$ManifestPath = "",
    [switch]$NoInstall,
    [switch]$Force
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
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\\KonigIDE\\KonigIDE.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\\VSCodium\\VSCodium.exe")
    )

    $appExe = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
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
    $target = Join-Path $env:LOCALAPPDATA "Programs\\KonigIDE"
    Write-Step "Extraindo pacote zip em: $target"
    Install-Zip -ZipPath $artifactPath -TargetDir $target
} else {
    throw "Tipo de artefato nao suportado: $artifactType"
}

New-KonigShim

Write-Step "Instalacao concluida."
Write-Step "Se necessario, reinicie o terminal para atualizar atalhos no PATH."
