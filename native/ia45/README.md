# LifeQuest IA 45 · Prueba del motor Rust

Base de integración [LifeQuest 1.6.0+66](https://github.com/Alesis124/LifeQuest/tree/18a83a89ef8736401a5893d39e27eddd1cda64ea). Datos de [LifeQuest-IA](https://github.com/Alesis124/LifeQuest-IA/tree/169269a0eee67ed8822e2494b854cddf3cfc1bcc), pesos ia40-datos-v1 y lenguaje 44. El cambio está en el motor local incluido en el APK. El protocolo de los pesos sigue en 41 y los identificadores de los paquetes y de las conversaciones se mantienen. El ID de la interfaz binaria es 4501.

## Alcance

- Rust realiza el cálculo numérico de model2, model3, model4 y el codificador compartido slot_joint_enc. Incluye la combinación de palabras y trigramas, proyección, convoluciones dilatadas, normalización, atención, capas densas, clasificación y límites. La atención procesa 64 consultas por bloque. Un bloque sigue viendo todas las claves y valores de su secuencia.
- Flutter conserva las pantallas, el historial y la confirmación de los borradores. Android lleva el trabajo al hilo del asistente. Python conserva la preparación del texto, el diálogo, las expresiones, las reglas de horario y el almacenamiento. El modelo semántico sigue en ONNX Runtime. Esta entrega no entrena pesos ni incorpora vocabulario nuevo.
- El ejecutable de Android ARM64 se incluye en jniLibs. Solo se carga desde el directorio de bibliotecas nativas de la aplicación. La alternativa de ruta mediante variable de entorno se usa exclusivamente en el ordenador para pruebas. El repositorio de datos continúa sirviendo archivos de modelo y lenguaje, sin código ejecutable.
- El adaptador comprueba el identificador de interfaz, las dimensiones, los tipos y los valores finitos. En la primera preparación compara una predicción con NumPy antes de usar Rust. Reutiliza una sola copia de los pesos en memoria después de la carga. Si falla la carga, la comparación inicial o una llamada devuelve un error recuperable, vuelve a NumPy. Una caída del proceso o la falta de memoria del sistema quedan fuera de esa garantía.
- El modo automático prefiere Rust si está disponible. La elección «Clásico» del menú del asistente se guarda por perfil. Los tiempos se miden en Flutter alrededor de cada petición local completada, incluyen el canal y el procesamiento local y se descartan al cerrar la pantalla. Las operaciones que solo consultan el historial o aplican una regla pueden no requerir inferencia.
- El selector de documentos de Android ahora resuelve también la petición de importar lenguaje al volver con el código 4105. Cancelar devuelve el control a la pantalla.

## Compilación y mantenimiento

Para usar la biblioteca ya incluida basta la compilación habitual de LifeQuest para Android ARM64. Los archivos de licencias de la biblioteca se encuentran en android/app/src/main/assets/licencias. La integración usa la extracción existente de jniLibs en Android y la biblioteca se enlaza con alineación ELF de 16 KiB.

Para cambiar el código del motor en Windows, instala Rust con el destino Android ARM64, las herramientas nativas que necesite el compilador de Windows y Android NDK r28c. Desde esta carpeta ejecuta los comandos siguientes en PowerShell.

    rustup target add aarch64-linux-android
    .\Compilar-Android.ps1

El script compila y ejecuta las pruebas del núcleo. Usa el parámetro -Ndk para indicar otra ruta. Con -Instalar hace una copia de la biblioteca anterior y coloca la nueva en el proyecto. El proceso de compilación de la app sigue usando la biblioteca presente en jniLibs. Si la reconstruyes, revisa el cambio en Git antes de incorporarla. Los binarios reconstruidos en distintas plataformas pueden tener huellas diferentes.

Desde esta carpeta en Linux, con ANDROID_NDK_HOME apuntando a la raíz del NDK, se usó la siguiente configuración.

    rustup target add aarch64-linux-android
    export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android24-clang"
    export CARGO_TARGET_AARCH64_LINUX_ANDROID_RUSTFLAGS="-Clink-arg=-Wl,-z,max-page-size=16384"
    cargo test --locked
    cargo build --locked --release --target aarch64-linux-android
    cp target/aarch64-linux-android/release/liblifequest45.so ../../android/app/src/main/jniLibs/arm64-v8a/

## Pruebas reproducibles en Linux

Los comandos siguientes se ejecutan desde la raíz de la app. Usa Python 3.13 con NumPy y ONNX Runtime. LIFEQUEST_DATA apunta al directorio con los 20 archivos extraídos del ZIP verificado, no a su ruta comprimida. Para el lenguaje puedes usar el JSON oficial o el archivo fuente de la revisión compatible situado en el repositorio hermano.

    export LIFEQUEST_DATA="/ruta/absoluta/datos"
    export LIFEQUEST_LANGUAGE="$(realpath ../LifeQuest-IA/ia/lenguaje.json)"
    export LIFEQUEST_ONNX=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
    cargo build --release --locked --manifest-path native/ia45/Cargo.toml
    export LIFEQUEST_RUST45_LIB="$PWD/native/ia45/target/release/liblifequest45.so"
    python3 -m unittest discover -s pruebas40
    python3 pruebas40/banco45.py
    python3 pruebas40/banco42.py
    python3 pruebas40/medir45.py --pares 9
    cargo build --release --locked --manifest-path native/ia45/Cargo.toml --example check45
    python3 pruebas40/oracle45.py | native/ia45/target/release/examples/check45
    flutter test

La prueba de referencia genera datos temporales en formato binario con los pesos originales, siete dictados y secuencias sintéticas. Evita subir esos datos. Los 56 casos se comparan por tolerancia numérica, clase ganadora y decisión de corte. El banco de 12.048 casos requiere que haya llamadas reales a Rust. El banco de 3.000 combina saludos, expresiones, horas y cinco contextos. Estos casos cubren regresiones conocidas y no estiman la precisión general del asistente.

## iOS

El código Rust es portable. Desde native/ia45 se puede generar una biblioteca estática para dispositivo y otra para simulador de Apple Silicon.

    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    cargo rustc --locked --lib --release --target aarch64-apple-ios --crate-type staticlib
    cargo rustc --locked --lib --release --target aarch64-apple-ios-sim --crate-type staticlib

Se comprobaron los dos destinos del núcleo. Para usarlo desde iOS todavía hace falta integrar la interfaz de ia45.h, portar o sustituir las partes del diálogo que hoy dependen del entorno Android, empaquetar el modelo y verificar la aplicación completa en Xcode. No se modifican los proyectos iOS, Windows, Linux ni web.
