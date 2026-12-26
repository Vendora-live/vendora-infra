<#
.SYNOPSIS
  Prompts for the 9 user-managed secrets and stores them in SSM Parameter Store (SecureString).
.DESCRIPTION
  Values are read with Read-Host -AsSecureString (never echoed, not in shell history) and handed to the
  AWS CLI through a temporary --cli-input-json file (so they never appear on a command line). The file lives
  in a private directory (current user only), is overwritten and deleted right after each call.
  Run with the AWS profile that may write /vendora/prod/*. Press Enter on a prompt to skip that parameter.
  iyzico (its own sandbox account, not the one of staging) and Firebase are optional: without them the backend
  does not offer iyzico / sends no push messages.
.EXAMPLE
  .\put-user-secrets.ps1 -SkipExisting      # only asks for parameters that do not exist yet
  .\put-user-secrets.ps1 -WhatIf            # shows what would be asked/written
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Region = 'eu-central-1',
    [switch]$SkipExisting
)
$ErrorActionPreference = 'Stop'

$names = @(
    '/vendora/prod/api/MAIL_API_KEY',
    '/vendora/prod/api/STRIPE_SECRET_KEY',
    '/vendora/prod/api/STRIPE_WEBHOOK_SECRET_KEY',
    '/vendora/prod/api/GOOGLE_CLIENT_ID',
    '/vendora/prod/api/GOOGLE_CLIENT_SECRET',
    '/vendora/prod/api/IYZICO_API_KEY',
    '/vendora/prod/api/IYZICO_SECRET_KEY',
    '/vendora/prod/api/FIREBASE_CREDENTIALS',
    '/vendora/prod/ai/OPENAI_API_KEY'
)

function ConvertTo-PlainText([securestring]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# The service account file is long and has line breaks: ask for its path, store it as one line.
function Read-FirebaseKey([string]$Name) {
    $path = (Read-Host -Prompt "Path of the Firebase service account JSON for $Name (Enter = skip)").Trim().Trim('"')
    if (-not $path) { return '' }
    $json = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $path).ProviderPath)
    if (($json | ConvertFrom-Json).type -ne 'service_account') { throw 'not a Firebase service account file' }
    return 'base64:' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json))
}

function Test-ParameterExists([string]$Name) {
    # PowerShell 5.1 turns redirected native stderr into a terminating error under 'Stop'.
    $ErrorActionPreference = 'Continue'
    & aws ssm get-parameter --name $Name --region $Region --query 'Parameter.Name' --output text 2>$null | Out-Null
    return ($LASTEXITCODE -eq 0)
}

$dir = Join-Path ([IO.Path]::GetTempPath()) ("vendora-secret-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir -WhatIf:$false | Out-Null
& icacls $dir /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" | Out-Null
try {
    foreach ($name in $names) {
        if ($SkipExisting -and (Test-ParameterExists $name)) {
            Write-Host "skip   $name (already exists)"
            continue
        }
        if (-not $PSCmdlet.ShouldProcess($name, 'prompt and put SecureString parameter')) { continue }

        if ($name -like '*/FIREBASE_CREDENTIALS') { $plain = Read-FirebaseKey $name }
        else { $plain = ConvertTo-PlainText (Read-Host -Prompt "Value for $name (Enter = skip)" -AsSecureString) }
        if (-not $plain) { Write-Host "skip   $name (empty)"; continue }

        $file = Join-Path $dir 'p.json'
        try {
            @{ Name = $name; Value = $plain; Type = 'SecureString'; Overwrite = $true } |
                ConvertTo-Json -Compress | Set-Content -Path $file -Encoding ASCII
            $uri = 'file://' + ($file -replace '\\', '/')
            & aws ssm put-parameter --cli-input-json $uri --region $Region --output text --query Version | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "put-parameter failed for $name" }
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
