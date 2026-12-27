#requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Ndk,
    [switch]$Instalar
)
$ErrorActionPreference='Stop'
if (-not $Ndk) {
    $sdk = $env:ANDROID_SDK_ROOT
    if (-not $sdk) { $sdk=$env:ANDROID_HOME }
    if (-not $sdk) { $sdk=Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $Ndk = Join-Path $sdk 'ndk\28.2.13676358'
}
$linker = Join-Path $Ndk 'toolchains\llvm\prebuilt\windows-x86_64\bin\aarch64-linux-android24-clang.cmd'
if (-not (Test-Path -LiteralPath $linker)) {throw 'Indica la ruta de Android NDK r28c o compatible mediante -Ndk.'}
$oldLink = $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER
$oldFlags = $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS
$build = Join-Path $PSScriptRoot 'target'
Push-Location -LiteralPath $PSScriptRoot
try {
    $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$linker
    $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS='-Clink-arg=-Wl,-z,max-page-size=16384'
    & cargo test --locked --target-dir $build
    if ($LASTEXITCODE -ne 0) {throw 'No han pasado las pruebas de Rust.'}
    & cargo build --locked --release --target aarch64-linux-android --target-dir $build
    if ($LASTEXITCODE -ne 0) {throw 'Comprueba que instalaste el destino con rustup target add aarch64-linux-android.'}
    $library=Join-Path $build 'aarch64-linux-android\release\liblifequest45.so'
    Write-Host "Biblioteca generada en $library"
    if ($Instalar) {
        $base=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $to=Join-Path $base 'android\app\src\main\jniLibs\arm64-v8a\liblifequest45.so'
        if (Test-Path -LiteralPath $to) {
            $saved=Join-Path $build ('respaldo-'+[guid]::NewGuid().ToString('N')+'.so')
            [IO.File]::Copy($to,$saved,$false)
            Write-Host "Copia de la biblioteca anterior en $saved"
        }
        [void][IO.Directory]::CreateDirectory((Split-Path $to -Parent))
        [IO.File]::Copy($library,$to,$true)
        if ((Get-FileHash -LiteralPath $to).Hash -ne (Get-FileHash -LiteralPath $library).Hash) {throw 'Error al copiar la biblioteca.'}
        Write-Host "Biblioteca actualizada en $to"
    }
} finally {
    $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$oldLink
    $env:CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS=$oldFlags
    Pop-Location
}
