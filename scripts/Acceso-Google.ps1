#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Pixel','APK094','APK095','APK096','PC')][string]$Origen='Pixel',
    [string]$Dispositivo='56070DLAQ001UH',
    [switch]$Consultar,
    [switch]$Registrar,
    [switch]$Abrir
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$proyecto='lifequest-alesis'
$androidId='1:212375016876:android:837d01f0a83c0927195609'
$paquete='es.alesis.lifequest'
$ajustes="https://console.firebase.google.com/project/$proyecto/settings/general/android:$paquete"
$proveedores="https://console.firebase.google.com/project/$proyecto/authentication/providers"

function Format-LqFingerprint([string]$Value) {
    $digits=($Value -replace ':','').Trim().ToUpperInvariant()
    if ($digits -notmatch '^[A-F0-9]{40}$') { throw 'No se encontró una huella SHA-1 válida.' }
    return ($digits -replace '(..)(?!$)','$1:')
}

function Read-LqApkSignature {
    $sdk=$env:ANDROID_HOME
    if (-not $sdk) { $sdk=Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $adb=Join-Path $sdk 'platform-tools\adb.exe'
    if (-not (Test-Path -LiteralPath $adb)) { throw 'Falta adb.exe. Comprueba ANDROID_HOME o indica -Origen APK094, APK095 o APK096.' }
    $tool=Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Filter 'apksigner.bat' -Recurse -File |
        Sort-Object -Property FullName -Descending | Select-Object -First 1
    if (-not $tool) { throw 'Falta apksigner.bat en Android SDK Build Tools.' }
    $paths=@(& $adb -s $Dispositivo shell pm path $paquete)
    if ($LASTEXITCODE -ne 0) { throw 'Comprueba que el Pixel está conectado por USB y has autorizado la depuración.' }
    $base=@($paths | Where-Object { $_ -match '^package:/data/app/[^:\r\n]+/base\.apk\s*$' })
    if ($base.Count -ne 1) { throw 'No se ha encontrado una instalación de es.alesis.lifequest en el dispositivo.' }
    $tmp=Join-Path ([IO.Path]::GetTempPath()) ('lq-firma-'+[guid]::NewGuid().ToString('N')+'.apk')
    try {
        $path=$base[0].Substring(8).Trim()
        & $adb -s $Dispositivo pull $path $tmp | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Android no ha permitido leer la copia del APK.' }
        $report=@(& $tool.FullName verify --print-certs $tmp)
        if ($LASTEXITCODE -ne 0) { throw 'No se ha verificado el APK. Comprueba Java y el SDK.' }
        $matchesFound=[regex]::Matches(($report -join [Environment]::NewLine),'(?im)^Signer #\d+ certificate SHA-1 digest:\s*([0-9a-f]{40})\s*$')
        if ($matchesFound.Count -ne 1) { throw 'Falta un firmante inequívoco para esta aplicación.' }
        return $matchesFound[0].Groups[1].Value
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force } }
}

function Read-LqDebugSignature {
    $cert=Join-Path $env:USERPROFILE '.android\debug.keystore'
    if (-not (Test-Path -LiteralPath $cert)) { throw 'Falta la clave de pruebas local. Compila en Android Studio o indica el APK de pruebas que instalaste.' }
    $keytool=Get-Command keytool.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($keytool) { $exe=$keytool.Source }
    else { $exe=Join-Path $env:ProgramFiles 'Android\Android Studio\jbr\bin\keytool.exe' }
    $report=@(& $exe '-J-Duser.language=en' -list -v -keystore $cert -alias androiddebugkey -storepass android)
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer el certificado de depuración de Android.' }
    $m=[regex]::Match(($report -join [Environment]::NewLine),'(?im)^\s*SHA-?1:\s*([0-9a-f:]{59})\s*$')
    if (-not $m.Success) { throw 'No hay SHA-1 en el informe. Usa signingReport de Gradle.' }
    return $m.Groups[1].Value
}

function Test-LqRegistered {
    $json=@(& $cli.Source apps:android:sha:list $androidId --project $proyecto --non-interactive --json)
    if ($LASTEXITCODE -ne 0) { throw 'Firebase no permitió la lectura. Comprueba firebase login y los permisos del proyecto.' }
    $data=ConvertFrom-Json -InputObject ($json -join [Environment]::NewLine)
    if ($data.status -ne 'success' -or $null -eq $data.result) { throw 'Respuesta de Firebase no reconocida.' }
    foreach($row in @($data.result)) {
        if ($row.certType -eq 'SHA_1' -and (Format-LqFingerprint $row.shaHash) -eq $sha) {return $true}
    }
    return $false
}

try {
    if($Origen -eq 'Pixel' -and -not $env:JAVA_HOME -and $env:ProgramFiles) {
        $jbr=Join-Path $env:ProgramFiles 'Android\Android Studio\jbr'
        if(Test-Path -LiteralPath (Join-Path $jbr 'bin\java.exe')) { $env:JAVA_HOME=$jbr }
    }
    $raw=switch ($Origen) {
        'APK094' { '7A51087A3F350A0DA7572E9217250F14CC75BB30' }
        'APK095' { '8FA3333F91DE7A96E94DFE4AB0C297B5A1B38CE3' }
        'APK096' { '8FA3333F91DE7A96E94DFE4AB0C297B5A1B38CE3' }
        'Pixel' { Read-LqApkSignature }
        'PC' { Read-LqDebugSignature }
    }
    $sha=Format-LqFingerprint $raw
    Write-Host "LifeQuest · $Origen · $paquete"
    Write-Host "SHA-1   $sha" -ForegroundColor Cyan
    Write-Host "Huellas     $ajustes"
    Write-Host "Proveedores $proveedores"
    if ($Abrir) { Start-Process $ajustes }
    if ($Consultar -or $Registrar) {
        $cli=Get-Command firebase.cmd,firebase.exe,firebase -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $cli) { throw 'La CLI de Firebase no está instalada. Puedes registrar la huella desde la consola web.' }
        if (Test-LqRegistered) { Write-Host 'Esta huella ya está en Firebase.' -ForegroundColor Green }
        elseif ($Registrar) {
            $null=& $cli.Source apps:android:sha:create $androidId $sha --project $proyecto --non-interactive --json
            if ($LASTEXITCODE -ne 0) { throw 'No se pudo añadir la huella. Revisa los permisos y los clientes OAuth.' }
            if (-not (Test-LqRegistered)) { throw 'No ha sido posible confirmar el alta. Revisa la consola antes de repetir.' }
            Write-Host 'Huella añadida y verificada.' -ForegroundColor Green
        } else { Write-Host 'La huella todavía no aparece en Firebase. La consulta no ha realizado cambios.' -ForegroundColor Yellow }
    } else { Write-Host 'Diagnóstico local. No se ha modificado Firebase.' }
    Write-Host 'En Authentication, comprueba que Google esté habilitado y que hayas guardado los cambios.'
} catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }
