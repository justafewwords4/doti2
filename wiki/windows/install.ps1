param(
  [switch]$Uninstall
)

$ErrorActionPreference = "Stop"

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$WikiRoot     = Split-Path -Parent $ScriptDir
$SourceConfig = (Resolve-Path (Join-Path $WikiRoot ".config\nvim-wiki")).Path
$SourceSh     = (Resolve-Path (Join-Path $WikiRoot ".local\bin\wiki")).Path
$SourceCmd    = (Resolve-Path (Join-Path $ScriptDir "wiki.cmd")).Path

$TargetConfig = Join-Path $env:LOCALAPPDATA "nvim-wiki"
$BinDir       = Join-Path $env:USERPROFILE "bin"
$TargetSh     = Join-Path $BinDir "wiki"
$TargetCmd    = Join-Path $BinDir "wiki.cmd"

function Normalize-PathStr([string]$p) {
  if (-not $p) { return "" }
  return $p.TrimEnd('\', '/').ToLowerInvariant()
}

function Remove-DirectoryLink([string]$LinkPath) {
  [System.IO.Directory]::Delete($LinkPath)
}

function Ensure-Junction([string]$LinkPath, [string]$TargetPath) {
  if (Test-Path -LiteralPath $LinkPath) {
    $item = Get-Item -LiteralPath $LinkPath -Force
    if ($item.LinkType -in @("Junction", "SymbolicLink")) {
      $current = Normalize-PathStr ($item.Target | Select-Object -First 1)
      if ($current -eq (Normalize-PathStr $TargetPath)) {
        Write-Host "[OK] Config ya enlazada: $LinkPath -> $TargetPath" -ForegroundColor Green
        return
      }
      Remove-DirectoryLink $LinkPath
    } else {
      Write-Host "[ERROR] Ya existe una carpeta real en: $LinkPath" -ForegroundColor Red
      Write-Host "        Respaldala o muevela antes de volver a ejecutar el instalador." -ForegroundColor Yellow
      exit 1
    }
  }

  $parent = Split-Path -Parent $LinkPath
  if (-not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
  }

  New-Item -ItemType Junction -Path $LinkPath -Target $TargetPath | Out-Null
  Write-Host "[OK] Junction creado: $LinkPath -> $TargetPath" -ForegroundColor Green
}

function Ensure-HardLink([string]$LinkPath, [string]$TargetPath) {
  if (Test-Path -LiteralPath $LinkPath) {
    Remove-Item -LiteralPath $LinkPath -Force
  }

  $linkRoot   = [System.IO.Path]::GetPathRoot($LinkPath)
  $targetRoot = [System.IO.Path]::GetPathRoot($TargetPath)

  if ((Normalize-PathStr $linkRoot) -eq (Normalize-PathStr $targetRoot)) {
    New-Item -ItemType HardLink -Path $LinkPath -Target $TargetPath | Out-Null
    Write-Host "[OK] Enlace creado: $LinkPath -> $TargetPath" -ForegroundColor Green
  } else {
    Copy-Item -LiteralPath $TargetPath -Destination $LinkPath -Force
    Write-Host "[OK] Copiado (distinto disco): $LinkPath <- $TargetPath" -ForegroundColor Yellow
  }
}

function Ensure-UserPath([string]$Dir) {
  $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
  $entries  = @()
  if ($userPath) {
    $entries = $userPath -split ';' | Where-Object { $_.Trim() -ne "" }
  }

  $targetNorm = Normalize-PathStr $Dir
  $exists = $false
  foreach ($e in $entries) {
    if ((Normalize-PathStr $e) -eq $targetNorm) {
      $exists = $true
      break
    }
  }

  if (-not $exists) {
    $newPath = (($entries + $Dir) -join ';')
    [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
    $env:Path = "$Dir;$env:Path"
    Write-Host "[OK] Agregado al PATH del usuario: $Dir (reinicia tu terminal)" -ForegroundColor Green
  } else {
    Write-Host "[OK] Ya esta en PATH: $Dir" -ForegroundColor Green
  }
}

if ($Uninstall) {
  Write-Host "Desinstalando configuracion de wiki para Windows..." -ForegroundColor Cyan

  if (Test-Path -LiteralPath $TargetConfig) {
    $item = Get-Item -LiteralPath $TargetConfig -Force
    if ($item.LinkType -in @("Junction", "SymbolicLink")) {
      $current = Normalize-PathStr ($item.Target | Select-Object -First 1)
      if ($current -eq (Normalize-PathStr $SourceConfig)) {
        Remove-DirectoryLink $TargetConfig
        Write-Host "[OK] Eliminado junction: $TargetConfig" -ForegroundColor Green
      } else {
        Write-Host "[OMITIDO] $TargetConfig apunta a otro destino: $($item.Target)" -ForegroundColor Yellow
      }
    } else {
      Write-Host "[OMITIDO] $TargetConfig es una carpeta real, no se borro." -ForegroundColor Yellow
    }
  } else {
    Write-Host "[OK] No existe $TargetConfig" -ForegroundColor DarkGray
  }

  foreach ($f in @($TargetSh, $TargetCmd)) {
    if (Test-Path -LiteralPath $f) {
      Remove-Item -LiteralPath $f -Force
      Write-Host "[OK] Eliminado: $f" -ForegroundColor Green
    }
  }

  Write-Host "Listo." -ForegroundColor Cyan
  exit 0
}

Write-Host "Instalando wiki para Windows (equivalente a 'stow wiki')..." -ForegroundColor Cyan

Ensure-Junction -LinkPath $TargetConfig -TargetPath $SourceConfig

if (-not (Test-Path -LiteralPath $BinDir)) {
  New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
}

Ensure-HardLink -LinkPath $TargetSh  -TargetPath $SourceSh
Ensure-HardLink -LinkPath $TargetCmd -TargetPath $SourceCmd
Ensure-UserPath -Dir $BinDir

Write-Host ""
Write-Host "Verificando herramientas:" -ForegroundColor Cyan

$checks = @(
  @{ Name = "nvim";       Required = $true;  Hint = "winget install Neovim.Neovim" },
  @{ Name = "git";        Required = $true;  Hint = "winget install Git.Git" },
  @{ Name = "rg";         Required = $false; Hint = "winget install BurntSushi.ripgrep.MSVC (recomendado para grep y TODOs)" },
  @{ Name = "fd";         Required = $false; Hint = "winget install sharkdp.fd (opcional, busqueda rapida)" },
  @{ Name = "pandoc";     Required = $false; Hint = "winget install JohnMacFarlane.Pandoc (solo para exportar a PDF)" },
  @{ Name = "weasyprint"; Required = $false; Hint = "pip install weasyprint (solo para exportar a PDF)" }
)

foreach ($c in $checks) {
  $found = Get-Command $c.Name -ErrorAction SilentlyContinue
  if ($found) {
    Write-Host ("  [OK]   {0}" -f $c.Name) -ForegroundColor Green
  } elseif ($c.Required) {
    Write-Host ("  [FALTA] {0} -> {1}" -f $c.Name, $c.Hint) -ForegroundColor Red
  } else {
    Write-Host ("  [OPC]  {0} -> {1}" -f $c.Name, $c.Hint) -ForegroundColor DarkYellow
  }
}

Write-Host ""
Write-Host "Listo. Ejecuta 'wiki' desde Git Bash, PowerShell o CMD." -ForegroundColor Cyan
