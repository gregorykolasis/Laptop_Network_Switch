param(
    [switch]$Auto
)

# ChoosePrimaryNework.ps1
# - Interactive (default): choose primary (Internet) + optional secondary (LAN-only),
#   save choice to NetworkPreference.json, apply routing.
# - Auto (-Auto): re-apply last saved choice automatically.
#
# Behavior:
#   - PRIMARY: keeps its gateway; interface metric = 10.
#   - SECONDARY: interface metric = 50; DNS reset.
#   - All default routes (0.0.0.0/0) on NON-primary adapters are removed.
#   - If primary has no default route, tries DHCP renew once before giving up.

# ----- Check for admin -----
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "ERROR: Please run this script in an elevated PowerShell (Run as administrator)." -ForegroundColor Red
    exit 1
}

# ----- Config path (to remember last selection) -----
$configPath = Join-Path $PSScriptRoot 'NetworkPreference.json'

function Show-Status {
    Write-Host "==================== CURRENT ROUTING ====================" -ForegroundColor Cyan
    $defaults = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -AddressFamily IPv4 -ErrorAction SilentlyContinue

    if (-not $defaults) {
        Write-Host "No IPv4 default routes currently configured." -ForegroundColor Yellow
    } else {
        $defaults | Sort-Object RouteMetric | Format-Table -AutoSize `
            DestinationPrefix, NextHop, InterfaceAlias, RouteMetric
    }

    Write-Host ""
    if (Test-Path $configPath) {
        try {
            $cfg = Get-Content $configPath -Raw | ConvertFrom-Json
            Write-Host "Saved configuration (from $configPath):" -ForegroundColor Green
            Write-Host "  Saved Primary:   $($cfg.PrimaryAlias)"
            if ($cfg.SecondaryAlias) {
                Write-Host "  Saved Secondary: $($cfg.SecondaryAlias)"
            } else {
                Write-Host "  Saved Secondary: (none)"
            }
        } catch {
            Write-Host "Saved configuration exists but could not be read. ($configPath)" -ForegroundColor Yellow
        }
    } else {
        Write-Host "No saved configuration file yet ($configPath)." -ForegroundColor Yellow
    }
    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Set-PrimaryConnection {
    param(
        [string]$PrimaryAlias,
        [string]$SecondaryAlias
    )

    if (-not $PrimaryAlias) {
        Write-Host "No primary adapter alias provided. Aborting." -ForegroundColor Red
        return
    }

    Write-Host "Primary (Internet): $PrimaryAlias" -ForegroundColor Green
    if ($SecondaryAlias) {
        Write-Host "Secondary (LAN-only): $SecondaryAlias" -ForegroundColor Yellow
    }

    # --- Ensure primary has a default route; try to auto-fix via DHCP if missing ---
    $primaryDefault = Get-NetRoute -InterfaceAlias $PrimaryAlias -DestinationPrefix "0.0.0.0/0" -AddressFamily IPv4 -ErrorAction SilentlyContinue

    if (-not $primaryDefault) {
        Write-Host "Primary '$PrimaryAlias' has no IPv4 default route. Trying DHCP renew..." -ForegroundColor Yellow

        try {
            & ipconfig /renew "$PrimaryAlias" | Out-Null
            Start-Sleep -Seconds 3
        } catch {
            Write-Host "DHCP renew failed or not applicable. ($_)" -ForegroundColor Red
        }

        $primaryDefault = Get-NetRoute -InterfaceAlias $PrimaryAlias -DestinationPrefix "0.0.0.0/0" -AddressFamily IPv4 -ErrorAction SilentlyContinue
    }

    if (-not $primaryDefault) {
        Write-Host "WARNING: Primary '$PrimaryAlias' STILL has no IPv4 default route after DHCP renew." -ForegroundColor Yellow
        Write-Host "I will NOT remove other default routes to avoid killing your Internet." -ForegroundColor Yellow
        Write-Host "Configure a gateway (DHCP/manual) on '$PrimaryAlias' first, then run this script again." -ForegroundColor Yellow
        return
    }

    # --- At this point, primary DOES have a default route; safe to proceed ---
    Write-Host "Primary '$PrimaryAlias' has a default route. Proceeding..." -ForegroundColor Green

    # Set interface metrics
    Write-Host "Setting low interface metric (10) on '$PrimaryAlias' (preferred for Internet)..." -ForegroundColor Cyan
    Set-NetIPInterface -InterfaceAlias $PrimaryAlias -AddressFamily IPv4 -InterfaceMetric 10 -ErrorAction SilentlyContinue

    if ($SecondaryAlias) {
        Write-Host "Setting higher interface metric (50) on '$SecondaryAlias'..." -ForegroundColor Cyan
        Set-NetIPInterface -InterfaceAlias $SecondaryAlias -AddressFamily IPv4 -InterfaceMetric 50 -ErrorAction SilentlyContinue

        Write-Host "Resetting DNS servers on '$SecondaryAlias'..." -ForegroundColor Cyan
        try {
            Set-DnsClientServerAddress -InterfaceAlias $SecondaryAlias -ResetServerAddresses -ErrorAction SilentlyContinue
        } catch {
            # ignore DNS errors
        }
    }

    # Remove ALL default routes that do NOT belong to the primary adapter
    Write-Host "Removing all non-primary IPv4 default routes (0.0.0.0/0)..." -ForegroundColor Cyan
    $allDefaults = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -AddressFamily IPv4 -ErrorAction SilentlyContinue

    foreach ($route in $allDefaults) {
        if ($route.InterfaceAlias -ne $PrimaryAlias) {
            Write-Host (" - Removing default route: IfIndex={0}, Alias={1}, NextHop={2}, Metric={3}" -f `
                        $route.InterfaceIndex, $route.InterfaceAlias, $route.NextHop, $route.RouteMetric)
            Remove-NetRoute -InterfaceIndex $route.InterfaceIndex `
                            -DestinationPrefix $route.DestinationPrefix `
                            -NextHop $route.NextHop `
                            -RouteMetric $route.RouteMetric `
                            -Confirm:$false -ErrorAction SilentlyContinue
        }
    }

    Write-Host ""
    Write-Host "Done. Current default routes (0.0.0.0) are:" -ForegroundColor Green
    route print | Select-String "0.0.0.0"
}

# ----- Get list of active adapters -----
$adapters = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } | Sort-Object Name

if ($adapters.Count -lt 1) {
    Write-Host "No active network adapters found." -ForegroundColor Red
    exit 1
}

# Always show current status first
Show-Status

# ----- AUTO MODE: re-apply last saved selection -----
if ($Auto) {
    if (-not (Test-Path $configPath)) {
        Write-Host "No saved configuration found ($configPath). Run without -Auto first to choose adapters." -ForegroundColor Yellow
        exit 1
    }

    try {
        $cfg = Get-Content $configPath -Raw | ConvertFrom-Json
    } catch {
        Write-Host "Failed to read or parse $configPath. Delete it and run interactively again." -ForegroundColor Red
        exit 1
    }

    $primaryAlias   = $cfg.PrimaryAlias
    $secondaryAlias = $cfg.SecondaryAlias

    if (-not $primaryAlias) {
        Write-Host "Saved config has no PrimaryAlias. Run interactively again." -ForegroundColor Red
        exit 1
    }

    $primaryAdapter = $adapters | Where-Object { $_.Name -eq $primaryAlias } | Select-Object -First 1
    $secondaryAdapter = $null
    if ($secondaryAlias) {
        $secondaryAdapter = $adapters | Where-Object { $_.Name -eq $secondaryAlias } | Select-Object -First 1
    }

    if (-not $primaryAdapter) {
        Write-Host "Primary adapter '$primaryAlias' is not currently active or present. Run interactively again." -ForegroundColor Red
        exit 1
    }

    $secNameToUse = $null
    if ($secondaryAdapter) {
        $secNameToUse = $secondaryAdapter.Name
    }

    Set-PrimaryConnection -PrimaryAlias $primaryAdapter.Name -SecondaryAlias $secNameToUse
    exit 0
}

# ----- INTERACTIVE MODE -----
Write-Host "Active network adapters:" -ForegroundColor Cyan
for ($i = 0; $i -lt $adapters.Count; $i++) {
    $a = $adapters[$i]
    Write-Host ("  [{0}] Name: {1}  (InterfaceIndex: {2})" -f $i, $a.Name, $a.ifIndex)
}
Write-Host ""

try {
    $primaryIndex = [int](Read-Host "Enter the number of the adapter to use as PRIMARY (Internet)")
} catch {
    Write-Host "Invalid selection for primary adapter (not a number)." -ForegroundColor Red
    exit 1
}

if ($primaryIndex -lt 0 -or $primaryIndex -ge $adapters.Count) {
    Write-Host "Invalid selection for primary adapter (out of range)." -ForegroundColor Red
    exit 1
}
$primary = $adapters[$primaryIndex]

$secondary = $null
if ($adapters.Count -ge 2) {
    $secInput = Read-Host "Enter the number of the adapter to use as SECONDARY (LAN-only), or just press Enter to skip"
    if ($secInput -ne "") {
        try {
            $secondaryIndex = [int]$secInput
        } catch {
            Write-Host "Invalid selection for secondary adapter (not a number)." -ForegroundColor Red
            exit 1
        }

        if ($secondaryIndex -lt 0 -or $secondaryIndex -ge $adapters.Count) {
            Write-Host "Invalid selection for secondary adapter (out of range)." -ForegroundColor Red
            exit 1
        }
        if ($secondaryIndex -eq $primaryIndex) {
            Write-Host "Primary and secondary adapters must be different. Ignoring secondary selection." -ForegroundColor Yellow
        } else {
            $secondary = $adapters[$secondaryIndex]
        }
    }
}

Write-Host ""
Write-Host "Primary (Internet):   $($primary.Name)" -ForegroundColor Green
if ($secondary) {
    Write-Host "Secondary (LAN-only): $($secondary.Name)" -ForegroundColor Yellow
}
Write-Host ""

# Save config (remember choice)
$config = @{
    PrimaryAlias   = $primary.Name
    SecondaryAlias = if ($secondary) { $secondary.Name } else { $null }
}
$config | ConvertTo-Json | Set-Content -Path $configPath -Encoding UTF8

Write-Host "Saved selection to $configPath" -ForegroundColor Cyan

$secondaryNameToUse = $null
if ($secondary) {
    $secondaryNameToUse = $secondary.Name
}
Set-PrimaryConnection -PrimaryAlias $primary.Name -SecondaryAlias $secondaryNameToUse
