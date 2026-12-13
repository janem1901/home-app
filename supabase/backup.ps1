<#
.SYNOPSIS
  Exports the data of the production database (schema public) to a local folder.

.DESCRIPTION
  Supabase Free has no automatic backups. Run this before every
  `supabase db push --remote`; a Windows scheduled task also runs it monthly
  (see README, section «Backups»).

  Each run writes home-app-data_<date>.sql.zip (data only, COPY statements) and keeps
  the newest $Keep exports. backup.log in the target folder records every run.
  Requires the Supabase CLI, logged in (`supabase login`) and linked to the project.

.EXAMPLE
  powershell -NoProfile -File supabase\backup.ps1
#>
param(
  [string]$Target = (Join-Path $HOME 'Backups\home-app'),
  [int]$Keep = 12
)

$ErrorActionPreference = 'Stop'
# A scheduled task may start with an outdated PATH; reload it so the CLI is found.
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

$repo = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Force -Path $Target | Out-Null
$sql = Join-Path $Target ("home-app-data_{0}.sql" -f (Get-Date -Format 'yyyy-MM-dd_HHmm'))
$zip = "$sql.zip"
$log = Join-Path $Target 'backup.log'

try {
  # The CLI writes status lines to stderr; Windows PowerShell 5.1 would treat them as
  # errors under ErrorActionPreference Stop, so judge the result by the exit code.
  $ErrorActionPreference = 'Continue'
  $output = & supabase db dump --remote --data-only --schema public --use-copy --file $sql --workdir $repo 2>&1 |
    ForEach-Object { "$_" }
  $ErrorActionPreference = 'Stop'
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path $sql)) {
    throw "supabase db dump failed (exit $LASTEXITCODE): $($output | Select-Object -Last 3)"
  }
  Compress-Archive -Path $sql -DestinationPath $zip -Force
  Remove-Item $sql

  Get-ChildItem -Path $Target -Filter 'home-app-data_*.sql.zip' |
    Sort-Object Name -Descending |
    Select-Object -Skip $Keep |
    Remove-Item

  $sizeMb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
  "{0} ok {1} ({2} MB)" -f (Get-Date -Format 's'), (Split-Path -Leaf $zip), $sizeMb | Add-Content -Path $log -Encoding UTF8
  Write-Output "Backup written: $zip ($sizeMb MB)"
}
catch {
  if (Test-Path $sql) { Remove-Item $sql }
  "{0} FAILED {1}" -f (Get-Date -Format 's'), $_.Exception.Message | Add-Content -Path $log -Encoding UTF8
  throw
}
