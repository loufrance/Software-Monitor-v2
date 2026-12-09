# GitHub-Version des Skripts
$AktuellPath = "ProgrammlisteAKTUELL.csv"
$IstPath = "ProgrammlisteIST.csv"
$IntunePath = "ProgrammlisteINTUNE.csv"
$SkriptStart = [DateTimeOffset]::UtcNow
$GlobalResults = New-Object System.Collections.Generic.List[PSCustomObject]

function Write-To-ProgramList {
    param(
        [string]$Name,
        [string]$Version,
        [string]$Bemerkung
    )

    $IstVersion = "---"
    $IntuneVersion = "---"
    $Status = "NEU"

    if (Test-Path $IstPath) {
        $IstData = Import-Csv $IstPath -Delimiter ';' -Encoding UTF8
        $Match = $IstData | Where-Object { $_.Programm -eq $Name }
        if ($Match) {
            $IstVersion = $Match.Version
            if ($Version -eq $IstVersion) {
                $Status = "OK"
            }
            else {
                $Status = "UPDATE"
            }
        }
    }

    if (Test-Path $IntunePath) {
        $IntuneData = Import-Csv $IntunePath -Delimiter ';' -Encoding UTF8
        $IntuneMatch = $IntuneData | Where-Object { $_.Programm -eq $Name }
        if ($IntuneMatch) {
            $IntuneVersion = $IntuneMatch.Version
        }
    }

    $IntuneStatus = if ($IntuneVersion -eq "---") {
        "NEU"
    }
    elseif ($IntuneVersion -eq $Version) {
        "OK"
    }
    else {
        "UPDATE"
    }

    $GlobalResults.Add([PSCustomObject]@{
        Programm     = $Name
        IST          = $IstVersion
        AKTUELL      = $Version
        INTUNE       = $IntuneVersion
        INTUNESTATUS = $IntuneStatus
        Status       = $Status
        Bemerkung    = $Bemerkung
    })
}

# ============================================================
# --- SOFTWARE-ABFRAGEN (Chrome, Firefox, etc.) ---
# ============================================================

# --- 1. GOOGLE CHROME ENTERPRISE (API) ---
try {
    Write-Host "Chrome Enterprise..." -NoNewline
    $ChromeApiUrl = "https://versionhistory.googleapis.com/v1/chrome/platforms/win64/channels/stable/versions/all/releases?filter=endtime=none,fraction=1&order_by=version"
    $ChromeResponse = Invoke-RestMethod -Uri $ChromeApiUrl -Method Get
    $ChromeVersion = $ChromeResponse.releases[-1].version
    Write-To-ProgramList -Name "Google Chrome Enterprise" -Version $ChromeVersion -Bemerkung "Stable Channel (Index 0)"
    Write-Host " [OK: $ChromeVersion]" -ForegroundColor Green
}
catch {
    Write-Warning " Fehler bei Chrome: $($_.Exception.Message)"
}

# --- 2. MOZILLA FIREFOX (API) ---
try {
    Write-Host "Mozilla Firefox..." -NoNewline
    $FirefoxApiUrl = "https://product-details.mozilla.org/1.0/firefox_versions.json"
    $FirefoxResponse = Invoke-RestMethod -Uri $FirefoxApiUrl -Method Get
    $FirefoxVersion = $FirefoxResponse.LATEST_FIREFOX_VERSION
    Write-To-ProgramList -Name "Mozilla Firefox" -Version $FirefoxVersion -Bemerkung "Stable Release (Official API)"
    Write-Host " [OK: $FirefoxVersion]" -ForegroundColor Green
}
catch {
    Write-Warning " Fehler bei Firefox: $($_.Exception.Message)"
}

# --- 3. ADOBE ACROBAT READER (WINGET SOURCE) ---
try {
    Write-Host "Adobe Reader DC..." -NoNewline

    # Variablen-Reset für sauberen Durchlauf
    $AdobeVersion = $null

    # Die versteckte API-URL der Enterprise-Seite (Windows 11, MUI-Version)
    $ApiUrl = "https://rdc.adobe.io/reader/products?lang=mui&site=enterprise&os=Windows%2011&api_key=dc-get-adobereader-cdn"
    
    # Adobe erwartet den öffentlichen API-Key zwingend im Header
    $Headers = @{
        "x-api-key" = "dc-get-adobereader-cdn"
    }

    # Schnelle JSON-Abfrage (ersetzt den langsamen Winget-Aufruf)
    $Response = Invoke-RestMethod -Uri $ApiUrl -Method Get -Headers $Headers
    
    # Navigiere durch die JSON-Struktur zum aktuellsten Eintrag
    $AdobeVersion = $Response.products.reader[0].version
    
    if ($AdobeVersion) {
        # Speichern in deiner eigenen Liste
        Write-To-ProgramList -Name "Adobe Acrobat Reader" -Version $AdobeVersion -Bemerkung "Quelle: Adobe Enterprise API"
        
        Write-Host " [OK: $AdobeVersion]" -ForegroundColor Green
    } else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Version konnte im Adobe JSON nicht ausgelesen werden."
    }

} catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Adobe Reader (JSON API): $($_.Exception.Message)"
}

# --- 4. ADOBE AIR (CHOCOLATEY) ---
try {
    Write-Host "Adobe AIR..." -NoNewline
    $AirUrl = "https://community.chocolatey.org/packages/AdobeAIR"
    $AirResponse = Invoke-WebRequest -Uri $AirUrl -UseBasicParsing -UserAgent "Mozilla/5.0"
    if ($AirResponse.Content -match 'Adobe AIR Runtime\s+([\d\.]+)') {
        $AirVersion = $Matches[1]
        Write-To-ProgramList -Name "Adobe AIR" -Version $AirVersion -Bemerkung "Quelle: Chocolatey (Harman)"
        Write-Host " [OK: $AirVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Adobe AIR Version nicht gefunden."
    }
}
catch {
    Write-Warning " Fehler bei Adobe AIR: $($_.Exception.Message)"
}

# --- 5. JAVA 8 (ORACLE API & CHOCO FALLBACK) ---
try {
    Write-Host "Java 8..." -NoNewline
    $JavaVersion = $null
    $Quelle = ""

    try {
        $JavaResp = Invoke-RestMethod -Uri "https://java.oraclecloud.com/currentJavaReleases/8" -Method Get -TimeoutSec 5
        if ($JavaResp.releaseVersion) {
            $JavaVersion = $JavaResp.releaseVersion
            $Quelle = "Oracle Cloud API"
        }
    }
    catch {
        $JavaVersion = $null
    }

    if (-not $JavaVersion) {
        $ChocoResp = Invoke-WebRequest -Uri "https://community.chocolatey.org/packages/jre8" -UseBasicParsing -UserAgent "Mozilla/5.0"
        if ($ChocoResp.Content -match 'Java SE Runtime Environment\s+(\d+\.\d+\.\d+)') {
            $JavaVersion = $Matches[1]
            $Quelle = "Chocolatey (Fallback)"
        }
    }

    if ($JavaVersion) {
        $JavaVersion = $JavaVersion -replace '^1\.8\.0[_.]', '8.'
        $JavaVersion = $JavaVersion -replace '^8\.0\.', '8.'
        Write-To-ProgramList -Name "Java 8" -Version $JavaVersion -Bemerkung "Quelle: $Quelle"
        Write-Host " [OK: $JavaVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
    }
}
catch {
    Write-Warning " Fehler bei Java: $($_.Exception.Message)"
}

# --- 6. PDF24 CREATOR (DOWNLOAD-SEITE MIT PRÄZisem REGEX) ---
try {
    Write-Host "PDF24 Creator..." -NoNewline

    $PdfVersion = $null
    $PdfUrl = "https://tools.pdf24.org/de/creator"
    
    $PdfResponse = Invoke-WebRequest -Uri $PdfUrl -UseBasicParsing -UserAgent "Mozilla/5.0"
    
    # Suche nach Begriffen wie "Aktuelle Version 11.30.1" oder direkt im Versionsblock
    if ($PdfResponse.Content -match 'Aktuelle Version\D*(\d+\.\d+\.\d+)') {
        $PdfVersion = $Matches[1]
    }
    # Fallback: Falls das Label nicht greift, suchen wir nach dem generellen Muster im Download-Bereich
    elseif ($PdfResponse.Content -match 'PDF24 Creator (\d+\.\d+\.\d+)') {
        $PdfVersion = $Matches[1]
    }

    if ($PdfVersion) {
        Write-To-ProgramList -Name "PDF24 Creator" -Version $PdfVersion -Bemerkung "Offizielle Download-Seite"
        Write-Host " [OK: $PdfVersion]" -ForegroundColor Green
    } else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " PDF24 Version konnte auf der Download-Seite nicht gefunden werden."
    }

} catch { 
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei PDF24: $($_.Exception.Message)" 
}

# --- 7. FOXIT PDF READER (CHOCOLATEY) ---
try {
    Write-Host "Foxit PDF Reader..." -NoNewline
    $FoxitUrl = "https://community.chocolatey.org/packages/foxitreader"
    $FoxitResponse = Invoke-WebRequest -Uri $FoxitUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($FoxitResponse.Content -match 'Foxit PDF Reader\s+([\d\.]+)') {
        $FoxitVersion = $Matches[1]
        Write-To-ProgramList -Name "Foxit PDF Reader" -Version $FoxitVersion -Bemerkung "Quelle: Chocolatey"
        Write-Host " [OK: $FoxitVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Foxit Version konnte bei Chocolatey nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Foxit: $($_.Exception.Message)"
}

# --- 8. LEGO MINDSTORMS EV3 CLASSROOM (APPLE STORE) ---
try {
    Write-Host "Lego EV3 Classroom..." -NoNewline
    
    $Matches = $null
    $LegoVersion = $null

    $LegoUrl = "https://education.lego.com/page-data/de-de/downloads/mindstorms-ev3/software/page-data.json"
    $headers = @{
        "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
    }

    # JSON abrufen
    $response = Invoke-RestMethod -Uri $LegoUrl -Headers $headers -Method Get
    $jsonRaw = $response | ConvertTo-Json -Depth 20

    # Gezielt nach der MSI-Datei von EV3 Classroom suchen und die Version direkt dort greifen:
    if ($jsonRaw -match 'EV3_Classroom_Windows_(\d+\.\d+\.\d+)_Global\.msi') {
        $LegoVersion = $Matches[1]
    }
    # Fallback: Sucht den Block "MINDSTORMS EV3 Classroom Windows" und liest das zugehörige "version":"..." aus
    elseif ($jsonRaw -match 'EV3 Classroom Windows.*?version"\s*:\s*"([^"]+)"') {
        $LegoVersion = $Matches[1]
    }

    if ($LegoVersion) {
        Write-To-ProgramList -Name "Lego Mindstorms EV3 Classroom" -Version $LegoVersion -Bemerkung "Quelle: LEGO Education"
        Write-Host " [OK: $LegoVersion]" -ForegroundColor Green
    } else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " EV3 Classroom Version für Windows konnte nicht im JSON isoliert werden."
    }
} catch { 
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Lego: $($_.Exception.Message)" 
}

# --- 9. WORKSHEET CRAFTER (OFFIZIELLE DOWNLOAD-SEITE) ---
try {
    Write-Host "Worksheet Crafter..." -NoNewline
    $Matches = $null
    $WscVersion = $null

    $WscUrl = "https://worksheetcrafter.com/de/downloads/vollversion"
    $WscResponse = Invoke-WebRequest -Uri $WscUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($WscResponse.Content -match 'Version\s+(\d{4}\.[\d\.]+)') {
        $WscVersion = $Matches[1]
        Write-To-ProgramList -Name "Worksheet Crafter" -Version $WscVersion -Bemerkung "Offizielle Download-Seite"
        Write-Host " [OK: $WscVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Version konnte auf der Download-Seite nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Worksheet Crafter: $($_.Exception.Message)"
}

# --- 10. PAINT.NET (OFFIZIELLE GITHUB-RELEASES) ---
$PaintVersion = $null

try {
    Write-Host "Paint.NET..." -NoNewline

    $PaintRelease = Invoke-RestMethod `
        -Uri 'https://api.github.com/repos/paintdotnet/release/releases/latest' `
        -Headers @{ Accept = 'application/vnd.github+json' } `
        -UserAgent 'PaintNET-VersionCheck' `
        -TimeoutSec 20 `
        -ErrorAction Stop

    # Akzeptiert z. B. v5.2, v5.2.1 oder 5.2.1, aber keine Test-Tags.
    $PaintTag = [regex]::Match(
        [string]$PaintRelease.tag_name,
        '^v?([0-9]+(?:\.[0-9]+){1,3})$'
    )

    if (-not $PaintTag.Success) {
        throw "Unerwarteter Release-Tag: '$($PaintRelease.tag_name)'"
    }

    $PaintVersion = $PaintTag.Groups[1].Value

    Write-To-ProgramList -Name "Paint.NET" -Version $PaintVersion -Bemerkung "Quelle: GitHub (Paint.NET)"
    Write-Host " [OK: $PaintVersion]" -ForegroundColor Green
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning "Fehler bei Paint.NET: $($_.Exception.Message)"
}

# --- 11. SHOTCUT (RELEASE NOTES Liste) ---
try {
    Write-Host "Shotcut..." -NoNewline
    $Matches = $null
    $ShotcutVersion = $null

    $ShotcutUrl = "https://www.shotcut.org/download/releasenotes/"
    $ShotcutResponse = Invoke-WebRequest -Uri $ShotcutUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($ShotcutResponse.Content -match 'Release\s+(\d+\.\d+\.\d+)\b') {
        $ShotcutVersion = $Matches[1]
        Write-To-ProgramList -Name "Shotcut" -Version $ShotcutVersion -Bemerkung "Quelle: shotcut.org (Release Notes)"
        Write-Host " [OK: $ShotcutVersion]" -ForegroundColor Green
    }
    elseif ($ShotcutResponse.Content -match 'New Version\s+(\d+\.\d+)\b') {
        $ShotcutVersion = $Matches[1]
        Write-To-ProgramList -Name "Shotcut" -Version $ShotcutVersion -Bemerkung "Quelle: shotcut.org (Release Notes)"
        Write-Host " [OK: $ShotcutVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Shotcut Version konnte in den Release Notes nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Shotcut: $($_.Exception.Message)"
}

# --- 12. SWEET HOME 3D (CHOCOLATEY) ---
try {
    Write-Host "Sweet Home 3D..." -NoNewline
    $Matches = $null
    $SweetHomeVersion = $null

    $SweetHomeUrl = "https://community.chocolatey.org/packages/sweet-home-3d"
    $SweetHomeResponse = Invoke-WebRequest -Uri $SweetHomeUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($SweetHomeResponse.Content -match 'Sweet Home 3D\s+([\d\.]+)') {
        $SweetHomeVersion = $Matches[1]
        Write-To-ProgramList -Name "Sweet Home 3D" -Version $SweetHomeVersion -Bemerkung "Quelle: Chocolatey"
        Write-Host " [OK: $SweetHomeVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Sweet Home 3D Version konnte bei Chocolatey nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Sweet Home 3D: $($_.Exception.Message)"
}

# --- 13. VLC MEDIA PLAYER (DOWNLOAD-LINK VARIANTE) ---
try {
    Write-Host "VLC Media Player..." -NoNewline
    $Matches = $null
    $VlcVersion = $null

    $VlcUrl = "https://www.videolan.org/vlc/download-windows.html"
    $VlcResponse = Invoke-WebRequest -Uri $VlcUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($VlcResponse.Content -match 'vlc-([\d\.]+)-win') {
        $VlcVersion = $Matches[1]
        Write-To-ProgramList -Name "VLC Media Player" -Version $VlcVersion -Bemerkung "Quelle: Offizielle Download-Seite"
        Write-Host " [OK: $VlcVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " VLC Version konnte im Download-Link nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei VLC: $($_.Exception.Message)"
}

# --- 14. LEGO SPIKE APP ---
try {
    Write-Host "Lego SPIKE App..." -NoNewline

    # Variablen-Reset
    $Matches = $null
    $SpikeVersion = $null

    $SpikeUrl = "https://education.lego.com/page-data/de-de/downloads/spike-app/software/page-data.json"

    $headers = @{
        "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        "Accept"     = "application/json, text/plain, */*"
        "Referer"    = "https://education.lego.com/de-de/downloads/spike-app/software"
    }

    # Wichtig: WebRequest verwenden, damit .Content der rohe JSON-Text bleibt
    $SpikeResponse = Invoke-WebRequest `
        -Uri $SpikeUrl `
        -Headers $headers `
        -Method Get `
        -UseBasicParsing `
        -ErrorAction Stop

    $jsonRaw = $SpikeResponse.Content

    # Direkte Suche im vollständigen Download-Link / MSI-Dateinamen.
    # Beispiel:
    # SPIKE_APP_3_Win10_3.6.1_Global.msi
    if ($jsonRaw -match 'SPIKE_APP_3_Win10_(\d+\.\d+\.\d+)_Global\.msi') {
        $SpikeVersion = $Matches[1]
    }
    # Flexibler Fallback, falls LEGO "3", "Win10" oder Zwischenbestandteile ändert:
    elseif ($jsonRaw -match 'SPIKE_APP_\d+_Win\d+_(\d+\.\d+\.\d+)_Global\.msi') {
        $SpikeVersion = $Matches[1]
    }
    # Noch generischer: jeder SPIKE-Download mit dreiteiliger Version vor _Global.msi
    elseif ($jsonRaw -match 'SPIKE[^"]*?_(\d+\.\d+\.\d+)_Global\.msi') {
        $SpikeVersion = $Matches[1]
    }

    if ($SpikeVersion) {
        Write-To-ProgramList `
            -Name "Lego SPIKE App" `
            -Version $SpikeVersion `
            -Bemerkung "Quelle: LEGO Education"

        Write-Host " [OK: $SpikeVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning "SPIKE-App-Version konnte im JSON nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning "Fehler bei Lego SPIKE: $($_.Exception.Message)"
}

# --- 15. SMART NOTEBOOK (SMART TECH UPDATES) ---
try {
    Write-Host "SMART Notebook..." -NoNewline
    $Matches = $null
    $SmartVersion = $null

    $SmartUrl = "https://support.smarttech.com/docs/software/notebook/current/en/about/release-notes.cshtml"
    $SmartResponse = Invoke-WebRequest -Uri $SmartUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($SmartResponse.Content -match 'Windows[|\s]+(\d+\.\d+\.\d+(?:\.\d+)?)') {
        $SmartVersion = $Matches[1]
    }
    elseif ($SmartResponse.Content -match 'Version[:\s]+(\d+\.\d+\.\d+(?:\.\d+)?)') {
        $SmartVersion = $Matches[1]
    }
    elseif ($SmartResponse.Content -match '(\d+\.\d+\.\d{4}(?:\.\d+)?)') {
        $SmartVersion = $Matches[1]
    }

    if ($SmartVersion) {
        Write-To-ProgramList -Name "SMART Notebook" -Version $SmartVersion -Bemerkung "Quelle: SMART Release Notes"
        Write-Host " [OK: $SmartVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " SMART Notebook Version konnte auf der Release Notes-Seite nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei SMART Notebook: $($_.Exception.Message)"
}

# --- 16. LYNX WHITEBOARD (GOOGLE PLAY STORE QUELLE) ---
try {
    Write-Host "LYNX Whiteboard... " -NoNewline
    
    # Variablen-Reset
    $LynxVersion = $null

    # Die direkte API-URL, die du gefunden hast
    $ApiUrl = "https://api.lynxcloud.app/user/get-lynx-versions"
    
    # JSON abrufen (Invoke-RestMethod wandelt es automatisch um)
    $Response = Invoke-RestMethod -Uri $ApiUrl -Method Get -UserAgent "Mozilla/5.0"
    
    # Wir greifen auf die Windows-Liste zu, suchen den Eintrag "LYNX Whiteboard" und lesen die Version aus
    $LynxNode = $Response.windows | Where-Object { $_.name -eq "LYNX Whiteboard" }
    
    if ($LynxNode -and $LynxNode.version) {
        $LynxVersion = $LynxNode.version
        
        # Deine Speicher-Funktion
        Write-To-ProgramList -Name "LYNX Whiteboard" -Version $LynxVersion -Bemerkung "Quelle: LYNX API"
        
        Write-Host "[OK: $LynxVersion]" -ForegroundColor Green
    } 
    else {
        Write-Host "[FEHLER]" -ForegroundColor Red
        Write-Warning "LYNX Whiteboard wurde im Windows-Array der API nicht gefunden."
    }
} catch { 
    Write-Host "[FEHLER]" -ForegroundColor Red
    Write-Warning "Fehler bei LYNX Whiteboard: $($_.Exception.Message)" 
}

# --- 17. OPENBOARD (GITHUB API) ---
try {
    Write-Host "OpenBoard..." -NoNewline
    $Matches = $null
    $OpenBoardVersion = $null

    $ObApiUrl = "https://api.github.com/repos/OpenBoard-org/OpenBoard/releases/latest"
    $ObResponse = Invoke-RestMethod -Uri $ObApiUrl

    if ($ObResponse.tag_name -match 'v?(\d+\.\d+\.\d+)') {
        $OpenBoardVersion = $Matches[1]
        Write-To-ProgramList -Name "OpenBoard" -Version $OpenBoardVersion -Bemerkung "Quelle: GitHub API"
        Write-Host " [OK: $OpenBoardVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " OpenBoard Version konnte via GitHub API nicht ermittelt werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei OpenBoard: $($_.Exception.Message)"
}

# --- 18. 7-ZIP (OFFIZIELLE WEBSEITE) ---
try {
    Write-Host "7-Zip..." -NoNewline
    $Matches = $null
    $ZipVersion = $null

    $ZipUrl = "https://www.7-zip.org/"
    $ZipResponse = Invoke-WebRequest -Uri $ZipUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($ZipResponse.Content -match 'Download 7-Zip\s+([\d\.]+)') {
        $ZipVersion = $Matches[1]
        Write-To-ProgramList -Name "7-Zip" -Version $ZipVersion -Bemerkung "Quelle: 7-zip.org"
        Write-Host " [OK: $ZipVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " 7-Zip Version konnte auf der Webseite nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei 7-Zip: $($_.Exception.Message)"
}

# --- 19. GIMP (OFFIZIELLE JSON-API - NUR LATEST) ---
try {
    Write-Host "GIMP..." -NoNewline

    $GimpVersion = $null
    $GimpApiUrl = "https://www.gimp.org/gimp_versions.json"
    $GimpData = Invoke-RestMethod -Uri $GimpApiUrl

    if ($GimpData.stable -is [array]) {
        $GimpVersion = $GimpData.stable[0].version
    }
    elseif ($GimpData.stable.windows) {
        $GimpVersion = $GimpData.stable.windows[0].version
    }
    else {
        $GimpVersion = $GimpData.stable.version
    }

    if ($GimpVersion -is [array]) {
        $GimpVersion = $GimpVersion[0]
    }

    if ($GimpVersion) {
        Write-To-ProgramList -Name "GIMP" -Version $GimpVersion -Bemerkung "Quelle: gimp.org API (Latest)"
        Write-Host " [OK: $GimpVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " GIMP Version konnte nicht eindeutig bestimmt werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei GIMP: $($_.Exception.Message)"
}

# --- 20. INKSCAPE (OFFIZIELLE WEBSEITE) ---
try {
    Write-Host "Inkscape..." -NoNewline
    $Matches = $null
    $InkVersion = $null

    $InkUrl = "https://inkscape.org/de/release/"
    $InkResponse = Invoke-WebRequest -Uri $InkUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($InkResponse.Content -match 'Inkscape\s+([\d\.]+)') {
        $InkVersion = $Matches[1]
        Write-To-ProgramList -Name "Inkscape" -Version $InkVersion -Bemerkung "Quelle: inkscape.org"
        Write-Host " [OK: $InkVersion]" -ForegroundColor Green
    }
    else {
        if ($InkResponse.Content -match 'release-([\d-]+)/') {
            $InkVersion = $Matches[1] -replace '-', '.'
            Write-To-ProgramList -Name "Inkscape" -Version $InkVersion -Bemerkung "Quelle: inkscape.org (Fallback)"
            Write-Host " [OK: $InkVersion]" -ForegroundColor Green
        }
        else {
            Write-Host " [FEHLER]" -ForegroundColor Red
            Write-Warning " Inkscape Version konnte auf der Webseite nicht gefunden werden."
        }
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Inkscape: $($_.Exception.Message)"
}

# --- 21. IRFANVIEW (OFFIZIELLE WEBSEITE) ---
try {
    Write-Host "IrfanView..." -NoNewline
    $Matches = $null
    $IrfanVersion = $null

    $IrfanUrl = "https://www.irfanview.com/"
    $Headers = @{
        "User-Agent"      = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"
        "Accept"          = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
        "Accept-Language" = "de-DE,de;q=0.9,en;q=0.8"
        "Accept-Encoding" = "gzip, deflate, br"
        "Cache-Control"   = "no-cache"
        "Pragma"          = "no-cache"
    }

    $IrfanResponse = Invoke-WebRequest -Uri $IrfanUrl -Headers $Headers -Method Get -MaximumRedirection 5

    if ($IrfanResponse.StatusCode -eq 200) {
        if ($IrfanResponse.Content -match 'version\s+([\d]+(?:\.[\d]+)+)') {
            $IrfanVersion = $Matches[1]
            Write-To-ProgramList -Name "IrfanView" -Version $IrfanVersion -Bemerkung "Quelle: irfanview.com"
            Write-Host " [OK: $IrfanVersion]" -ForegroundColor Green
        }
        else {
            Write-Host " [FEHLER]" -ForegroundColor Red
            Write-Warning "IrfanView-Version konnte nicht gefunden werden."
        }
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning "HTTP-Status: $($IrfanResponse.StatusCode)"
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning "Fehler bei IrfanView: $($_.Exception.Message)"
    if ($_.Exception.Response) {
        try {
            $status = [int]$_.Exception.Response.StatusCode
            Write-Warning "HTTP-Status: $status"
        } catch {}
    }
}

# --- 22. AUDACITY (GITHUB API) ---
try {
    Write-Host "Audacity..." -NoNewline
    $Matches = $null
    $AudacityVersion = $null

    $AudacityApiUrl = "https://api.github.com/repos/audacity/audacity/releases/latest"
    $AudacityResponse = Invoke-RestMethod -Uri $AudacityApiUrl

    if ($AudacityResponse.tag_name -match '(\d+\.\d+\.\d+)') {
        $AudacityVersion = $Matches[1]
        Write-To-ProgramList -Name "Audacity" -Version $AudacityVersion -Bemerkung "Quelle: GitHub API"
        Write-Host " [OK: $AudacityVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Audacity Version konnte nicht aus dem API-Tag extrahiert werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Audacity: $($_.Exception.Message)"
}

# --- 23. MUSESCORE (GITHUB API) ---
try {
    Write-Host "MuseScore..." -NoNewline
    $Matches = $null
    $MuseVersion = $null

    $MuseApiUrl = "https://api.github.com/repos/musescore/MuseScore/releases/latest"
    $MuseResponse = Invoke-RestMethod -Uri $MuseApiUrl

    if ($MuseResponse.tag_name -match '(\d+\.\d+\.\d+)') {
        $MuseVersion = $Matches[1]
        Write-To-ProgramList -Name "MuseScore" -Version $MuseVersion -Bemerkung "Quelle: GitHub API"
        Write-Host " [OK: $MuseVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " MuseScore Version konnte nicht aus dem API-Tag extrahiert werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei MuseScore: $($_.Exception.Message)"
}

# --- 24. MINECRAFT EDUCATION (DIRECT DOWNLOAD REDIRECT) ---
try {
    Write-Host "Minecraft Education..." -NoNewline

    $Matches = $null
    $McVersion = $null
    $AkaUrl = "https://aka.ms/downloadmee-desktopApp"

    $Request = [System.Net.HttpWebRequest]::Create($AkaUrl)
    $Request.AllowAutoRedirect = $true
    $Request.Method = "HEAD"

    $Response = $Request.GetResponse()
    $RealUrl = $Response.ResponseUri.ToString()
    $Response.Close()

    if ($RealUrl -match '(\d+\.\d+\.\d+(?:\.\d+)?)') {
        $McVersion = $Matches[1]
        Write-To-ProgramList -Name "Minecraft Education" -Version $McVersion -Bemerkung "Quelle: aka.ms Redirect"
        Write-Host " [OK: $McVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Version konnte nicht aus der Ziel-URL extrahiert werden: $RealUrl"
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Minecraft Education: $($_.Exception.Message)"
}

# --- 25. AFFINITY (FREE-CODECS) ---
try {
    Write-Host "Affinity Suite..." -NoNewline
    $Matches = $null
    $AffVersion = $null

    $AffUrl = "https://www.free-codecs.com/download/affinity.htm"
    $AffResponse = Invoke-WebRequest -Uri $AffUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    if ($AffResponse.Content -match 'Affinity[^\d]*?(\d+\.\d+\.\d+(?:\.\d+)?)') {
        $AffVersion = $Matches[1]
        Write-To-ProgramList -Name "Affinity Suite" -Version $AffVersion -Bemerkung "Quelle: Free-Codecs"
        Write-Host " [OK: $AffVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Affinity Version konnte auf Free-Codecs nicht gefunden werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Affinity: $($_.Exception.Message)"
}

# --- 26. HELBLING MEDIA APP (PARTIAL DOWNLOAD) ---
try {
    Write-Host "Helbling Media App..." -NoNewline

    $HelVersion = $null
    $Url = "https://mediaapp.helbling.com/downloads/OU34DJKB/latest/HELBLING%20Media%20App%20Setup.exe"
    $TempPath = Join-Path $env:TEMP "HelblingCheck.exe"

    $Request = [System.Net.HttpWebRequest]::Create($Url)
    $Request.AddRange(0, 2MB - 1)
    $Response = $Request.GetResponse()

    $FileStream = [System.IO.File]::Create($TempPath)
    $Response.GetResponseStream().CopyTo($FileStream)
    $FileStream.Close()
    $Response.Close()

    $HelVersion = (Get-Item $TempPath).VersionInfo.FileVersion

    if (Test-Path $TempPath) {
        Remove-Item $TempPath -Force
    }

    if ($HelVersion) {
        Write-To-ProgramList -Name "Helbling Media App" -Version $HelVersion -Bemerkung "Quelle: File-Header (Partial Download)"
        Write-Host " [OK: $HelVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Version konnte nicht aus dem Datei-Header gelesen werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Helbling: $($_.Exception.Message)"
}

# --- 27. FFMPEG (GITHUB API - GyanD Builds) ---
try {
    Write-Host "FFmpeg..." -NoNewline
    $Matches = $null
    $FfmpegVersion = $null

    $FfmpegApiUrl = "https://api.github.com/repos/GyanD/codexffmpeg/releases/latest"
    $FfmpegResponse = Invoke-RestMethod -Uri $FfmpegApiUrl

    if ($FfmpegResponse.tag_name -match '(\d+\.\d+(?:\.\d+)?)') {
        $FfmpegVersion = $Matches[1]
        Write-To-ProgramList -Name "FFmpeg" -Version $FfmpegVersion -Bemerkung "Quelle: GitHub (GyanD Builds)"
        Write-Host " [OK: $FfmpegVersion]" -ForegroundColor Green
    }
    else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " FFmpeg Version konnte via GitHub API nicht extrahiert werden."
    }
}
catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei FFmpeg: $($_.Exception.Message)"
}

# --- 28. NOTEPAD++ (GitHub Releases API) ---
try {
    Write-Host "Notepad++..." -NoNewline
    $NppApiUrl = "https://api.github.com/repos/notepad-plus-plus/notepad-plus-plus/releases/latest"
    $NppHeaders = @{ "User-Agent" = "PowerShell" }
    $NppResponse = Invoke-RestMethod -Uri $NppApiUrl -Method Get -Headers $NppHeaders
    $NppVersion = ($NppResponse.tag_name -replace '^v','')
    Write-To-ProgramList -Name "Notepad++" -Version $NppVersion -Bemerkung "GitHub Releases latest (tag_name=$($NppResponse.tag_name))"
    Write-Host " [OK: $NppVersion]" -ForegroundColor Green
}
catch {
    Write-Warning " Fehler bei Notepad++: $($_.Exception.Message)"
}

# --- 29. ADVANSTUDIO ---
try {
    Write-Host "ADVANStudio MSI..." -NoNewline
    $Matches = $null
    $AdvanVersion = $null

    $AdvanUrl = "https://mebikon.de/advanstudio/"
    $AdvanResponse = Invoke-WebRequest -Uri $AdvanUrl -UseBasicParsing -UserAgent "Mozilla/5.0"

    # HTML-Tags entfernen, Whitespace normalisieren
    $Text = ($AdvanResponse.Content -replace '<[^>]+>', ' ') -replace '\s+', ' '

    # Gezielt den Block "Windows MSI" ... "Version x.y.z" greifen (nicht die normale EXE!)
    if ($Text -match 'Windows MSI.{0,120}?Version\s+(\d+\.\d+(?:\.\d+){0,2})') {
        $AdvanVersion = $Matches[1]
    }

    if ($AdvanVersion) {
        Write-To-ProgramList -Name "ADVANStudio (MSI)" -Version $AdvanVersion -Bemerkung "Quelle: MEBIKON Download-Seite"
        Write-Host " [OK: $AdvanVersion]" -ForegroundColor Green
    } else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " ADVANStudio MSI-Version nicht auf der Seite gefunden."
    }
} catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei ADVANStudio: $($_.Exception.Message)"
}

# --- 30. VEYON ---
try {
    Write-Host "Veyon..." -NoNewline
    $VeyonVersion = $null
    $Quelle = ""

    # Versuch A: GitHub Releases API (neuestes stabiles Release, ohne Pre-Releases)
    try {
        $VeyonApi = Invoke-RestMethod -Uri "https://api.github.com/repos/veyon/veyon/releases/latest" `
            -Headers @{ "User-Agent" = "Mozilla/5.0"; "Accept" = "application/vnd.github+json" } -TimeoutSec 10
        if ($VeyonApi.tag_name -match '(\d+\.\d+\.\d+)') {
            $VeyonVersion = $Matches[1]
            $Quelle = "GitHub Releases API"
        }
    } catch { $VeyonVersion = $null }

    # Versuch B: Download-Seite
    if (-not $VeyonVersion) {
        $VeyonResp = Invoke-WebRequest -Uri "https://veyon.io/en/download/" -UseBasicParsing -UserAgent "Mozilla/5.0"
        $VeyonText = ($VeyonResp.Content -replace '<[^>]+>', ' ') -replace '\s+', ' '
        if ($VeyonText -match 'Veyon\s+(\d+\.\d+\.\d+)\s+Current stable version') {
            $VeyonVersion = $Matches[1]
            $Quelle = "veyon.io Download-Seite (Fallback)"
        }
    }

    if ($VeyonVersion) {
        Write-To-ProgramList -Name "Veyon" -Version $VeyonVersion -Bemerkung "Quelle: $Quelle"
        Write-Host " [OK: $VeyonVersion]" -ForegroundColor Green
    } else {
        Write-Host " [FEHLER]" -ForegroundColor Red
        Write-Warning " Veyon-Version konnte weder per GitHub API noch auf der Download-Seite gefunden werden."
    }
} catch {
    Write-Host " [FEHLER]" -ForegroundColor Red
    Write-Warning " Fehler bei Veyon: $($_.Exception.Message)"
}

# ============================================================
# ENDE SOFTWARE-ABFRAGEN -------------------------------------
# ============================================================

function Export-To-Csv {
    $ExportData = $GlobalResults |
        Sort-Object Programm |
        Select-Object `
            @{Name = 'Programm'; Expression = { $_.Programm } },
            @{Name = 'Version'; Expression = { $_.AKTUELL } },
            @{Name = 'Bemerkung'; Expression = { $_.Bemerkung } }

    $ExportData | Export-Csv -Path $AktuellPath -Delimiter ';' -NoTypeInformation -Encoding UTF8
    Write-Host ""
    Write-Host "CSV-Datei erstellt: $AktuellPath" -ForegroundColor Cyan
}

Export-To-Csv

# Zeitpunkt dieses Skriptlaufs für die HTML-Seite speichern
$SkriptStart.ToString("o") |
    Set-Content -Path "last-run.txt" -Encoding UTF8
