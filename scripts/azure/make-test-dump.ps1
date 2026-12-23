<#
.SYNOPSIS
  Builds the staging seed dump: a copy of the local Vendora database without personal data.
.DESCRIPTION
  1. pg_dump of the local database (read only; token DATA is never read)
  2. restore into a temporary local database vendora_test_anon
  3. sanitize.sql, then verify-sanitized.sql (any personal data left = stop, no dump)
  4. row counts must equal the original
  5. pg_dump of the clean copy -> <OutDir>\vendora_test.dump, temporary database and raw dump deleted
  The original database is never written to. Keep OutDir outside every git repository.
.EXAMPLE
  .\make-test-dump.ps1 -OutDir C:\Users\me\vendora-staging
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutDir,
    [string]$LocalHost = 'localhost',
    [int]$LocalPort = 5432,
    [string]$SourceDatabase = 'vendora_db',
    [string]$User = 'postgres'
)
$ErrorActionPreference = 'Stop'
$tempDb = 'vendora_test_anon'
if ($SourceDatabase -eq $tempDb) { throw "source and temporary database are the same: $tempDb" }

function ConvertTo-PlainText([securestring]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}
function Assert-Exit([string]$What) { if ($LASTEXITCODE -ne 0) { throw "$What failed" } }
function Read-Email([string]$Label) {
    $m = (Read-Host -Prompt "E-mail of the $Label test account").Trim()
    if ($m -notmatch '^[^@\s'']+@[^@\s'']+\.[^@\s'']+$') { throw "not an e-mail address: $m" }
    return $m
}
function Get-Counts([string]$Db) {
    $sql = "SELECT (SELECT count(*) FROM products) || ' products, ' || (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM users) || ' users'"
    $r = & psql -X -q -t -A @conn -d $Db -c $sql
    Assert-Exit "row count of $Db"
    return $r
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path $OutDir).Path
$dump = Join-Path $OutDir 'vendora_test.dump'
$raw = Join-Path $OutDir 'raw.tmp.dump'
$conn = @('-h', $LocalHost, '-p', $LocalPort, '-U', $User)

$mails = @((Read-Email 'buyer (INDIVIDUAL)'), (Read-Email 'seller (CORPORATE)'), (Read-Email 'ADMIN'))
if (($mails | ForEach-Object { $_.ToLower() } | Sort-Object -Unique).Count -ne 3) { throw 'the three addresses must be different (you+buyer@..., you+seller@..., you+admin@...)' }
$testPw = ConvertTo-PlainText (Read-Host -Prompt 'One password for all staging accounts (12+ characters)' -AsSecureString)
if ($testPw.Length -lt 12) { throw 'password too short' }

$created = $false
try {
    $env:PGPASSWORD = ConvertTo-PlainText (Read-Host -Prompt "Password of local Postgres user $User" -AsSecureString)
    $env:PGCLIENTENCODING = 'UTF8'

    $exists = & psql -X -q -t -A @conn -d postgres -c "SELECT count(*) FROM pg_database WHERE datname = '$tempDb'"
    Assert-Exit 'connection to the local Postgres'
    if ($exists -ne '0') { throw "database $tempDb already exists; look at it and drop it yourself, then run again" }

    & pg_dump -Fc --no-owner --no-acl --exclude-table-data=refresh_tokens --exclude-table-data=verification_tokens @conn -d $SourceDatabase -f $raw
    Assert-Exit 'pg_dump of the source'
    & psql -X -q -v ON_ERROR_STOP=1 @conn -d postgres -c "CREATE DATABASE $tempDb"
    Assert-Exit 'CREATE DATABASE'
    $created = $true
    & pg_restore --no-owner --no-acl --exit-on-error @conn -d $tempDb $raw
    Assert-Exit 'pg_restore into the temporary database'

    # Values go through stdin, never onto a command line.
    $q = { param($v) "'" + $v.Replace("'", "''") + "'" }
    $settings = "SET vendora.mail_individual = $(& $q $mails[0]);`nSET vendora.mail_corporate = $(& $q $mails[1]);`n" +
                "SET vendora.mail_admin = $(& $q $mails[2]);`nSET vendora.password = $(& $q $testPw);`n"
    $dir = $PSScriptRoot -replace '\\', '/'
    $script = "\set ON_ERROR_STOP on`nBEGIN;`n$settings\i '$dir/sanitize.sql'`nCOMMIT;`n\i '$dir/verify-sanitized.sql'`n"
    $OutputEncoding = New-Object Text.UTF8Encoding $false
    $script | & psql -X -q -v ON_ERROR_STOP=1 @conn -d $tempDb -f -
    Assert-Exit 'sanitize / verify (no dump was written)'

    $before = Get-Counts $SourceDatabase
    $after = Get-Counts $tempDb
    if ($before -ne $after) { throw "row counts differ: $before / $after" }

    & pg_dump -Fc --no-owner --no-acl @conn -d $tempDb -f $dump
    Assert-Exit 'pg_dump of the clean copy'
    Write-Host "OK  $after"
    Write-Host "OK  $dump"
} finally {
    if ($created) { & psql -X -q @conn -d postgres -c "DROP DATABASE $tempDb" }
    if (Test-Path $raw) { Remove-Item -Force $raw }
    Remove-Item Env:\PGPASSWORD, Env:\PGCLIENTENCODING -ErrorAction SilentlyContinue
    $testPw = $null
}
