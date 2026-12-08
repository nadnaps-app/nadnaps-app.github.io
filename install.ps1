# NADNAPS for Windows: the one-line install. Paste into PowerShell (Start > type PowerShell > Enter):
#
#     irm https://nadnaps-app.github.io/install.ps1 | iex
#
# It reads https://nadnaps-app.github.io/windows.json (the newest version: its Setup file's address and SHA-256),
# downloads that Setup file, checks its SHA-256, and runs it silently for this Windows user (no administrator
# rights): NADNAPS with its own Python in AppData\Local\Programs\NADNAPS, a Start menu entry, the `nadnaps` command,
# and Uninstall in Settings > Apps. Then it opens NADNAPS, which builds its database by itself the first time.
# Run the same line again to update; your data and settings stay.
#
# A file downloaded by PowerShell carries no "from the internet" mark, so Windows shows no SmartScreen or
# "Unknown Publisher" prompt; the SHA-256 from the manifest is what makes sure the file is the one published.
#
# Rules for a script run through `irm | iex` (2026-12-05): everything inside one & { } block (its settings do not
# leak into the user's PowerShell), never `exit` (it would close the user's window: return instead), no param()
# (overrides come from environment variables), ASCII only (Windows PowerShell 5.1 reads a BOM-less file in the
# system code page), TLS 1.2 forced (5.1 may default to TLS 1.0, which GitHub refuses), no progress bar (it slows
# 5.1's downloads to a crawl).
#
# Overrides, for testing only:
#   NADNAPS_MANIFEST   another manifest address (https only)
#   NADNAPS_SETUP      a Setup file already on disk instead of the download (its SHA-256 is still checked when
#                      NADNAPS_SETUP_SHA256 is set)
#   NADNAPS_NO_LAUNCH  1 = do not open NADNAPS at the end
#   NADNAPS_KEY        the licence key, written so the first open is already activated (else NADNAPS asks for it)

& {
    $ErrorActionPreference = "Stop"
    $ProgressPreference = "SilentlyContinue"
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072   # TLS 1.2

    $Manifest = "https://nadnaps-app.github.io/windows.json"
    if ($env:NADNAPS_MANIFEST) { $Manifest = $env:NADNAPS_MANIFEST }
    $App = Join-Path $env:LOCALAPPDATA "Programs\NADNAPS"
    $Python = Join-Path $App "python\python.exe"

    function Say([string]$text) { Write-Host $text }

    Say ""
    Say "NADNAPS: research and backtesting for NSE (India) stocks."
    Say "Information only, not investment advice. NADNAPS gives no buy or sell recommendations; past results do not"
    Say "predict future returns. So far no rule tested in NADNAPS has shown an edge over random picks."
    Say ""

    if ([Environment]::OSVersion.Version.Major -lt 10 -or -not [Environment]::Is64BitOperatingSystem) {
        Say "NADNAPS needs 64-bit Windows 10 or 11."
        return
    }

    # Windows cannot replace files a running program has open: the app, an update or the evening update
    $busy = Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and $_.Path.StartsWith($App + "\", [StringComparison]::OrdinalIgnoreCase) }
    if ($busy) {
        Say "NADNAPS is running (the app, or an update). Close it, wait for an update to finish, then paste the line again."
        return
    }

    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("nadnaps-install-" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try {
        $want = $env:NADNAPS_SETUP_SHA256
        if ($env:NADNAPS_SETUP) {
            $setup = $env:NADNAPS_SETUP
            $version = "(local file)"
        } else {
            if (-not $Manifest.StartsWith("https://")) { throw "The manifest address must start with https://" }
            Say "Looking up the newest version..."
            $m = Invoke-RestMethod -Uri $Manifest -UseBasicParsing
            if (-not $m.version -or -not $m.url -or -not $m.sha256) { throw "The version list at $Manifest is incomplete." }
            if (-not ([string]$m.url).StartsWith("https://")) { throw "The download address must start with https://" }
            $version = [string]$m.version
            $want = [string]$m.sha256
            $setup = Join-Path $tmp "NADNAPS-Setup-$version.exe"
            Say "Downloading NADNAPS $version..."
            Invoke-WebRequest -Uri ([string]$m.url) -OutFile $setup -UseBasicParsing
        }
        if (-not (Test-Path $setup)) { throw "No Setup file at $setup" }
        if ($want) {
            $got = (Get-FileHash -Algorithm SHA256 $setup).Hash.ToLower()
            if ($got -ne $want.ToLower()) {
                throw "The downloaded file is not the one published (SHA-256 $got, expected $want). Nothing was installed. Try again later."
            }
        }

        Say "Installing NADNAPS $version for this Windows user (no administrator rights needed)..."
        $log = Join-Path $tmp "setup.log"
        $p = Start-Process -FilePath $setup -Wait -PassThru -ArgumentList @(
            "/VERYSILENT", "/SUPPRESSMSGBOXES", "/CURRENTUSER", "/NORESTART", "/SP-", "/LOG=`"$log`"")
        if ($p.ExitCode -ne 0 -or -not (Test-Path $Python)) {
            if (Test-Path $log) { Get-Content $log -Tail 15 | ForEach-Object { Say "  $_" } }
            throw "Setup did not finish (exit $($p.ExitCode))."
        }
        $installed = (& $Python -X utf8 -m nadnaps --version 2>$null | Out-String).Trim()
        if (-not $installed) { throw "NADNAPS was installed but does not start. Send the log: $log" }

        # the `nadnaps` command in this window too (Setup put it on PATH for windows opened from now on)
        $bin = Join-Path $App "bin"
        if (-not (($env:Path -split ";") -contains $bin)) { $env:Path = $env:Path.TrimEnd(";") + ";" + $bin }

        Say ""
        Say "Done: $installed."
        Say "Open NADNAPS from the Start menu, or type nadnaps here. The first start downloads NSE's last 2 years and"
        Say "builds the database by itself (about 45 minutes; you can close the window, it keeps going); the older history"
        Say "follows in the background. After that it updates every evening at 18:45 and 21:45 IST."
        Say "Uninstall: Settings > Apps > NADNAPS."

        # the licence key: from NADNAPS_KEY, or asked once (skipped when launching is off, so tests never block)
        $key = $env:NADNAPS_KEY
        if (-not $key -and $env:NADNAPS_NO_LAUNCH -ne "1") {
            $key = Read-Host "Your NADNAPS licence key (press enter to add it later in Settings)"
        }
        $key = ($key -replace "[^A-Za-z0-9-]", "").ToUpper()
        if ($key -match "^NAD(-[A-Z0-9]{4}){3}$") {
            $conf = Join-Path $env:APPDATA "nadnaps"
            New-Item -ItemType Directory -Force -Path $conf | Out-Null
            "{`n  `"key`": `"$key`"`n}" | Set-Content -Encoding ascii -Path (Join-Path $conf "licence.json")
            Say "Licence key saved; NADNAPS confirms it when it next goes online."
        } elseif ($key) {
            Say "That does not look like a NADNAPS key (NAD-XXXX-XXXX-XXXX); add it later in Settings > Licence."
        }

        if ($env:NADNAPS_NO_LAUNCH -ne "1") {
            $wt = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\wt.exe"
            if (Test-Path $wt) {
                Start-Process -FilePath $wt -ArgumentList @("--title", "NADNAPS", "`"$Python`"", "-X", "utf8", "-m", "nadnaps")
            } else {
                Start-Process -FilePath $Python -ArgumentList @("-X", "utf8", "-m", "nadnaps")
            }
        }
    } catch {
        Say ""
        Say "NADNAPS was not installed: $($_.Exception.Message)"
    } finally {
        if (-not $env:NADNAPS_SETUP) { Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tmp }
    }
}
