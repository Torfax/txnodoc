# =============================================================================
# Installs `torfax` on Windows, from PowerShell. The pair of install.sh:
#
#   irm https://raw.githubusercontent.com/Torfax/txnodoc/main/install.ps1 | iex
#
# Downloads the executable of this machine from the Releases of this repository, checks it against the SHA256SUMS of
# its version and runs `torfax setup --yes`: it installs in %LOCALAPPDATA%\Programs\Torfax, with no administrator,
# starts at login and says how to join the computer to an account of torfax.app.
#
# TORFAX_NO_SETUP=1        only the executable, left in Downloads, and nothing about an account
# TORFAX_VERSION=X.Y.Z     that version and not the latest
# TORFAX_DOWNLOAD_BASE=... another place with the same files, SHA256SUMS included
# =============================================================================
# In a block of its own: `irm | iex` runs in the person's session, and nothing of it is left changed.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$releases = 'https://github.com/Torfax/txnodoc/releases'
$version = $env:TORFAX_VERSION
$from = if ($env:TORFAX_DOWNLOAD_BASE) { $env:TORFAX_DOWNLOAD_BASE.TrimEnd('/') }
  elseif ($version) { "$releases/download/v$version" }
  else { "$releases/latest/download" }

$arch = switch ($env:PROCESSOR_ARCHITECTURE) { 'AMD64' { 'x64' } 'ARM64' { 'arm64' } default { $null } }
if (-not $arch) { Write-Host "Torfax Client: no hay un ejecutable para $($env:PROCESSOR_ARCHITECTURE) todavia."; return }

$dir = Join-Path ([IO.Path]::GetTempPath()) ("torfax-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir | Out-Null
$exe = Join-Path $dir 'torfax.exe'

try {
  # SHA256SUMS says which file is the one of this machine, its version and its digest.
  $sums = Join-Path $dir 'SHA256SUMS'
  Invoke-WebRequest -Uri "$from/SHA256SUMS" -OutFile $sums -UseBasicParsing
  $wanted = if ($version) { [regex]::Escape($version) } else { '[0-9][0-9.]*' }
  $line = Get-Content $sums | Where-Object { $_ -match "^[0-9a-f]{64}  torfax-$wanted-windows-$arch\.exe$" } | Select-Object -Last 1
  if (-not $line) { Write-Host "Torfax Client: no hay un ejecutable para Windows $arch en $from."; return }
  $said, $file = $line -split '  ', 2
  $version = $file -replace "^torfax-|-windows-$arch\.exe$", ''
  # With the version in the address: if another one comes out right now, this is still the file of that digest.
  if (-not $env:TORFAX_DOWNLOAD_BASE) { $from = "$releases/download/v$version" }

  Write-Host "Bajando Torfax Client $version (Windows, $arch)..."
  Invoke-WebRequest -Uri "$from/$file" -OutFile $exe -UseBasicParsing
  $got = (Get-FileHash -Algorithm SHA256 -Path $exe).Hash.ToLower()
  if ($said -ne $got) { Write-Host 'La suma SHA-256 no coincide: no lo instalo.'; return }

  if ($env:TORFAX_NO_SETUP) {
    $kept = Join-Path ([Environment]::GetFolderPath('UserProfile')) "Downloads\$file"
    Copy-Item $exe $kept -Force
    Write-Host "Listo: $kept"
    return
  }
  # Pasting this command was already the person's act: setup does not ask again.
  & $exe setup --yes
} finally {
  Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
}
}
