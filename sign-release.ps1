# Signs LGModsMapDoctor.exe on a draft GitHub release and publishes the release.
# Needs the GitHub CLI logged in (gh auth login), and SimplySign Desktop running and logged in, as that's what
# gives Windows the certificate.
#
#   powershell -ExecutionPolicy Bypass -File sign-release.ps1 v0.4.0

param([Parameter(Mandatory)][string]$Tag)

$ErrorActionPreference = 'Stop'
$repo = 'LGModsFiveM/MapDoctor'

$cert = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert |
    Where-Object { $_.Subject -like 'CN=Open Source Developer*' -and $_.HasPrivateKey -and $_.NotAfter -gt (Get-Date) } |
    Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw "Can't find the signing certificate. Is SimplySign Desktop running and logged in?" }

$draft = gh release view $Tag --repo $repo --json isDraft --jq .isDraft
if ($LASTEXITCODE) { throw "There's no release for $Tag yet. Push the tag and wait for the Release workflow to finish." }
if ($draft -ne 'true') { throw "$Tag is already published." }

$dir = Join-Path $env:TEMP "MapDoctor-$Tag"
$exe = Join-Path $dir 'LGModsMapDoctor.exe'
gh release download $Tag --repo $repo --pattern LGModsMapDoctor.exe --dir $dir --clobber
if ($LASTEXITCODE) { throw "Couldn't download LGModsMapDoctor.exe from the $Tag draft." }

$signed = Set-AuthenticodeSignature $exe -Certificate $cert -HashAlgorithm SHA256 -TimestampServer 'http://time.certum.pl'
if ($signed.Status -ne 'Valid') { throw "Signing failed: $($signed.StatusMessage)" }
if (-not (Get-AuthenticodeSignature $exe).TimeStamperCertificate) { throw "The exe was signed but Certum's timestamp server didn't answer. Try again." }

gh release upload $Tag $exe --repo $repo --clobber
if ($LASTEXITCODE) { throw "Couldn't upload the signed exe. It's at $exe if you want to upload it by hand." }
gh release edit $Tag --repo $repo --draft=false
if ($LASTEXITCODE) { throw "The signed exe is uploaded but the release is still a draft. Publish it on GitHub." }

Remove-Item $dir -Recurse
"Signed and published $Tag"
