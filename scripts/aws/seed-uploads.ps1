<#
.SYNOPSIS
  Restores the 6 product images that were removed from vendora-frontend (commit 454d23f, taken from its parent) into s3://<ops>/uploads/.
.EXAMPLE
  .\seed-uploads.ps1 -OpsBucket vendora-ops-123456789012 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$OpsBucket,
    [string]$FrontendRepo = (Join-Path $PSScriptRoot '..\..\..\vendora-frontend'),
    [string]$Commit = '454d23f',
    [string]$Region = 'eu-central-1',
    [string[]]$Images = @(
        'Black-Oversize-Hoodie.jpg', 'MacBook-Air-M3.jpg', 'Samsung-S24-Ultra.webp',
        'Slim-Fit-Blue-Jeans.webp', 'V-Neck-White-T-Shirt.webp', 'iPhone-15-Pro.webp'
    )
)
$ErrorActionPreference = 'Stop'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("vendora-seed-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -WhatIf:$false | Out-Null
try {
    foreach ($name in $Images) {
        $file = Join-Path $tmp $name
        if ($PSCmdlet.ShouldProcess("s3://$OpsBucket/uploads/$name", "extract from $Commit~1 and upload")) {
            # git show writes raw bytes: redirect through cmd to avoid PowerShell re-encoding the binary.
            & cmd.exe /c "git -C `"$FrontendRepo`" show $Commit~1:public/assets/images/$name > `"$file`""
            if ($LASTEXITCODE -ne 0) { throw "git show failed for $name" }
            & aws s3 cp $file "s3://$OpsBucket/uploads/$name" --region $Region --only-show-errors
            if ($LASTEXITCODE -ne 0) { throw "upload failed for $name" }
            Write-Host "uploaded $name"
        }
    }
} finally {
    Remove-Item -Recurse -Force $tmp -WhatIf:$false -ErrorAction SilentlyContinue
}
