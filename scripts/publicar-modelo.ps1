#requires -Version 5.1
# Se ejecuta por separado. Actualizar.ps1 nunca publica en GitHub.
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [string] $Archivo = "$env:USERPROFILE\Downloads\LifeQuest-IA40-datos.zip",
    [ValidatePattern('^[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+$')]
    [string] $Repositorio = "Alesis124/LifeQuest-IA",
    [ValidateRange(1,99999999)][int] $Revision = 1
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
if ($Repositorio.Contains('..')) { throw 'Repositorio no valido.' }
$root = Split-Path -Parent $PSScriptRoot
$pin = Join-Path $root 'android/app/src/main/assets/paquete.json'
$base = [IO.File]::ReadAllText($pin) | ConvertFrom-Json
$zip = Get-Item -LiteralPath $Archivo
$assets = @($zip.FullName)
if ($Revision -eq 1) {
    $meta = $base
    if ($meta.sha256 -cne '6e26e17f50ee845e511b382109eecfe179f96200ecdd90d76b74dfca44d3628b' -or
        $meta.tag -cne 'ia40-datos-v1' -or $meta.name -cne 'LifeQuest-IA40-datos.zip') {
        throw 'El indice de la v1 no corresponde al paquete original.'
    }
} else {
    $index = Get-Item -LiteralPath (Join-Path $zip.DirectoryName 'paquete.json')
    $meta = [IO.File]::ReadAllText($index.FullName) | ConvertFrom-Json
    if ($meta.tag -cne "ia41-datos-v$Revision" -or $meta.name -cne "LifeQuest-IA41-datos-v$Revision.zip" -or
        $meta.format -ne 1 -or $meta.engine -ne 41 -or $meta.revision -ne $Revision -or
        $meta.installed -gt 240000000 -or $index.Length -gt 32768 -or
        $meta.sha256 -eq $base.sha256) { throw 'Revisa la version, el formato y el contenido del paquete.' }
    $assets += $index.FullName
}
if ($zip.Name -cne $meta.name -or $zip.Length -ne $meta.size -or $zip.Length -ge 100000000 -or
    (Get-FileHash -LiteralPath $zip.FullName -Algorithm SHA256).Hash -ine $meta.sha256) {
    throw 'Revisa el nombre, el tamano y la huella del archivo original. No lo vuelvas a comprimir.'
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip.FullName)
try {
    if ($archive.Entries.Count -ne $base.files.Count -or $meta.files.Count -ne $base.files.Count) {
        throw 'Numero de archivos incorrecto.'
    }
    $total = 0L
    foreach ($f in $base.files) {
        $items = @($meta.files | Where-Object { $_.name -ceq $f.name })
        $entry = $archive.GetEntry($f.name)
        if ($items.Count -ne 1 -or $null -eq $entry -or $entry.Length -ne $items[0].size -or
            $entry.Length -lt 1 -or $entry.Length -gt 220000000) { throw "Entrada incorrecta $($f.name)" }
        $total += $entry.Length
        if ($total -gt 240000000) { throw 'Paquete demasiado grande.' }
        $stream = $entry.Open()
        try {
            if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ine $items[0].sha256) {
                throw "Huella incorrecta en $($f.name)"
            }
        } finally { $stream.Dispose() }
    }
    if ($total -ne $meta.installed) { throw 'Total instalado incorrecto.' }
} finally { $archive.Dispose() }
Write-Host "Paquete verificado. Datos v$Revision para el motor 41. $($zip.Length) bytes."
if ($PSCmdlet.ShouldProcess($Repositorio, "Publicar $($zip.Name) con la etiqueta $($meta.tag)")) {
    $gh = (Get-Command gh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
    if (-not $gh) { throw 'Instala GitHub CLI o publica el ZIP con la etiqueta indicada desde GitHub Releases.' }
    $exe = $gh.Source
    & $exe auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) { throw 'Inicia sesion con gh auth login.' }
    & $exe release create $meta.tag @assets --repo $Repositorio --latest=false --title "LifeQuest IA 41 - Datos v$Revision" --notes "Paquete opcional para Android. SHA-256 $($meta.sha256). Incluye las licencias y atribuciones."
    if ($LASTEXITCODE -ne 0) {
        throw 'No se pudo crear la publicacion. Verifica los permisos y si ya existe esa etiqueta. No se reemplazaran archivos.'
    }
    Write-Host "Publicado en https://github.com/$Repositorio/releases/tag/$($meta.tag)"
}
