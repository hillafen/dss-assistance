# Essai de l'installateur multilingue DSS sur un Windows (GitHub Actions) : construit un petit MSI
# en anglais, français et allemand, les réunit avec msi-multilingue.ps1, puis vérifie que
# Windows Installer choisit la bonne langue (par défaut et avec ProductLanguage=…).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
Copy-Item ../Package.*.wxl, ../DssLangueDlg.wxs .
New-Item -ItemType Directory -Force sortie | Out-Null
$code = [guid]::NewGuid().ToString().ToUpper()
$cultures = @{ en = 'en-US'; fr = 'fr-FR'; de = 'de-DE' }
foreach ($l in 'en', 'fr', 'de') {
    python ../contrat-rtf.py ../../../../res/dss License.rtf $l
    if ($LASTEXITCODE -ne 0) { throw "contrat-rtf.py $l" }
    dotnet build Essai.wixproj -c Release -p:Platform=x64 "-p:Cultures=$($cultures[$l])" "-p:DefineConstants=ProductCode=$code"
    if ($LASTEXITCODE -ne 0) { throw "Construction $l" }
    $msi = Get-ChildItem bin -Recurse -Filter Essai.msi | Select-Object -First 1
    Move-Item $msi.FullName "sortie/$l.msi" -Force
}
& ../msi-multilingue.ps1 -Base sortie/en.msi -Langues @{ '1036' = 'sortie/fr.msi'; '1031' = 'sortie/de.msi' }
$msi = (Resolve-Path sortie/en.msi).Path
Write-Host ("MSI final : {0:N0} octets (en seul : voir plus haut)" -f (Get-Item $msi).Length)

$echecs = 0
function Essayer($nom, $arguments, $attendu) {
    $journal = Join-Path $PWD "$nom.log"
    $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList (@('/i', "`"$msi`"", '/qn', '/l*v', "`"$journal`"") + $arguments)
    $texte = Get-Content $journal -Raw
    $langue = [regex]::Match($texte, 'Property\(S\): ProductLanguage = (\d+)').Groups[1].Value
    $choix = [regex]::Match($texte, 'Property\(S\): DSS_LANGUE = (\d+)').Groups[1].Value
    Write-Host "$nom : code $($p.ExitCode), ProductLanguage=$langue, DSS_LANGUE=$choix (attendu $attendu)"
    if ($p.ExitCode -ne 0 -or $langue -ne $attendu -or $choix -ne $attendu) { $script:echecs++ }
    Start-Process msiexec.exe -Wait -ArgumentList @('/x', "`"$msi`"", '/qn') | Out-Null
}
$ui = (Get-UICulture).LCID
$defaut = if ($ui -in 1036, 1031) { "$ui" } else { '1033' }
Write-Host "Langue de Windows sur cette machine : $ui"
Essayer 'defaut' @() $defaut
Essayer 'allemand' @('ProductLanguage=1031') '1031'
Essayer 'francais' @('ProductLanguage=1036') '1036'
Essayer 'anglais' @('ProductLanguage=1033') '1033'
if ($echecs -gt 0) { throw "$echecs essai(s) en échec" }
Write-Host "Tous les essais sont bons."
