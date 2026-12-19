# Windows PowerShell 5.1 or later. Run manually after "gh auth login".
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [string] $Archivo = "$env:USERPROFILE\Downloads\LifeQuest-IA40-datos.zip",
    [ValidatePattern('^[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+$')]
    [string] $Repositorio = "Alesis124/LifeQuest"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$meta = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $root 'android\app\src\main\assets\paquete.json') | ConvertFrom-Json
$zip = Get-Item -LiteralPath $Archivo
if ($zip.Name -cne $meta.name -or $zip.Length -ne $meta.size -or $zip.Length -ge 100000000) {
    throw 'Comprueba el nombre y el tamano del ZIP original. No lo vuelvas a comprimir.'
}
if ((Get-FileHash -LiteralPath $zip.FullName -Algorithm SHA256).Hash -ine $meta.sha256) {
    throw 'La huella del archivo no coincide con la de esta version.'
}
if ($PSCmdlet.ShouldProcess($Repositorio, "Publicar $($zip.Name) con la etiqueta $($meta.tag)")) {
    $gh = (Get-Command gh -CommandType Application -ErrorAction Stop).Source
    & $gh auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) { throw 'Inicia sesion con gh auth login.' }
    & $gh release create $meta.tag $zip.FullName --repo $Repositorio --title 'LifeQuest IA 40 | Datos para Android' --notes "Paquete opcional para LifeQuest 0.9. SHA-256 $($meta.sha256). Incluye las licencias y atribuciones."
    if ($LASTEXITCODE -ne 0) {
        throw 'No se pudo crear la publicacion. Verifica los permisos y si ya existe esa etiqueta. No se reemplazaran archivos.'
    }
}
