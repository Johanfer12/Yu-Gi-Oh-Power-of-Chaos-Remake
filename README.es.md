<p align="center">
  <img src="game/assets/icons/launcher.svg" width="112" height="112" alt="Icono de Power of Chaos Remake">
</p>

# Yu-Gi-Oh! Power of Chaos Remake

[English](README.md) | **Español**

[![Descargar EXE para Windows](https://img.shields.io/badge/Descargar_EXE-Windows-2ea44f?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos.exe)

[![Descargar APK Android ARM64](https://img.shields.io/badge/Android-64--bit-3DDC84?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos-Android.apk) [![Descargar APK Android ARMv7](https://img.shields.io/badge/Android-32--bit-3DDC84?style=for-the-badge)](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos-Android-ARMv7.apk)

**Descarga directa · Windows y Android · v0.1.0-beta.6 · Sin ZIP**

Juega **Yugi the Destiny**, **Kaiba the Revenge** y **Joey the Passion** desde un solo launcher moderno en Windows y Android, usando tus propias copias de los juegos originales.

**Novedades de 0.1.0-beta.6.** Mejorado el mapeo de mando y cruceta en Android, corregida la invocación especial táctil (p. ej. The Fiend Megacyber), añadido el giro suave al revelar la mano rival, corregido el parpadeo del cementerio al moverlo y restaurada la rotación de fases en Joey. [Notas de la versión](RELEASE_NOTES.md)

![Launcher en inglés con Yugi, Kaiba y Joey listos para jugar](docs/images/launcher-library-en.png)

![Pantalla de importación en inglés con selección de ISO y carpeta](docs/images/launcher-import-en.png)

> **Nota:** La descarga no incluye archivos originales del juego, cartas, voces ni música de duelo. Tú aportas tu propia ISO o carpeta instalada compatible, y el launcher lo prepara todo en tu equipo.

---

## Empezar en Windows

1. [Descarga **`PowerOfChaos.exe`**](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/releases/download/v0.1.0-beta.6/PowerOfChaos.exe) y ponlo en cualquier carpeta donde puedas guardar archivos (no necesita instalador).
2. Ábrelo, pasa el cursor sobre un juego y elige **ISO** o **Carpeta** para seleccionar tu copia. Basta con un juego para empezar; puedes añadir los demás cuando quieras.
3. Pulsa **Compilar** y espera un momento mientras el launcher prepara tus archivos localmente.
4. Haz clic en el logo del juego para empezar a jugar.

Cuando muevas o respaldes el juego, lleva juntos **`PowerOfChaos.exe`** y su carpeta **`PoC Data`**.

## Empezar en Android

1. En el launcher de Windows (con al menos un juego preparado o seleccionado), pulsa **Android → Crear .pck** para generar tu paquete privado de recursos en `PoC Data/android/pck/`.
2. En el mismo menú **Android**, descarga el APK para tu teléfono (**ARM64 64-bit** para la mayoría de teléfonos actuales, o **ARMv7 32-bit** para equipos más antiguos).
3. Copia el APK y el archivo `.pck` a tu teléfono, instala el APK, ábrelo y selecciona tu `.pck` una sola vez.
4. **Para añadir más juegos después:** añádelos en PC, pulsa de nuevo **Crear .pck**, cópialo al teléfono y abre **Configuración → Partida → Importar .pck…**.

Cuando salga una nueva versión, usa el botón circular de **actualizar** en el launcher (en Windows o Android) para actualizar sin perder tus juegos ni tus partidas.

---

## Qué puedes hacer

- **Los tres juegos en un solo lugar.** Empieza con Yugi, Kaiba o Joey y añade los demás cuando quieras sin perder progreso. Tu colección de cartas se comparte con la compatibilidad original y cada juego conserva su mazo activo.
- **Continúa un duelo en cualquier momento.** Sal de un duelo contra la CPU (o un match de torneo) y retómalo desde **Continuar** en el launcher. Los resultados, cartas desbloqueadas y cambios en el mazo se guardan automáticamente.
- **Sincronización opcional con Google Drive.** Vincula tu cuenta desde el botón de la nube para sincronizar partidas, mazos, repeticiones y el duelo en curso entre PC y Android. [Política de privacidad](docs/PRIVACY.md)
- **Multijugador LAN en Joey.** Juega duelos en red local entre PC↔PC y PC↔Android (sin depender del antiguo DirectPlay).
- **Importa extras y packs personalizados.** Abre **Importar más recursos** para añadir doblajes (`Voice.dat`), mazos (`.ydc`), repeticiones (`.ydr`), partidas (`system.dat` / `system.json`), fondos de duelo personalizados o **Packs de recursos** en `.zip` (cartas HD, fundas, tapetes, voces) tanto en PC como en Android. [Guía de packs personalizados](docs/CUSTOM_PACKS.md)
- **Controles táctiles en Android.** Elige entre **Mantener** (tocar para ver, tocar otra vez para actuar, mantener para colocar) y **Menú** (tocar una carta para ver su lista de acciones) en **Configuración → Control táctil**.
- **6 idiomas.** Español, inglés, alemán, francés, italiano y japonés (los textos y voces dentro del juego dependen de la edición que importes).

## Ajustes del launcher

Abre el botón de **engranaje** en la esquina inferior izquierda para ajustar cómo jugar (en PC puedes usar **F11** o **Alt+Enter** para pantalla completa):

| Ajuste | Opciones |
|---|---|
| **Aspecto** | **Estirado**, **Original sin fondo** (4:3) u **Overlay** (laterales decorativos 16:9 o tu propia imagen de fondo de duelo). |
| **FPS** | **30**, **60** o **Display** (sigue la frecuencia de tu pantalla). |
| **Simulación** | **Normal** o velocidad **2×** (independiente de los FPS). |
| **Juego rápido** | Omite escenas de entrada/salida, reacciones con retrato, voces y barridos, manteniendo música y efectos de sonido. |
| **Traducciones** | **Originales** o **Mejoradas (ES)**: nombres y descripciones comunitarias en español para las 771 cartas (descarga única de ~110 MB al activarlo; después funciona sin conexión). |

---

## Detalles técnicos y desarrolladores

### Ediciones compatibles y requisitos
- **Windows:** requiere soporte para el renderizador OpenGL 3.3 / Compatibilidad de Godot. El EXE publicado incluye Godot, el conversor local y 7-Zip.
- **Copias originales:** una carpeta instalada necesita `Data.dat` (o una carpeta `data/` descomprimida), `Voice.dat`, `Region.dat` y el `.exe` original (solo se lee para tablas del motor, nunca se ejecuta). Yugi admite las ediciones europea/española y estadounidense (en el disco US original de 165 cartas, el importador pide el disco US de Kaiba de diciembre de 2003 para actualizarlo automáticamente). Kaiba y Joey admiten sus ediciones en inglés. Los discos MSI/CAB se extraen automáticamente; los Inno Setup requieren `innoextract` en `PATH` (o instalar primero y elegir la carpeta).
- **Compresión y actualizaciones:** las imágenes se convierten a WebP sin pérdida y el audio a OGG Vorbis (~44 % menos espacio en Yugi). El actualizador integrado verifica sumas SHA-256 antes de sustituir el EXE o abrir el instalador de Android (conservando `PoC Data` y las partidas). Consulta la [guía de actualizaciones Android](docs/ANDROID_UPDATES.md).
- **Estado:** versión **beta** activa. La fidelidad de reglas, efectos, IA y tiempos sigue en mejora continua. Puedes reportar fallos en [GitHub Issues](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/issues) sin adjuntar archivos originales del juego.

### Estructura de la carpeta portable (`PoC Data/`)
| Contenido | Ruta |
|---|---|
| Recursos convertidos y datos del motor | `PoC Data/resources/` |
| Packs personalizados `.zip` y texturas HD | `PoC Data/packs/` |
| Partidas, mazos, repeticiones y duelos en curso | `PoC Data/saves/` |
| Ajustes del launcher | `PoC Data/content.cfg` |
| Conversor incluido y licencias | `PoC Data/tools/` |
| Paquete `.pck`, herramientas y registros Android | `PoC Data/android/` |
| Registros de diagnóstico de importación y actualización | `PoC Data/import-last-error.log`, `PoC Data/updates/last-update.log` |

### Ejecutar desde el código fuente
Requiere **Godot 4.7.2**, **Python 3.12+** (CI usa 3.13) y **7-Zip** en `PATH` (para importar ISO localmente):

```powershell
git clone https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake.git
cd Yu-Gi-Oh-Power-of-Chaos-Remake
python -m pip install ./tools
godot --editor --path game
```

Pruebas sintéticas del importador (sin archivos originales):
```powershell
$env:PYTHONPATH = "tools"
python -m unittest discover -s tools/tests -p "test_*import.py" -v
```

Importación manual de voces por línea de comandos:
```powershell
python -m pocx.import_games --base "datos-existentes" --voice "joey=C:\Mi copia de Joey\Voice.dat" --out "datos-nuevos"
```

### Compilaciones, licencias y avisos legales
- **Compilación automática:** [GitHub Actions](https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/actions/workflows/build-windows.yml) compila y firma el EXE de Windows y los APK Android (ARM64/ARMv7) desde el código fuente en cada etiqueta de release, sin incluir recursos originales.
- **Proyecto no oficial:** PoC Remake es una reimplementación independiente del motor, sin afiliación ni respaldo de los editores o titulares de los juegos originales. «Remake» se refiere a la reconstrucción del motor; las cartas, voces y música de juego las aporta cada jugador.
- **Licencias:** las herramientas propias de compilación y publicación listadas en [NOTICE](NOTICE) se ofrecen bajo [Apache-2.0](LICENSES/Apache-2.0.txt). Los componentes de terceros (Godot, 7-Zip, libsndfile, iconos Feather, Cinzel Decorative e iconos egipcios de game-icons.net) conservan sus licencias: consulta [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) o **Licencias** en el launcher.
