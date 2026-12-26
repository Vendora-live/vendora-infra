<#
.SYNOPSIS
  Prompts for the 8 user-managed staging secrets and stores them in Azure Key Vault.
.DESCRIPTION
  Values are read hidden and handed to the Azure CLI through a file in a private temporary directory, which is
  overwritten and deleted right after each call. Nothing is printed or placed on a command line.
  Stripe: use the keys of the separate "Vendora Staging" sandbox, never the ones production uses.
  iyzico: sandbox keys only.
  Press Enter on a prompt to skip that secret. A running app reads a new value after a restart of its revision.
.EXAMPLE
  .\put-user-secrets.ps1 -KeyVaultName kv-vendora-abc123 -SkipExisting
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$KeyVaultName,
    [switch]$SkipExisting
)
$ErrorActionPreference = 'Stop'

$names = @(
    'api-mail-api-key',
    'api-stripe-secret-key',
    'api-stripe-webhook-secret-key',
    'api-google-client-id',
    'api-google-client-secret',
    'api-iyzico-api-key',
    'api-iyzico-secret-key',
    'ai-openai-api-key'
)

function ConvertTo-PlainText([securestring]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

$existing = & az keyvault secret list --vault-name $KeyVaultName --query '[].name' -o tsv
if ($LASTEXITCODE -ne 0) { throw "cannot list the secrets of $KeyVaultName" }

$dir = Join-Path ([IO.Path]::GetTempPath()) ('vendora-secret-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir -WhatIf:$false | Out-Null
& icacls $dir /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" | Out-Null
try {
    foreach ($name in $names) {
        if ($SkipExisting -and ($existing -contains $name)) { Write-Host "skip   $name (already exists)"; continue }
        if (-not $PSCmdlet.ShouldProcess($name, 'prompt and store')) { continue }

        $secure = Read-Host -Prompt "Value for $name (Enter = skip)" -AsSecureString
        if ($secure.Length -eq 0) { Write-Host "skip   $name (empty)"; continue }

        $plain = (ConvertTo-PlainText $secure).Trim()
        if ($plain -match '^(sk|rk)_live_') { throw 'live Stripe key refused: staging only takes test keys' }
        $file = Join-Path $dir 'v'
        try {
            [IO.File]::WriteAllText($file, $plain, (New-Object Text.UTF8Encoding $false))
            & az keyvault secret set --vault-name $KeyVaultName --name $name --file $file --encoding utf-8 -o none
            if ($LASTEXITCODE -ne 0) { throw "storing $name failed" }
            Write-Host "stored $name"
        } finally {
            $plain = $null
            if (Test-Path $file) {
                [IO.File]::WriteAllBytes($file, (New-Object byte[] 4096))
                Remove-Item -Force $file
            }
        }
    }
} finally {
    Remove-Item -Recurse -Force $dir -WhatIf:$false -ErrorAction SilentlyContinue
}
