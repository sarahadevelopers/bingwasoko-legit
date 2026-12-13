param([switch]$Apply)

$ErrorActionPreference = "Stop"

$schema = @(
    @{id=1;  title='1GB';             price=19;   type='data'    },
    @{id=2;  title='250MB';           price=20;   type='data'    },
    @{id=3;  title='400MB';           price=49;   type='data'    },
    @{id=4;  title='1GB';             price=55;   type='data'    },
    @{id=5;  title='1.5GB';           price=99;   type='data'    },
    @{id=6;  title='1.5GB';           price=52;   type='data'    },
    @{id=7;  title='1GB Tunukiwa';    price=22;   type='data'    },
    @{id=8;  title='750MB + 50 SMS';  price=50;   type='data'    },
    @{id=9;  title='1.5GB Tunukiwa';  price=105;  type='data'    },
    @{id=10; title='45 Mins';         price=23;   type='minutes' },
    @{id=11; title='60 Mins';         price=53;   type='minutes' },
    @{id=12; title='100 Mins';        price=100;  type='minutes' },
    @{id=13; title='250 Mins';        price=210;  type='minutes' },
    @{id=14; title='300 Mins';        price=500;  type='minutes' },
    @{id=15; title='800 Mins';        price=980;  type='minutes' },
    @{id=16; title='1250 Mins';       price=1050; type='minutes' },
    @{id=17; title='2.5GB';           price=250;  type='data'    },
    @{id=18; title='7GB';             price=495;  type='data'    },
    @{id=19; title='8GB + 400 Mins';  price=1000; type='data'    },
    @{id=20; title='21GB';            price=1010; type='data'    },
    @{id=21; title='20 SMS';          price=5;    type='sms'     },
    @{id=22; title='200 SMS';         price=10;   type='sms'     },
    @{id=23; title='1000 SMS';        price=30;   type='sms'     },
    @{id=24; title='1500 SMS';        price=101;  type='sms'     }
)

$files = Get-ChildItem .\product\*.html
$backupStamp = Get-Date -Format "yyyyMMdd-HHmmss"

if ($Apply) {
    Copy-Item .\product ".\_backup_product_$backupStamp" -Recurse
    Write-Host "Backup created: _backup_product_$backupStamp`n" -ForegroundColor Green
}

$substituted = 0
$wouldFix = 0
$skipped = @()
$mismatches = @()

foreach ($f in $files) {
    $raw = Get-Content $f.FullName -Raw

    if ($raw -notmatch '\{\{BUNDLE_ID\}\}') {
        Write-Host ("{0,-50} SKIP (already fixed)" -f $f.Name) -ForegroundColor DarkGray
        continue
    }

    $titleMatch = [regex]::Match($raw, 'data-bundle-title="([^"]+)"')
    $priceMatch = [regex]::Match($raw, 'data-bundle-price="(\d+)"')

    if (-not $titleMatch.Success -or -not $priceMatch.Success) {
        Write-Host ("{0,-50} SKIP (missing data-bundle-title/price)" -f $f.Name) -ForegroundColor Red
        $skipped += $f.Name
        continue
    }

    $title = $titleMatch.Groups[1].Value.Trim()
    $price = [int]$priceMatch.Groups[1].Value

    $match = $schema | Where-Object { $_.title -eq $title -and $_.price -eq $price } | Select-Object -First 1

    if (-not $match) {
        Write-Host ("{0,-50} NO MATCH for '{1}' @ {2} KES" -f $f.Name, $title, $price) -ForegroundColor Yellow
        $skipped += $f.Name
        continue
    }

    # Detect filename-vs-content mismatch (warning only, does not block)
    $filenameHints = $f.BaseName -replace '-', ' '
    $contentLower = "$title $price".ToLower()
    $filenameLower = $f.BaseName.ToLower()
    # Flag if filename mentions "gb" or "mb" but content is in SMS/Mins, or vice versa
    $filenameIsData = $filenameLower -match '\d+(-)?(gb|mb)'
    $contentIsData = $match.type -eq 'data'
    $filenameIsSms = $filenameLower -match 'sms'
    $contentIsSms = $match.type -eq 'sms'
    $filenameIsMins = $filenameLower -match 'mins?|calls?'
    $contentIsMins = $match.type -eq 'minutes'

    $isMismatch = ($filenameIsData -and -not $contentIsData) -or
                  ($filenameIsSms -and -not $contentIsSms) -or
                  ($filenameIsMins -and -not $contentIsMins)

    $residual = ([regex]::Matches(($raw -replace '\{\{BUNDLE_ID\}\}', $match.id -replace '\{\{PRODUCT_TYPE\}\}', $match.type), '\{\{')).Count

    $marker = if ($isMismatch) { "MISMATCH" } else { "" }
    $color = if ($isMismatch) { 'Yellow' } elseif ($residual -eq 0) { 'Green' } else { 'Red' }

    Write-Host ("{0,-50} id={1,-2} type={2,-7}  ({3} KES, {4})  {5}  residual:{6}" -f `
        $f.Name, $match.id, $match.type, $price, $title, $marker, $residual) -ForegroundColor $color

    if ($isMismatch) { $mismatches += $f.Name }

    $newRaw = $raw -replace '\{\{BUNDLE_ID\}\}', $match.id -replace '\{\{PRODUCT_TYPE\}\}', $match.type

    if ($residual -eq 0) {
        $wouldFix++
        if ($Apply) {
            Set-Content $f.FullName $newRaw -NoNewline
            $substituted++
        }
    }
}

Write-Host "`n=== SUMMARY ===" -ForegroundColor Cyan
if ($Apply) {
    Write-Host "Files fixed: $substituted / $($files.Count)" -ForegroundColor Green
} else {
    Write-Host "Files that WOULD be fixed: $wouldFix / $($files.Count)" -ForegroundColor Green
    Write-Host "(dry run - run with -Apply to write changes)" -ForegroundColor Yellow
}
if ($skipped.Count -gt 0) {
    Write-Host "`nNeeds manual review (no match): $($skipped.Count)" -ForegroundColor Yellow
    $skipped | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
}
if ($mismatches.Count -gt 0) {
    Write-Host "`nWARNING: filename-vs-content mismatch on $($mismatches.Count) files (fix these AFTER payment fix):" -ForegroundColor Yellow
    $mismatches | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
}
