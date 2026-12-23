<#
.SYNOPSIS
  Uploads the clean seed dump and the 6 product images to the Azure file shares of azure-base.
.EXAMPLE
  .\upload-seed.ps1 -StorageAccount stvendoradataabc123 -DumpFile C:\Users\me\vendora-staging\vendora_test.dump
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$StorageAccount,
    [Parameter(Mandatory)][string]$DumpFile,
    [string]$FrontendRepo,
    [string]$Commit = '454d23f',
    [string[]]$Images = @(
        'Black-Oversize-Hoodie.jpg', 'MacBook-Air-M3.jpg', 'Samsung-S24-Ultra.webp',
        'Slim-Fit-Blue-Jeans.webp', 'V-Neck-White-T-Shirt.webp', 'iPhone-15-Pro.webp'
    )
)
$ErrorActionPreference = 'Stop'
# Not a parameter default: Windows PowerShell 5.1 leaves $PSScriptRoot empty there.
if (-not $FrontendRepo) { $FrontendRepo = Join-Path $PSScriptRoot '..\..\..\vendora-frontend' }
# Only the file made by make-test-dump.ps1 may leave this machine.
if ((Split-Path $DumpFile -Leaf) -ne 'vendora_test.dump') { throw 'expected vendora_test.dump, the output of make-test-dump.ps1' }

function Send-File([string]$Share, [string]$Source, [string]$Name) {
    & az storage file upload --account-name $StorageAccount --share-name $Share --source $Source --path $Name --no-progress --only-show-errors -o none
    if ($LASTEXITCODE -ne 0) { throw "upload failed: $Share/$Name" }
    Write-Host "uploaded $Share/$Name"
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vendora-seed-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Send-File 'seed' (Resolve-Path $DumpFile).Path 'vendora_test.dump'
    foreach ($name in $Images) {
        $file = Join-Path $tmp $name
        # git show writes raw bytes: redirect through cmd, PowerShell would re-encode them.
        & cmd.exe /c "git -C `"$FrontendRepo`" show $Commit~1:public/assets/images/$name > `"$file`""
        if ($LASTEXITCODE -ne 0) { throw "git show failed for $name" }
        Send-File 'uploads' $file $name
    }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
