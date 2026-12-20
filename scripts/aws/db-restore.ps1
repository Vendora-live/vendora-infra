<#
.SYNOPSIS
  Copies the local Vendora database into the empty RDS instance through an SSM port-forward.
.DESCRIPTION
  1. pg_dump -Fc of the local database (refresh/verification token DATA excluded)
  2. SSM port-forward (AWS-StartPortForwardingSessionToRemoteHost) via the api instance -> RDS, local port 15432
  3. rds-roles.sql: creates vendora_app / vendora_ai (passwords read from SSM, fed to psql over stdin)
  4. pg_restore --no-owner --role=vendora_app, then rds-roles.sql again (grants need the tables)
  5. row-count comparison
  6. closes the tunnel
  Run it while the app is NOT running (app_autostart=false), otherwise Flyway/the app races the restore.
  No password is ever placed on a command line; PGPASSWORD only lives in this process' environment.
.EXAMPLE
  .\db-restore.ps1 -InstanceId i-0abc -RdsEndpoint vendora.xyz.eu-central-1.rds.amazonaws.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$InstanceId,
    [Parameter(Mandatory)][string]$RdsEndpoint,
    [string]$Region = 'eu-central-1',
    [string]$LocalHost = 'localhost',
    [int]$LocalPort = 5432,
    [string]$LocalDatabase = 'vendora_db',
    [string]$LocalUser = 'postgres',
    [string]$RdsDatabase = 'vendora_db',
    [string]$MasterUser = 'vendora_admin',
    [int]$TunnelPort = 15432,
    [string]$DumpFile = (Join-Path ([IO.Path]::GetTempPath()) 'vendora_db.dump'),
    [switch]$SkipDump   # reuse an existing $DumpFile
)
$ErrorActionPreference = 'Stop'
$rolesSql = (Resolve-Path (Join-Path $PSScriptRoot 'rds-roles.sql')).Path -replace '\\', '/'

function ConvertTo-PlainText([securestring]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}
function Get-SsmSecret([string]$Name) {
    $v = & aws ssm get-parameter --name $Name --with-decryption --region $Region --query Parameter.Value --output text
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrEmpty($v)) { throw "cannot read SSM parameter $Name" }
    return $v
}
function Invoke-Pg([string]$Password, [scriptblock]$Body) {
    $env:PGPASSWORD = $Password
    try { & $Body } finally { Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue }
}
function Get-Counts([string]$Hostname, [int]$Port, [string]$User, [string]$Db, [string]$Password) {
    $tables = 'products', 'orders', 'users', 'refresh_tokens', 'verification_tokens'
    $res = [ordered]@{}
    foreach ($t in $tables) {
        Invoke-Pg $Password {
            $res[$t] = [int64](& psql -X -q -t -A -h $Hostname -p $Port -U $User -d $Db -c "SELECT count(*) FROM public.$t")
        }
        if ($LASTEXITCODE -ne 0) { throw "count failed for $t on $Hostname`:$Port" }
    }
    return $res
}

$tunnel = $null
try {
    # 1. local dump
    $localPw = $null
    if (-not $WhatIfPreference) {
        $localPw = ConvertTo-PlainText (Read-Host -Prompt "Password of local Postgres user $LocalUser" -AsSecureString)
    }
    if (-not $SkipDump) {
        if ($PSCmdlet.ShouldProcess("$LocalHost`:$LocalPort/$LocalDatabase", "pg_dump -> $DumpFile")) {
            Invoke-Pg $localPw {
                & pg_dump -Fc --no-owner --no-acl --exclude-table-data=refresh_tokens --exclude-table-data=verification_tokens `
                    -h $LocalHost -p $LocalPort -U $LocalUser -d $LocalDatabase -f $DumpFile
            }
            if ($LASTEXITCODE -ne 0) { throw 'pg_dump failed' }
        }
    }

    # 2. tunnel
    if ($PSCmdlet.ShouldProcess("$InstanceId -> $RdsEndpoint`:5432", "open SSM port-forward on localhost:$TunnelPort")) {
        $params = "host=$RdsEndpoint,portNumber=5432,localPortNumber=$TunnelPort"
        $tunnel = Start-Process -FilePath 'aws' -PassThru -WindowStyle Hidden -ArgumentList @(
            'ssm', 'start-session', '--target', $InstanceId, '--region', $Region,
            '--document-name', 'AWS-StartPortForwardingSessionToRemoteHost', '--parameters', $params)
        $deadline = (Get-Date).AddSeconds(60)
        do {
            Start-Sleep -Seconds 2
            $open = (Test-NetConnection -ComputerName 'localhost' -Port $TunnelPort -WarningAction SilentlyContinue).TcpTestSucceeded
        } until ($open -or (Get-Date) -gt $deadline)
        if (-not $open) { throw "tunnel did not come up on port $TunnelPort (is session-manager-plugin installed?)" }

        $master = Get-SsmSecret '/vendora/prod/admin/DB_MASTER_PASSWORD'
        $appPw  = Get-SsmSecret '/vendora/prod/api/DB_PASS'
        $aiPw   = Get-SsmSecret '/vendora/prod/ai/DB_PASSWORD'

        # 3 + 4. roles -> restore -> grants. Passwords reach psql over stdin only.
        $rolesScript = "\set app_password '" + $appPw.Replace("'", "''") + "'`n" +
                       "\set ai_password '"  + $aiPw.Replace("'", "''")  + "'`n" +
                       "\i $rolesSql`n"
        $applyRoles = {
            Invoke-Pg $master {
                $rolesScript | & psql -X -q -v ON_ERROR_STOP=1 -h localhost -p $TunnelPort -U $MasterUser -d $RdsDatabase -f -
            }
            if ($LASTEXITCODE -ne 0) { throw 'rds-roles.sql failed' }
        }
        & $applyRoles
        if ($PSCmdlet.ShouldProcess($RdsDatabase, "pg_restore $DumpFile as vendora_app")) {
            Invoke-Pg $master {
                & pg_restore --no-owner --role=vendora_app -h localhost -p $TunnelPort -U $MasterUser -d $RdsDatabase $DumpFile
            }
            if ($LASTEXITCODE -ne 0) { throw 'pg_restore failed (warnings about existing objects mean the target was not empty)' }
        }
        & $applyRoles   # grants for the freshly restored tables

        # 5. row counts
        $local  = Get-Counts $LocalHost $LocalPort $LocalUser $LocalDatabase $localPw
        $remote = Get-Counts 'localhost' $TunnelPort $MasterUser $RdsDatabase $master
        $ok = $true
        foreach ($t in 'products', 'orders', 'users') {
            $match = ($local[$t] -eq $remote[$t])
            if (-not $match) { $ok = $false }
            '{0,-20} local={1,-8} rds={2,-8} {3}' -f $t, $local[$t], $remote[$t], $(if ($match) { 'OK' } else { 'MISMATCH' })
        }
        foreach ($t in 'refresh_tokens', 'verification_tokens') {
            $zero = ($remote[$t] -eq 0)
            if (-not $zero) { $ok = $false }
            '{0,-20} rds={1,-8} expected=0 {2}' -f $t, $remote[$t], $(if ($zero) { 'OK' } else { 'NOT EMPTY' })
        }
        if (-not $ok) { throw 'row count verification failed' }
        Write-Host 'Restore verified.'
    }
} finally {
    # 6. close the tunnel
    if ($tunnel -and -not $tunnel.HasExited) { & taskkill /PID $tunnel.Id /T /F | Out-Null }
    Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
}
