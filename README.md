# 📝 Editor de texto en Perl con ncurses

Editor de texto para terminal escrito en **Perl**. El archivo principal es `edit.pl`. Esta documentación describe el código fuente del editor: cómo instalar sus módulos, cómo ejecutarlo, sus atajos de teclado, funciones internas, configuración, autoguardado, plegado de código, soporte Unicode, panel de archivos, guías por tipo de archivo, resaltado de sintaxis y limitaciones conocidas.

> ⚠️ **Nota:** Esta documentación corresponde al archivo fuente en Perl (`edit.pl`), no a un binario portable precompilado.

---

<img width="1280" height="1024" alt="aa" src="https://github.com/user-attachments/assets/a31ea91e-681c-4d5c-b7dc-fc2e9c6cf008" />

<img width="1280" height="1024" alt="aa" src="https://github.com/user-attachments/assets/b439eae1-0076-47d2-b117-c1d6ac1abb22" />

<img width="1280" height="1024" alt="aa" src="https://github.com/user-attachments/assets/a4622dc4-05d5-4d0d-964d-9c44a37687ab" />


## 📦 Instalación

### 1. Colocar el ejecutable

El archivo `edit.pl` debe tener permisos de ejecución y ubicarse en el directorio de binarios de tu usuario, o bien en el directorio `bin` del sistema:

```bash
chmod +x edit.pl

Opción A — Directorio de usuario (recomendado):

Copia edit.pl a $HOME/.local/bin (en tu caso, por ejemplo, ~/.local/bin/edit.pl). Si la carpeta no existe, créala primero:

bash
mkdir -p "$HOME/.local/bin"
cp edit.pl "$HOME/.local/bin/"

Opción B — Directorio del sistema:

Copia el archivo a /usr/local/bin o /usr/bin (requiere permisos de administrador):

bash
sudo cp edit.pl /usr/local/bin/edit


## 1. Características principales

El editor incluye:

- Interfaz de terminal basada en **ncurses/Curses**.
- Lectura y escritura UTF-8.
- Soporte para acentos, símbolos matemáticos, glifos, CJK y emojis según la fuente de la terminal.
- Tabuladores visuales configurables.
- Desplazamiento horizontal para líneas largas.
- Soft-wrap opcional para mostrar líneas largas en varias filas visuales.
- Barra de desplazamiento vertical y horizontal.
- Números de línea.
- Guías de indentación coloreadas por nivel, que no se dibujan en texto corriente (`.txt`, `.log`, `README`, `COPYRIGHT`...) y se configuran por tipo de archivo.
- Plegado de código por llaves.
- Plegado por indentación para Python, YAML, Shell y lenguajes similares.
- Tres operaciones de plegado: bloque actual, bloques principales y todos los bloques.
- Marcadores de línea.
- Selección de texto y de bloques.
- Copiar, cortar y pegar.
- Undo/Redo con límite de operaciones y memoria.
- Búsqueda literal.
- Búsqueda mediante expresiones regulares.
- Reemplazo literal y mediante expresiones regulares.
- Grupos de captura `$1`, `$2`, etc. en reemplazos regex.
- Comentado y descomentado automático según la extensión.
- Autoguardado recuperable.
- Directorio centralizado de archivos de recuperación.
- Modo solo lectura.
- Configuración externa.
- Pestañas en memoria, cada una con su propio historial de Undo/Redo.
- Historial de archivos recientes.
- Ir a definición básico.
- Autocompletado local.
- Paleta de comandos.
- Ordenación de líneas.
- Conversión de la línea actual a mayúsculas o minúsculas.
- Búsqueda del delimitador coincidente.
- Redimensionamiento de terminal.
- Guardado atómico mediante archivo temporal y `rename`.
- Panel de archivos con árbol de carpetas (`Ctrl+V`).
- Búsqueda por nombre en vivo y búsqueda de texto dentro de los archivos.
- Crear, renombrar y borrar archivos y carpetas desde el panel.
- Nombres con ñ, tildes, emojis y escrituras orientales mostrados tal cual, incluso con una `Curses` sin `libncursesw`.
- Selección automática de un locale UTF-8 y detección del soporte Unicode de `Curses`.
- Copiar y cortar al portapapeles del sistema con `wl-copy`, `xclip` o `xsel`, además de conservar una copia interna.
- Pegado con `Ctrl+U` desde el portapapeles del sistema (con respaldo en la copia interna si no se puede leer).
- Indicador `TAB:actual/total` en la barra informativa para saber en qué pestaña se está y cuántas hay abiertas.
- **Resaltado de sintaxis avanzado y modular** (sección 66): comentarios, cadenas, números, palabras reservadas, operadores, URLs, rutas, variables, funciones y secciones de configuración, con colores de 16 y 256 colores y temas configurables.
- **Parejas de delimitadores coloreadas** por nivel de anidamiento (`( )`, `[ ]`, `{ }`), pareja resaltada bajo el cursor y marca de error para los cierres sin apertura.
- Perfiles para Perl, Bash, Python, JavaScript, TypeScript, JSON, YAML, TOML, INI/configuración, HTML, XML, CSS y Markdown, detectados por extensión, nombre de archivo o `#!`, y ampliables con perfiles propios.
- Autocierre de `( [ { " ' \``, resaltado de la línea actual y salto a la pareja con `Ctrl+]`.
- **Paleta de comandos ampliada (`F5`)** con unos 60 comandos: edición de líneas (`dup`, `join`, `reverse`, `unique`, `fmt`…), archivo (`save-as`, `reload`, `insert`, `info`), vista (`numbers`, `tabwidth`) y **exportación a `txt`, `html`, `md`, `rtf`, `ansi`, `json` y `pdf`** (secciones 30 y 67). Los comandos que editan se bloquean en solo lectura.
- **`LIBRO_DE_COMANDOS_F5.md`**: libro aparte con todos los comandos, sus efectos, peligros y recomendaciones.

---

## 2. Requisitos

### 2.1. Sistema operativo

El editor está pensado para Linux, BSD u otros sistemas Unix que dispongan de:

- Perl 5.16 o posterior; se recomienda Perl 5.30+.
- Una terminal compatible con ncurses.
- Locale UTF-8 configurado. Si el del entorno no lo es, el editor busca uno por su cuenta (sección 6).
- Módulo Perl `Curses`, de preferencia enlazado a `libncursesw` (sección 64).
- Opcional: `wl-clipboard` (Wayland), `xclip` o `xsel` (X11) para copiar al portapapeles del sistema (sección 53).
- Módulo Perl `Text::CharWidth`.

### 2.2. Dependencias Perl utilizadas

El archivo utiliza estos módulos:

| Módulo | Uso |
|---|---|
| `strict` | Detectar variables y estructuras no declaradas. |
| `warnings` | Mostrar advertencias de Perl. |
| `utf8` | Permitir literales Unicode en el fuente. |
| `Encode` | Decodificar archivos UTF-8 y codificarlos al guardar. |
| `Text::CharWidth` | Calcular el ancho visual de caracteres Unicode. |
| `Time::HiRes` | Controlar el intervalo del autoguardado. |
| `File::Basename` | Extraer nombres y directorios de archivos. |
| `File::Path` | Crear directorios de recuperación e historial. |
| `File::Spec` | Normalizar rutas portables. |
| `Digest::SHA` | Crear nombres únicos para archivos de recuperación. |
| `Fcntl` | Abrir archivos nuevos con `O_EXCL` (guardado atómico y creación desde el panel). |
| `Cwd` | Resolver rutas reales (enlaces simbólicos) en el panel de archivos. |
| `POSIX` | Elegir el locale (`setlocale`) antes de iniciar `Curses`. |
| `Unicode::Normalize` | Quitar tildes para comparar nombres y para mostrarlos en pantallas sin Unicode ancho. |
| `Curses` | Dibujar la interfaz y leer teclas de la terminal. |

`strict`, `warnings`, `utf8`, `Encode`, `Time::HiRes`, `File::Basename`, `File::Path`, `File::Spec`, `Digest::SHA`, `Fcntl`, `Cwd`, `POSIX` y `Unicode::Normalize` normalmente forman parte de la instalación estándar de Perl. `Curses` y `Text::CharWidth` son las dependencias externas principales.

---

## 3. Instalación en Debian, Ubuntu, Mint y derivados

```bash
sudo apt update
sudo apt install perl libcurses-perl libtext-charwidth-perl
```

Comprobar las dependencias:

```bash
perl -MCurses -e 'print "Curses OK\n"'
perl -MText::CharWidth -e 'print "Text::CharWidth OK\n"'
```

Comprobar la sintaxis del editor:

```bash
perl -c edit.pl
```

El resultado esperado es:

```text
edit.pl syntax OK
```

Dar permisos de ejecución:

```bash
chmod +x edit.pl
```

---

## 4. Instalación en Fedora, RHEL y derivados

Los nombres de los paquetes pueden variar según la versión. Una posibilidad es:

```bash
sudo dnf install perl perl-Curses perl-Text-CharWidth
```

Si `perl-Curses` o `perl-Text-CharWidth` no están disponibles en los repositorios activos, se pueden instalar mediante CPAN o `cpanm`.

---

## 5. Instalación mediante CPAN

Con CPAN:

```bash
cpan Curses Text::CharWidth
```

Con `cpanm`:

```bash
cpanm Curses Text::CharWidth
```

En algunos sistemas, `Curses` necesita las bibliotecas de desarrollo de ncurses:

```bash
sudo apt install libncurses-dev
```

Después:

```bash
cpanm Curses Text::CharWidth
perl -c edit.pl
```

Para el soporte completo de caracteres Unicode, la `Curses` de Perl debe estar enlazada a `libncursesw` (con la «w»). Para comprobarlo:

```bash
ldd $(find / -name Curses.so 2>/dev/null | head -1) | grep -i curses
```

Si aparece `libncursesw`, es la versión ancha. Si aparece `libncurses` sin la «w», el editor sigue funcionando y lo detecta al arrancar (sección 64).

---

## 6. Configurar UTF-8

Antes de ejecutar el editor se recomienda usar un locale UTF-8:

```bash
export LANG=es_MX.UTF-8
export LC_ALL=es_MX.UTF-8
```

También se puede usar un locale genérico:

```bash
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
```

Comprobar el locale:

```bash
locale
```

Si el locale del entorno no es UTF-8 (por ejemplo `C` o `POSIX`, o uno que no está generado en el sistema), el editor busca por sí mismo uno que lo sea antes de iniciar `Curses`: prueba el del entorno y después `C.UTF-8`, `en_US.UTF-8`, `es_EC.UTF-8` y `es_ES.UTF-8`. Aun así conviene configurarlo, porque el resto de programas de la terminal también lo necesitan.

La fuente de la terminal debe contener los caracteres que se desean visualizar. El programa calcula el ancho visual, pero no puede crear glifos que no existan en la fuente instalada.

---

## 7. Ejecución básica

Abrir un archivo existente:

```bash
./edit.pl archivo.py
```

Abrir un archivo Perl:

```bash
./edit.pl script.pl
```

Abrir un archivo nuevo:

```bash
./edit.pl nuevo_archivo.txt
```

Si el archivo no existe, el editor comienza con una línea vacía. Para conservar el contenido se debe guardar con `Ctrl+S` o usar `Ctrl+G` para indicar un nombre.

Abrir sin especificar archivo:

```bash
./edit.pl
```

En ese caso el documento es temporal hasta realizar un guardado mediante `Ctrl+G`.

---

## 8. Opciones de línea de comandos

Las opciones se colocan antes del nombre del archivo y pueden ir en cualquier orden.

### 8.1. Directorio de recuperación

```bash
./edit.pl --recovery-dir /ruta/recovery archivo.py
```

### 8.2. Modo solo lectura

```bash
./edit.pl --readonly archivo.py
```

El editor se puede navegar y consultar, pero no permite modificar el buffer.

### 8.3. Archivo de configuración

```bash
./edit.pl --config /ruta/editor.conf archivo.py
```

### 8.4. Combinación

```bash
./edit.pl \
  --config ~/.config/perl-editor/config \
  --recovery-dir ~/.local/state/perl-editor/recovery \
  archivo.py
```

También se acepta `--readonly` en cualquier posición entre las opciones. Si una opción que lleva valor (`--config`, `--recovery-dir`, `--syntax`) no lo recibe, el editor termina con un mensaje de uso.

### 8.5. Idioma

```bash
./edit.pl --lang en archivo.txt    # idioma solo para esta sesión (no se guarda)
```

La opción `--lang CÓDIGO` tiene prioridad sobre la preferencia guardada y sobre la configuración (sección 68).

### 8.6. Resaltado de sintaxis

```bash
./edit.pl --syntax python script_sin_extension     # forzar el lenguaje
./edit.pl --list-syntax                            # lenguajes disponibles
./edit.pl --highlight archivo.pl | less -R         # volcar el archivo coloreado con ANSI y salir
```

`--highlight` no abre el editor: imprime el archivo con los mismos colores y sirve para comprobar un perfil o un tema (sección 66.11).

---

## 9. Atajos de teclado completos

> `F1` abre la ayuda integrada dentro del editor.

### 9.1. Archivo y salida

| Tecla | Acción |
|---|---|
| `Ctrl+S` | Guardar en el archivo actual. |
| `Ctrl+G` | Guardar como; solicita una ruta nueva. |
| `Ctrl+Q` | Salir. Si hay cambios, pregunta si se desea descartar. |
| `F1` | Abrir la ayuda integrada. |
| `F5` | Abrir la paleta de comandos. |
| `Ctrl+V` | Abrir y enfocar el panel de archivos; con el foco en el panel, lo cierra (sección 62). |

### 9.2. Movimiento

| Tecla | Acción |
|---|---|
| Flechas | Mover el cursor. |
| `Home` | Ir al inicio de la línea. |
| `End` | Ir al final de la línea. |
| `PageUp` | Subir una página. |
| `PageDown` | Bajar una página. |
| `Ctrl+T` | Ir al inicio del archivo. |
| `Ctrl+E` | Ir al final del archivo. |
| `Ctrl+L` | Ir a una línea específica. |

### 9.3. Búsqueda

| Tecla | Acción |
|---|---|
| `Ctrl+F` | Buscar texto. |
| `F3` | Buscar la siguiente coincidencia. |
| `F4` | Buscar la coincidencia anterior. |
| `Ctrl+R` | Buscar y reemplazar. |

### 9.4. Selección y portapapeles

| Tecla | Acción |
|---|---|
| `Ctrl+A` | Seleccionar todo el documento. |
| `Ctrl+6` | Iniciar o cancelar selección. |
| `F8` | Alternativa a `Ctrl+6` para iniciar o cancelar selección. |
| `Esc` | Cancelar selección. |
| `Ctrl+C` | Copiar, también al portapapeles del sistema. Si no existe selección, copia la línea actual. |
| `Ctrl+X` | Cortar, también al portapapeles del sistema. Si no existe selección, corta la línea o bloque actual. |
| `Ctrl+U` | Intentar pegar el portapapeles del sistema; si no se puede leer, usar la copia interna (sección 53). |

Con una selección activa, escribir un carácter, pulsar `Enter`, `Tab`, `Supr` o `Backspace` reemplaza o elimina la selección.

### 9.5. Edición

| Tecla | Acción |
|---|---|
| `Ctrl+Z` | Deshacer. |
| `Ctrl+Y` | Rehacer. |
| `Ctrl+D` | Duplicar línea o bloque. |
| `Ctrl+K` | Borrar línea o bloque. |
| `Ctrl+P` | Mover línea o bloque hacia arriba. |
| `Ctrl+O` | Mover línea o bloque hacia abajo. |
| `Tab` | Insertar indentación o indentar selección. |
| `Shift+Tab` | Desindentar línea o selección. |
| `Ctrl+/` | Comentar o descomentar según el lenguaje. |
| `F2` | Quitar espacios y tabuladores al final de todas las líneas. |
| `Ctrl+Space` | Autocompletar. Pulsarlo otra vez recorre sugerencias. |

### 9.6. Plegado

| Tecla | Acción |
|---|---|
| `F9` | Plegar o desplegar el bloque donde está el cursor. |
| `F10` | Desplegar todos los bloques. |
| `F11` | Plegar bloques principales. |
| `F12` | Plegar todos los bloques detectados. |

Indicadores del gutter:

```text
▼  bloque plegable y desplegado
▶  bloque plegado
◆  marcador de línea
```

Si `Curses` no admite caracteres anchos, los indicadores pasan a ASCII para no mostrar signos extraños: `v` (plegable), `>` (plegado) y `*` (marcador).

### 9.7. Vista

| Tecla | Acción |
|---|---|
| `Ctrl+N` | Mostrar u ocultar números de línea. |
| `Ctrl+B` | Mostrar u ocultar las guías de indentación **del archivo actual** (sección 19). |
| `Ctrl+W` | Mostrar estadísticas del documento. |
| `Ctrl+]` | Saltar al delimitador pareja; ignora los que están dentro de cadenas y comentarios (sección 66). |

### 9.8. Panel de archivos

Teclas principales con el foco en el panel (la lista completa está en las secciones 62 y 63):

| Tecla | Acción |
|---|---|
| `Ctrl+V` | Abrir, enfocar o cerrar el panel. |
| Flechas, `Enter` | Moverse, abrir el archivo o desplegar la carpeta. |
| `/` | Buscar por nombre mientras se escribe. |
| `f` | Buscar texto dentro de los archivos. |
| `a` / `A` | Nuevo archivo / nueva carpeta. |
| `m` o `F2` | Renombrar. |
| `x` o `Supr` | Borrar, con confirmación. |
| `.` | Mostrar u ocultar los archivos ocultos (los que empiezan por punto). |
| `Esc` o `Tab` | Volver al editor sin cerrar el panel. |
| `?` | Ayuda integrada. |

---

## 10. Guardar archivos

El editor guarda usando este proceso:

1. Construye el contenido UTF-8 en memoria.
2. Crea un archivo temporal junto al destino.
3. Escribe el contenido codificado como UTF-8.
4. Cierra el archivo temporal.
5. Reemplaza el destino mediante `rename`.
6. Elimina el archivo de recuperación asociado cuando el guardado termina correctamente.

Esto evita dejar un archivo principal parcialmente escrito si ocurre un error durante la escritura.

### Guardar

```text
Ctrl+S
```

### Guardar como

```text
Ctrl+G
```

El editor solicita una ruta nueva. También limpia la recuperación asociada al nombre anterior cuando corresponde.

### Saltos de línea

Al cargar, convierte:

- `CRLF` de Windows a `LF`.
- `CR` antiguo a `LF`.

Al guardar, utiliza saltos de línea Unix (`LF`).

---

## 11. Autoguardado recuperable

El editor no sobrescribe continuamente el archivo original. Crea un archivo de recuperación cuando hay cambios sin guardar.

El intervalo predeterminado es de **3 segundos** desde el último autoguardado.

El directorio predeterminado es:

```text
$XDG_STATE_HOME/perl-editor/recovery
```

Si `XDG_STATE_HOME` no está definido:

```text
~/.local/state/perl-editor/recovery
```

La ruta se puede cambiar con:

```bash
export EDIT_RECOVERY_DIR=/ruta/recovery
```

O mediante:

```bash
./edit.pl --recovery-dir /ruta/recovery archivo.py
```

### Nombre de recuperación

El editor combina:

- nombre base del archivo;
- hash SHA-256 truncado de su ruta absoluta;
- extensión `.manus-recovery`.

Esto evita colisiones entre archivos con el mismo nombre en directorios diferentes.

### Recuperar cambios

Al abrir un archivo, el editor comprueba si existe una recuperación más reciente que el archivo original. Si la encuentra, pregunta:

```text
Hay una recuperacion mas reciente. ¿Restaurarla? (s/N):
```

Responder `s` o `si` carga el contenido recuperado en el buffer.

Responder cualquier otra cosa descarta la recuperación encontrada.

Después de recuperar, la barra muestra:

```text
REC
```

El documento debe guardarse explícitamente con `Ctrl+S` para conservar definitivamente los cambios.

### Cerrar sin guardar

Si existen cambios pendientes, `Ctrl+Q` pregunta:

```text
Hay cambios sin guardar. ¿Salir sin guardar? (s/N):
```

Si se responde `s`, se elimina la recuperación asociada.

Si otras pestañas tienen cambios pendientes, el aviso lo indica:

```text
Hay cambios sin guardar (y en 2 pestana(s) mas). ¿Salir sin guardar? (s/N):
```

Para guardar otra pestaña hay que cambiarse a ella y usar `Ctrl+S`; no existe un «guardar todo».

---

## 12. Configuración externa

La configuración predeterminada está en:

```text
~/.config/perl-editor/config
```

Si `XDG_CONFIG_HOME` está definido:

```text
$XDG_CONFIG_HOME/perl-editor/config
```

También se puede definir una ruta personalizada:

```bash
export EDIT_CONFIG=/ruta/editor.conf
```

O:

```bash
./edit.pl --config /ruta/editor.conf archivo.py
```

### Ejemplo de configuración

```ini
# Número de columnas visuales de indentación
tab_width=4

# Intervalo del autoguardado en segundos
autosave_seconds=3

# Mostrar líneas largas en varias filas visuales
soft_wrap=false

# Abrir en modo solo lectura
readonly=false
```

Formato: una línea `clave=valor`; se admiten espacios antes de la clave y alrededor del `=`. Las líneas vacías y las que empiezan por `#` se ignoran. También se ignora el comentario al final de una línea (`clave = valor   # nota`), siempre que haya al menos un espacio antes de `#`. El archivo se lee una sola vez, al iniciar el editor.

Claves admitidas:

| Clave | Valores | Predeterminado |
|---|---|---:|
| `tab_width` | Entero mayor que cero | `4` |
| `autosave_seconds` | Número entero o decimal | `3` |
| `soft_wrap` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off` | `false` |
| `readonly` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off` | `false` |
| `indent_guides` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off`, `si` | `yes` |
| `guides_off` | Lista de tipos de archivo sin guías (varias líneas se suman) | vacía |
| `guides_on` | Lista de tipos de archivo con guías (gana a todo lo demás) | vacía |
| `guides_defaults` | Igual que `indent_guides` | `yes` |
| `guides_unnamed` | Igual que `indent_guides` | `no` |
| `panel_open` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off` | `false` |
| `panel_key` | `ctrl+LETRA` (no valen I, J, M ni H) | `ctrl+v` |
| `panel_unicode` | `auto`, `yes`, `no` | `auto` |
| `panel_overlay` | `auto`, `yes`, `no` | `auto` |
| `panel_show_hidden` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off`, `si` | `no` |
| `search_hidden` | `yes`, `no`, `follow` | `yes` |
| `open_in_tabs` | `true`, `false`, `yes`, `no`, `1`, `0`, `on`, `off`, `si` | `yes` |

Las claves de guías se explican en la sección 19; las del panel (`panel_open`, `panel_key`, `panel_show_hidden`, `open_in_tabs`) en la sección 62; `search_hidden` en la sección 63; y las opciones de pantalla en la sección 64. La integración del portapapeles no tiene claves de configuración en esta versión (sección 53).

### Ejemplo completo

```ini
# ~/.config/perl-editor/config

tab_width = 4
autosave_seconds = 5
soft_wrap = no

# Guías de indentación
guides_off = .conf, .ini, NOTAS, *.cfg   # tipos sin guías
guides_off = .tex                        # las líneas se suman
guides_on  = .md, Makefile               # con guías, aunque sean "texto"
# guides_defaults = no                   # ignorar la lista interna de texto corriente
# guides_unnamed  = yes                  # guías en el documento sin nombre
# indent_guides   = no                   # sin guías salvo guides_on o Ctrl+B

# Panel de archivos
panel_open = yes
# panel_show_hidden = yes                # arrancar mostrando archivos ocultos (.bashrc...)
# search_hidden = follow                 # yes (predeterminado): la búsqueda incluye ocultos; no; follow: según la tecla .
# open_in_tabs = no                      # no: abrir un archivo reutiliza la pestaña actual si no tiene cambios
# panel_key = ctrl+t                     # OJO: Ctrl+T deja de ir al inicio del archivo

# Resaltado de sintaxis (sección 66)
# syntax          = yes                  # no: todo el texto en el color de la terminal
# syntax_theme    = default              # default | light | mono
# syntax_colors   = auto                 # auto | 16 | 256 (limitar la profundidad de color)
# syntax_color.comment = 244 italic      # cambiar el estilo de una clase sin tocar el motor
# syntax_color.keyword = 13 bold
# syntax_assoc    = ini: .conf, .cfg, jgmenu.conf   # asociar extensiones o nombres a un lenguaje
# bracket_colors  = depth                # depth (por nivel) | type (paleta por tipo de delimitador)
# match_brackets  = yes                  # resaltar la pareja del delimitador bajo el cursor
# auto_pair       = yes                  # autocierre de ( [ { " ' `
# cursor_line     = yes                  # resaltar la línea actual
# error_highlight = yes                  # no: no marcar en rojo los errores de delimitadores y cadenas
# word_highlight  = yes                  # subrayar las otras apariciones de la palabra bajo el cursor
# trailing_ws     = no                   # marcar espacios y tabuladores al final de la línea
# syntax_dir      = ~/.config/perl-editor/syntax    # perfiles de lenguaje propios (*.pl)
# export_theme    = claro                # tema de las exportaciones: claro | oscuro | mono
# language        = es                   # idioma de la interfaz: es | en | pt | auto (la preferencia guardada con F5 language tiene prioridad)
# lang_dir        = ~/mis-idiomas        # carpeta extra con paquetes de idioma *.lang
# syntax_max_line = 6000                 # las líneas más largas no se colorean
```

Las claves de resaltado pueden llevar un punto (`syntax_color.keyword`). Igual que el resto de la configuración, admiten un comentario al final de la línea.

---

## 13. Modo solo lectura

Activar desde la terminal:

```bash
./edit.pl --readonly archivo.py
```

O desde la configuración:

```ini
readonly=true
```

En la barra de información aparece:

```text
[RO]
```

En este modo se bloquean:

- escritura de caracteres;
- `Enter`;
- `Tab`;
- `Backspace`;
- `Delete`;
- cortar;
- pegar;
- duplicar;
- borrar líneas;
- mover líneas;
- comentar;
- reemplazar;
- indentación;
- plegado que modifique el estado de visualización del buffer;
- marcadores que sean tratados como modificaciones de edición;
- crear, renombrar y borrar archivos y carpetas desde el panel de archivos.

Las funciones de navegación, búsqueda, estadísticas y ayuda siguen disponibles.

La implementación es un modo de protección del buffer; no es un mecanismo de seguridad para impedir que otro proceso modifique el archivo en disco.

---

## 14. Búsqueda literal

Pulsar:

```text
Ctrl+F
```

Escribir el texto y pulsar `Enter`.

Ejemplo:

```text
Buscar: conectar
```

El editor busca desde la posición posterior al cursor, recorre el resto del archivo y vuelve al principio cuando está activado el recorrido circular.

Después de una búsqueda:

- `F3` busca la siguiente coincidencia.
- `F4` busca hacia atrás.

La coincidencia encontrada se centra mediante el desplazamiento vertical y horizontal.

---

## 15. Búsqueda con expresiones regulares

Para activar regex, escribir el prefijo `re:`.

Ejemplos:

```text
re:foo[0-9]+
```

```text
re:\bTODO\b
```

```text
re:(error|warning):\s+(.+)
```

El editor valida el patrón mediante `eval` y muestra un mensaje si es inválido.

### Reemplazo regex

Pulsar `Ctrl+R` y escribir:

```text
Buscar: re:(user)-([0-9]+)
Reemplazar con: $2_$1
```

El reemplazo admite:

- `$1`, `$2`, etc. para grupos capturados;
- `\\n` para insertar salto de línea en la sustitución interna;
- `\\t` para insertar tabulador.

Modos disponibles:

| Respuesta | Comportamiento |
|---|---|
| `t` o `todas` | Reemplaza todas las coincidencias. |
| `s` o `si` | Reemplaza solamente la siguiente. |
| `c` o Enter | Solicita confirmación una por una. |
| `q` durante confirmación | Detiene el reemplazo. |
| `n` o `no` | Omite la coincidencia actual. |

El reemplazo completo se registra como una operación de Undo.

---

## 16. Comentarios automáticos

`Ctrl+/` detecta el comentario de acuerdo con la extensión del archivo.

| Extensiones | Sintaxis |
|---|---|
| `.pl`, `.pm`, `.py`, `.pyw`, `.sh`, `.bash`, `.zsh`, `.fish`, `.rb`, `.lua`, `.yaml`, `.yml`, `.awk`, `.nim`, `.r`, `.jl`, `.tcl`, `.ps1`, `.coffee`, `.mk`, `.make` | `#` |
| `.js`, `.jsx`, `.ts`, `.tsx`, `.java`, `.c`, `.h`, `.cc`, `.cpp`, `.cxx`, `.cs`, `.go`, `.rs`, `.swift`, `.kt`, `.kts`, `.dart`, `.css`, `.scss`, `.php` | `//` |
| `.sql`, `.hs`, `.elm`, `.ada` | `--` |
| `.html`, `.htm`, `.xml`, `.svg`, `.xhtml` | `<!-- -->` |
| `.vim` | `"` |
| Otras extensiones | `#` como alternativa predeterminada |

Ejemplo para Python:

```python
print("hola")
```

Después de `Ctrl+/`:

```python
# print("hola")
```

En HTML:

```html
<div>Contenido</div>
```

Se convierte en:

```html
<!-- <div>Contenido</div> -->
```

Si existe una selección de varias líneas, la operación se aplica al bloque completo.

---

## 17. Selección, copia y pegado

### Selección manual

1. Colocar el cursor en el inicio.
2. Pulsar `Ctrl+6` o `F8`.
3. Mover el cursor con las flechas.
4. La selección se extiende desde el ancla hasta el cursor.
5. Pulsar `Ctrl+6`, `F8` o `Esc` para terminar o cancelar según el caso.

### Seleccionar todo

```text
Ctrl+A
```

### Copiar

```text
Ctrl+C
```

Si no hay una selección, copia la línea actual.

### Cortar

```text
Ctrl+X
```

Si no hay selección, corta la línea o el bloque actual.

### Pegar

```text
Ctrl+U
```

`Ctrl+U` intenta leer primero el portapapeles del sistema (X11 o Wayland); si no puede leerlo, pega la copia interna del editor. Los detalles, los avisos y la solución de problemas están en la sección 53.

---

## 18. Indentación y tabuladores

`Tab` inserta espacios según `tab_width`.

Predeterminado:

```ini
tab_width=4
```

Con una selección de varias líneas, `Tab` indenta el bloque completo.

`Shift+Tab` desindenta la línea o el bloque.

El editor conserva internamente los caracteres tabulador del archivo, pero calcula su ancho visual usando el valor configurado.

El ancho visual también se utiliza para:

- cursor;
- selección;
- scroll horizontal;
- guías de indentación;
- barras de desplazamiento;
- soft-wrap.

---

## 19. Guías de indentación

Las guías son la línea vertical que marca cada nivel de indentación. Ayudan en código, pero estorban en texto corriente. Por eso el editor decide **por el nombre del archivo** si las dibuja.

`Ctrl+B` activa o desactiva las guías **solo en el archivo actual**; no afecta a las demás pestañas.

Las guías se dibujan mediante `guide_char`, cuyo valor fuente predeterminado es `|`. En una terminal UTF-8 se puede cambiar el carácter en el código por un glifo como `│`.

Cada nivel puede usar un color distinto si la terminal anuncia soporte de colores. El código intenta inicializar una paleta de colores con:

- cian;
- amarillo;
- verde;
- magenta;
- azul;
- rojo.

Cuando hay más niveles que colores, los colores se reutilizan cíclicamente.

La guía correspondiente al nivel activo se dibuja en negrita.

### 19.1. Qué archivos no llevan guías

Por defecto no se dibujan en:

- extensiones de texto: `.txt` `.text` `.log` `.out` `.csv` `.tsv` `.md` `.markdown` `.rst` `.adoc` `.org` `.nfo` `.srt` `.lst`;
- registros rotados como `access.log.1` o `error.log.2.gz` (patrón `*.log.*`);
- archivos conocidos: `README` `LICENSE` `LICENCE` `COPYING` `COPYRIGHT` `AUTHORS` `CHANGELOG` `CHANGES` `NEWS` `TODO` `INSTALL` `NOTICE` `CONTRIBUTORS` `CONTRIBUTING` `THANKS` `HACKING` `MAINTAINERS` `CREDITS` `PATENTS` `VERSION` `SECURITY`, también con extensión de texto (`README.md`, `LICENSE.txt`);
- el documento sin nombre.

Todo lo demás (Perl, Python, JSON, shell, HTML, `Makefile`, `.conf`...) sí lleva guías. Un `version.py` o un `todo.py` son código y las conservan: un nombre de la lista solo cuenta si no lleva otra extensión que las de texto.

### 19.2. Orden de decisión

1. `guides_on` (configuración): con guías. Gana a todo lo demás.
2. `guides_off` (configuración): sin guías.
3. La lista interna de texto corriente de la sección anterior (se desactiva con `guides_defaults = no`).
4. Documento sin nombre: lo que indique `guides_unnamed` (por defecto, sin guías).
5. Cualquier otro archivo: lo que indique `indent_guides` (por defecto, con guías).

Lo que se hace a mano con `Ctrl+B` o con el comando `guides` de la paleta prevalece sobre todas las reglas, solo en ese archivo.

### 19.3. Qué se puede escribir en `guides_off` y `guides_on`

Las listas admiten comas, espacios o `;` como separadores y no distinguen mayúsculas. Varias líneas de la misma clave se suman. Cada elemento puede ser:

| Forma | Significa | Ejemplo |
|---|---|---|
| `.ext` | Extensión o final del nombre | `.log`, `.tar.gz`, `.bashrc` |
| `NOMBRE` | Nombre exacto, también con extensión de texto | `README` (vale `README` y `README.md`), `Makefile` |
| Patrón con `*` o `?` | Patrón sobre el nombre del archivo | `*.cfg`, `notas_??.*` |

Ejemplo:

```ini
guides_off = .conf, .ini, NOTAS, *.cfg
guides_on  = .md, Makefile
```

### 19.4. Comandos

Desde `F5`:

| Comando | Acción |
|---|---|
| `guides` (o `guias`) | Muestra si el archivo actual lleva guías y por qué regla. |
| `guides on` | Fuerza las guías en este archivo. |
| `guides off` | Las quita en este archivo. |
| `guides auto` | Vuelve a lo que digan las reglas. |

Ejemplo de mensaje:

```text
Guias de sangria desactivadas: regla .txt (lista interna)
```

---

## 20. Unicode y ancho visual

El editor no usa solamente `length()` para dibujar. Utiliza `Text::CharWidth::mbwidth` y funciones propias para calcular columnas visuales.

Esto permite tratar mejor:

- letras acentuadas;
- símbolos matemáticos;
- caracteres CJK;
- emojis;
- glifos de ancho doble;
- caracteres de ancho cero;
- tabuladores.

Funciones visuales principales:

- `char_visual_width()` calcula el ancho de un carácter.
- `visual_width()` calcula el ancho de una cadena.
- `visual_slice()` corta una cadena por columnas sin cortar glifos dobles.
- `expanded_line()` convierte tabuladores en espacios visuales.
- `cursor_visual_x()` convierte una posición lógica en una columna de terminal.

La representación interna continúa siendo texto Unicode. La conversión a bytes UTF-8 ocurre al enviarlo a Curses mediante `caddstr()`.

Limitaciones:

- algunos emojis compuestos pueden tener un ancho diferente según la terminal;
- las fuentes pueden no contener determinados glifos;
- combinaciones complejas de ZWJ pueden variar entre emuladores;
- el ancho visual depende del locale y de la fuente.

Además, si la `Curses` instalada no está enlazada a `libncursesw`, no puede dibujar caracteres de varios bytes. El editor lo detecta al arrancar y adapta la pantalla; los detalles están en la sección 64.

---

## 21. Scroll y redimensionamiento

El editor reserva áreas independientes para:

- texto;
- scrollbar vertical;
- scrollbar horizontal;
- barra de información;
- barra de ayuda o estado.

La barra vertical representa las filas visibles después del plegado.

La barra horizontal representa la anchura visual de la línea activa.

Al redimensionar la terminal, `KEY_RESIZE` llama a `update_dimensions()`. El editor vuelve a calcular:

- alto disponible;
- ancho disponible;
- gutter;
- área de texto;
- posición del cursor;
- scroll vertical;
- scroll horizontal;
- thumb de cada scrollbar.

Esto evita que una línea larga o un cambio de tamaño escriba fuera del área reservada.

Después de cada cambio de tamaño, y al abrir, cerrar o cambiar el ancho del panel de archivos, el editor pide un repintado completo (`clear()`) para que no queden restos de la pantalla anterior.

Si el panel de archivos está abierto, el área de texto se calcula descontando el ancho del panel. El panel se oculta solo cuando la terminal tiene menos de 70 columnas.

---

## 22. Soft-wrap

El soft-wrap se puede habilitar en configuración:

```ini
soft_wrap=true
```

O desde la paleta:

```text
F5 → wrap
```

El soft-wrap divide visualmente una línea larga en varios segmentos sin insertar saltos de línea en el buffer.

Diferencia:

- **Scroll horizontal:** la línea sigue siendo una sola fila y se desplaza lateralmente.
- **Soft-wrap:** la línea ocupa varias filas visuales, pero sigue siendo una sola línea lógica.

La barra de estado y el cursor trabajan con la línea lógica original.

---

## 23. Plegado de código

### 23.1. Plegado por llaves

El editor busca bloques delimitados por `{` y `}`. Antes de interpretar las llaves, ignora:

- contenido dentro de comillas simples;
- contenido dentro de comillas dobles;
- caracteres escapados;
- comentarios según la extensión.

Es un analizador léxico ligero, no un parser completo del lenguaje.

### 23.2. Plegado por indentación

Se activa automáticamente en extensiones como:

```text
.py .pyw .yaml .yml .sh .bash .zsh .fish .rb .lua
.awk .nim .r .jl .tcl .ps1 .coffee .mk .make
```

Una línea se considera inicio de bloque cuando la siguiente línea no vacía tiene mayor indentación visual.

### 23.3. Niveles

- `F9`: bloque más cercano al cursor.
- `F10`: desplegar todo.
- `F11`: plegar únicamente bloques principales.
- `F12`: plegar todos los bloques detectados.

### 23.4. Limitaciones del plegado

El plegado no conoce toda la gramática real de cada lenguaje. Puede fallar en casos como:

- macros complejas;
- sintaxis con delimitadores no convencionales;
- cadenas multilínea;
- bloques generados dinámicamente;
- lenguajes con llaves que no representan bloques de código;
- comentarios multilínea específicos no contemplados;
- archivos con formato intencionalmente inusual.

Por eso se debe revisar visualmente el bloque antes de confiar en un plegado complejo.

---

## 24. Marcadores

`F6` coloca o quita un marcador en la línea actual.

`F7` salta al siguiente marcador y vuelve al primero al llegar al final.

El gutter muestra:

```text
◆
```

La barra de información muestra el número de marcadores como:

```text
BM:3
```

Si un marcador se encuentra dentro de un bloque plegado, la fila plegada también muestra el indicador. Al saltar al marcador, el bloque que lo contiene se revela automáticamente.

Los marcadores se normalizan para eliminar posiciones que ya no existen después de borrar líneas.

---

## 25. Undo y Redo

El historial guarda snapshots del buffer junto con la posición del cursor.

Atajos:

```text
Ctrl+Z  Undo
Ctrl+Y  Redo
```

Límites actuales:

```text
UNDO_LIMIT       = 200 operaciones
UNDO_BYTES_LIMIT = 32 MiB estimados
```

Cuando se alcanza alguno de los límites, se eliminan snapshots antiguos.

La barra muestra:

```text
U:n R:m
```

Donde:

- `U` es la cantidad de operaciones disponibles para Undo.
- `R` es la cantidad disponible para Redo.

Operaciones que registran Undo incluyen:

- escritura;
- borrar caracteres;
- borrar líneas;
- pegar;
- cortar;
- comentar;
- reemplazar;
- indentar;
- desindentar;
- duplicar;
- mover líneas;
- ordenar;
- convertir mayúsculas/minúsculas;
- autocompletar.

El historial se reinicia conceptualmente al comenzar una nueva sesión; no se guarda en disco.

Cada pestaña conserva su propio historial de Undo y Redo mientras la sesión sigue abierta. Al abrir otro archivo o cambiar de pestaña, `Ctrl+Z` nunca restaura contenido de otro archivo.

---

## 26. Autocompletado

Pulsar:

```text
Ctrl+Space
```

El editor obtiene el prefijo de la palabra que está inmediatamente antes del cursor.

Ejemplo:

```python
con
```

El motor busca candidatos en:

1. palabras del documento;
2. nombres de funciones y clases presentes en el documento;
3. variables y símbolos escritos en el documento;
4. palabras clave de acuerdo con la extensión.

Las sugerencias se ordenan y se eliminan duplicados.

Pulsar `Ctrl+Space` varias veces recorre las opciones disponibles.

Ejemplo de estado:

```text
Sugerencia 1/4: conectar (Ctrl+Space otra)
```

Palabras clave incluidas para Python:

```text
def class import from as if elif else for while in try except
finally return True False None and or not lambda with yield async await
```

Palabras clave incluidas para Perl:

```text
sub my our use package if elsif else unless while for foreach return
undef defined eq ne and or not
```

Palabras clave incluidas para JavaScript/TypeScript:

```text
const let var function class import export if else for while return
async await true false null undefined
```

Para otros lenguajes utiliza las palabras que ya existan en el archivo.

Limitaciones:

- no consulta un servidor de lenguaje;
- no conoce tipos;
- no analiza módulos importados desde otros archivos;
- no ofrece documentación contextual;
- no realiza autocompletado semántico como un LSP.

---

## 27. Ir a definición

Abrir la paleta con `F5` y escribir:

```text
def
```

El editor solicita el nombre del símbolo.

Busca formas como:

```perl
sub conectar
```

```python
def conectar
```

```javascript
function conectar
```

```rust
fn conectar
```

```text
class Usuario
```

Al encontrarlo, mueve el cursor a la línea y revela el bloque plegado que lo contiene.

Limitaciones:

- solo busca en el archivo actual;
- usa expresiones regulares simples;
- no resuelve imports;
- no distingue completamente entre código, comentarios y cadenas;
- no sustituye a un servidor LSP.

---

## 28. Pestañas básicas

Abrir la paleta con `F5` y escribir:

```text
tab /ruta/segundo_archivo.py
```

El editor conserva el buffer actual y abre el nuevo archivo en memoria.

Para cambiar:

```text
F5 → next
```

Cada pestaña conserva:

- nombre de archivo;
- contenido;
- posición del cursor;
- estado `dirty`;
- marcadores;
- bloques plegados;
- historial de Undo/Redo (solo en memoria).

También se pueden abrir archivos en pestañas desde el panel de archivos (sección 62). Si el archivo ya está abierto, el editor cambia a su pestaña en lugar de duplicarla. Con `open_in_tabs = no` se reutiliza la pestaña actual (sección 62.8).

El archivo nuevo se carga **antes** de tocar el estado actual: si la lectura falla (por ejemplo, por permisos), aparece un mensaje de error y el buffer abierto queda intacto.

En `tab RUTA` la ruta se respeta tal como se escribe, incluidas las mayúsculas.

### Indicador de pestañas

La barra informativa del editor muestra el número de pestaña activa y el total, incluso si solo hay una:

```text
TAB:2/3  beta.txt*  [UTF8] [TXT] ...
```

- `TAB:2/3` significa que está activa la segunda de tres pestañas.
- El nombre que aparece a continuación corresponde al archivo de la pestaña activa; `*` indica cambios sin guardar.
- No hay una fila separada con los nombres de todas las pestañas; el indicador permite identificar la activa y el total.

### Comandos de pestañas

Desde `F5`:

| Comando | Acción |
|---|---|
| `next` (o `siguiente`) | Pasar a la pestaña siguiente; vuelve a la primera al llegar a la última. |
| `tab RUTA` | Abrir un archivo en una pestaña nueva. |

La pestaña se puede cambiar también al abrir desde el panel de archivos. Es una implementación básica en memoria; no incluye todavía:

- cierre individual de pestañas;
- confirmación independiente por pestaña antes de salir (`Ctrl+Q` sí avisa cuando hay cambios en otras pestañas);
- historial de Undo persistente en disco (en memoria, cada pestaña tiene el suyo);
- sincronización de cambios externos.

---

## 29. Historial de recientes

Al abrir un archivo, se registra su ruta en:

```text
$XDG_STATE_HOME/perl-editor/recent
```

Si no existe `XDG_STATE_HOME`:

```text
~/.local/state/perl-editor/recent
```

Se guardan hasta 20 archivos. Para consultar los recientes:

```text
F5 → recientes
```

La función actualmente muestra las rutas recientes en la barra de estado. No abre automáticamente una interfaz de selección visual.

---

## 30. Paleta de comandos

Abrir con:

```text
F5
```

En la barra inferior aparece una pista corta:

```text
Comando (save, undo, redo, goto, theme, pantalla):
```

La pista solo muestra los comandos más usados: se puede escribir **cualquiera** de los de las tablas siguientes. `help` (o `comandos`) abre la ayuda con la lista completa y el archivo **`LIBRO_DE_COMANDOS_F5.md`** describe cada comando con su efecto, sus peligros y recomendaciones.

Reglas:

- Las mayúsculas del comando no importan; las rutas sí distinguen mayúsculas.
- Cada comando tiene nombre en inglés y en español.
- `Enter` confirma. `Esc`, o `Enter` sin escribir nada, cancela sin mensaje.
- Con el modo solo lectura activo, los comandos que modifican el texto o el archivo se bloquean (`Solo lectura: comando 'X' bloqueado`).
- Los comandos que cambian el texto se pueden deshacer con `Ctrl+Z`; guardar, guardar como y exportar no.
- `reverse`, `dedupe`, `unique`, `delblank`, `squeeze`, `sort-r`, `sort-n`, `sort-u`, `detab` y `entab` trabajan sobre la selección y, **sin selección, sobre todo el documento**.

### 30.1. Archivo y pestañas

| Comando | Acción |
|---|---|
| `save` (`guardar`) | Guardar el archivo (pide nombre si no tiene). |
| `save-as RUTA` (`guardar-como`) | Guardar con otro nombre; pide confirmación si la ruta existe. |
| `undo` / `redo` (`deshacer` / `rehacer`) | Deshacer o rehacer. |
| `tab RUTA` | Abrir un archivo en una pestaña nueva (sin ruta, pasa a la siguiente). |
| `next` (`siguiente`) | Cambiar a la siguiente pestaña. |
| `files` (`archivos`, `panel`) | Abrir y enfocar el panel de archivos. |
| `recientes` | Mostrar los archivos recientes. |
| `reload` (`recargar`) | Volver a leer el archivo desde disco (pide confirmación si hay cambios; se puede deshacer). |
| `insert RUTA` (`insertar`) | Insertar el contenido de un archivo en el cursor (máximo 10 MB, solo texto). |
| `readonly` (`solo lectura`) | Activar o desactivar solo lectura durante la sesión. |

### 30.2. Navegación e información

| Comando | Acción |
|---|---|
| `goto [N]` (`ir`) | Ir a la línea N (sin N la pregunta). |
| `top` (`inicio`) / `bottom` (`fin`) | Ir al principio o al final del documento. |
| `def` (`definicion`) | Buscar una definición. |
| `match` (`pareja`) | Buscar el delimitador coincidente (también `Ctrl+]`). |
| `info` | Ruta, tamaño, permisos, fecha, líneas, lenguaje y estado del archivo. |
| `stats` (`estadisticas`) | Líneas, palabras y caracteres. |
| `pantalla` (`screen`) | Mostrar el modo de pantalla en uso. |
| `messages` (`mensajes`) | Últimos mensajes de estado. |
| `help` (`ayuda`, `commands`, `comandos`) | Abrir la ayuda con todos los comandos. |

### 30.3. Edición de líneas y texto

| Comando | Acción |
|---|---|
| `comment` (`comentar`) | Comentar o descomentar la línea o la selección. |
| `trim` (`quitar-espacios`) | Quitar los espacios finales de todas las líneas. |
| `upper` / `lower` | Convertir la línea actual a mayúsculas o minúsculas. |
| `title` (`capitalizar`) | Formato Título en la línea o la selección. |
| `sort` (`ordenar`) | Ordenar las líneas seleccionadas A-Z. |
| `sort-r` / `sort-n` / `sort-u` | Orden inverso / numérico (por el primer número) / A-Z sin duplicados. |
| `reverse` (`invertir`) | Invertir el orden de las líneas. |
| `dedupe` (`sin-repetidas`) | Quitar las líneas iguales a la anterior. |
| `unique` (`unicas`) | Quitar todas las líneas repetidas (queda la primera). |
| `delblank` (`quitar-vacias`) | Quitar las líneas vacías. |
| `squeeze` (`compactar`) | Reducir varias líneas vacías a una. |
| `dup` (`duplicar`) | Duplicar la línea o la selección. |
| `join` (`unir`) | Unir líneas en una sola. |
| `fmt [N]` (`reformatear`) | Reajustar el párrafo (o la selección) a N columnas (72 por defecto). |
| `detab` (`expandir-tabs`) / `entab` (`tabular`) | Tabuladores a espacios / espacios iniciales a tabuladores. |
| `date` / `time` / `datetime` | Insertar fecha, hora o ambas. |

### 30.4. Plegado, marcadores y vista

| Comando | Acción |
|---|---|
| `fold` / `unfold` | Plegar o desplegar el bloque actual / desplegar todo. |
| `fold-top` / `fold-all` | Plegar los bloques principales / todos. |
| `mark` / `next-mark` | Poner o quitar un marcador / ir al siguiente. |
| `wrap` | Activar o desactivar soft-wrap. |
| `guides` (`guias`) | Ver o cambiar las guías de indentación del archivo actual. |
| `numbers [on\|off]` (`numeros`) | Mostrar u ocultar los números de línea. |
| `tabwidth N` (`ancho-tab`) | Ancho del tabulador, de 1 a 16 (solo la vista; no cambia el archivo). |

### 30.5. Resaltado de sintaxis

| Comando | Acción |
|---|---|
| `syntax [X]` (`sintaxis`) | Ver o forzar el lenguaje; `auto`, `on`, `off`, `list`. |
| `theme [X]` (`tema`) | Ver o cambiar el tema (`default`, `light`, `mono`). |
| `brackets [depth\|type]` (`parejas`) | Colorear las parejas por nivel o por tipo. |
| `cursorline [on\|off]` (`linea-actual`) | Resaltar la línea actual. |
| `autopair [on\|off]` (`autocierre`) | Autocierre de delimitadores. |
| `wordhl [on\|off]` (`palabra`) | Subrayar la palabra bajo el cursor. |
| `trailing [on\|off]` (`espacios`) | Marcar los espacios finales. |
| `matchbrackets [on\|off]` (`resaltar-pareja`) | Resaltar la pareja bajo el cursor. |

### 30.6. Portapapeles

| Comando | Acción |
|---|---|
| `system-paste` (`pegar-sistema`) | Importar manualmente el portapapeles del sistema para pegar con `Ctrl+U`. |
| `copy-all` (`copiar-todo`) | Copiar todo el documento al portapapeles. |

### 30.7. Exportar

| Comando | Acción |
|---|---|
| `export FORMATO [RUTA] [-n] [claro\|oscuro\|mono]` (`exportar`) | Exportar el documento (o la selección) a `txt`, `html`, `md`, `rtf`, `ansi`, `json` o `pdf`. |
| `formats` (`formatos`) | Listar los formatos de exportación. |

### 30.8. Idioma y restablecer

| Comando | Acción |
|---|---|
| `language [X]` (`idioma`) | Elegir el idioma de la interfaz con una lista o directamente (`language en`); `auto`, `list`, `status`, `reload`, `template`. Se guarda entre sesiones. |
| `reset` (`restablecer`) | Borrar solo las preferencias guardadas por el editor (el idioma) y volver a los valores de fábrica. |

La sección 68 describe el idioma, su persistencia y el restablecimiento.

La sección 67 describe la exportación con detalle.

La paleta usa una entrada de texto dentro de Curses. `Enter` confirma y `Esc` cancela.

---

## 31. Ordenar líneas

Desde `F5`:

```text
sort
```

Si existe selección, ordena todas las líneas seleccionadas. Si no existe, ordena la línea actual, lo que no cambia visualmente una selección de una sola línea.

El ordenamiento compara primero ignorando mayúsculas y, si hay empate, utiliza la comparación sensible a mayúsculas.

La operación se puede deshacer con `Ctrl+Z`.

---

## 32. Transformar mayúsculas y minúsculas

Desde `F5`:

```text
upper
```

Convierte la línea actual a mayúsculas.

```text
lower
```

Convierte la línea actual a minúsculas.

Estas operaciones usan las funciones Unicode de Perl, aunque el resultado final depende de las reglas Unicode disponibles en la versión de Perl instalada.

---

## 33. Delimitadores coincidentes

Desde `F5`:

```text
match
```

El editor reconoce:

```text
( )
[ ]
{ }
```

Si el cursor está justo después de un delimitador, también considera el carácter anterior. También se puede saltar a la pareja con `Ctrl+]`.

Con el resaltado de sintaxis activo, la búsqueda usa los *tokens* del analizador léxico: **los delimitadores que están dentro de cadenas, comentarios, expresiones regulares o heredocs se ignoran**, y la pareja bajo el cursor se resalta en pantalla sin necesidad de ejecutar el comando (sección 66.6). Con `syntax off`, o si el analizador no encuentra pareja, se usa el algoritmo anterior: recorre las líneas y mantiene una profundidad, sin distinguir cadenas ni comentarios.

---

## 34. Barra de información

La barra inferior muestra, entre otros, estos indicadores:

```text
[UTF8]
[OK|MOD|REC|RO]
L:línea/total
C:columna
Len:caracteres/columnas visuales
Ind:nivel de indentación
Tab:ancho de tabulador
V:scroll vertical/máximo
H:scroll horizontal/máximo
View:ancho x alto del área de texto
Fold:bloques plegados/filas visibles
BM:marcadores
U:undo disponible
R:redo disponible
Clip:líneas en portapapeles
```

Estados:

| Estado | Significado |
|---|---|
| `OK` | Sin cambios pendientes. |
| `MOD` | Hay cambios sin guardar. |
| `REC` | El contenido proviene de una recuperación automática. |
| `RO` | Modo solo lectura. |

---

## 35. Arquitectura interna del archivo

El programa es un script monolítico organizado por grupos de funciones.

### 35.1. Inicialización y carga

| Función o bloque | Responsabilidad |
|---|---|
| `load_config()` | Leer configuración externa. |
| `load_file()` | Leer bytes, decodificar UTF-8 y separar líneas. |
| `record_recent()` | Actualizar el archivo de recientes. |
| `setup_terminal()` | Activar modo raw, desactivar echo y habilitar keypad. |
| `update_dimensions()` | Obtener las dimensiones actuales de la terminal. |

### 35.2. Pestañas

| Función | Responsabilidad |
|---|---|
| `save_tab_state()` | Guardar el estado de la pestaña actual en memoria, incluido su historial de Undo/Redo. |
| `restore_tab_state()` | Restaurar el estado guardado de una pestaña. |
| `open_tab()` | Cargar otro archivo en una nueva pestaña (o, con `open_in_tabs = no`, en la actual si no tiene cambios); lo lee antes de tocar el estado actual, así un error no daña el buffer abierto. |
| `next_tab()` | Cambiar a la siguiente pestaña. |
| `goto_tab()` | Cambiar a una pestaña concreta (la usa el panel de archivos). |

### 35.3. Indentación y plegado

| Función | Responsabilidad |
|---|---|
| `setup_indent_colors()` | Inicializar colores Curses para guías. |
| `code_braces()` | Quitar cadenas y comentarios antes de analizar llaves. |
| `indentation_language()` | Detectar extensiones compatibles con plegado por indentación. |
| `leading_indent_width()` | Calcular indentación visual inicial. |
| `indentation_ranges()` | Calcular rangos de bloques por indentación. |
| `fold_ranges()` | Unificar rangos por llaves e indentación. |
| `refresh_display_rows()` | Construir filas visibles con bloques plegados y soft-wrap. |
| `current_display_index()` | Obtener la fila visible del cursor. |
| `reveal_line()` | Desplegar bloques que contienen una línea encontrada. |
| `toggle_fold()` | Alternar el bloque más cercano. |
| `unfold_all()` | Desplegar todos los bloques. |
| `fold_top_level()` | Plegar bloques principales. |
| `fold_all_blocks()` | Plegar todos los bloques. |
| `move_visible_line()` | Moverse entre filas visibles. |

### 35.4. Recuperación

| Función | Responsabilidad |
|---|---|
| `recovery_path()` | Calcular la ruta centralizada y única. |
| `legacy_recovery_path()` | Mantener compatibilidad con recuperaciones antiguas junto al archivo. |
| `ensure_recovery_dir()` | Crear el directorio de recuperación. |
| `recovery_data()` | Serializar el buffer en UTF-8. |
| `write_recovery()` | Escribir de forma temporal y atómica. |
| `maybe_autosave()` | Ejecutar autoguardado cuando vence el intervalo. |
| `remove_recovery()` | Eliminar recuperación después de guardar o descartar. |
| `offer_recovery()` | Preguntar si se desea restaurar una recuperación más reciente. |

### 35.5. Selección y portapapeles

| Función | Responsabilidad |
|---|---|
| `selection_range()` | Normalizar la selección sin importar la dirección. |
| `selection_text()` | Extraer el texto seleccionado. |
| `delete_selection()` | Borrar la selección y unir extremos. |
| `collapse_selection()` | Borrar y cerrar la selección activa. |
| `select_all()` | Seleccionar el documento completo. |
| `do_copy()` | Copiar selección o línea actual. |
| `do_cut()` | Cortar selección o línea actual. |
| `do_paste()` | Pegar el contenido interno. |

### 35.6. Undo y Redo

| Función | Responsabilidad |
|---|---|
| `snapshot_size()` | Estimar memoria de un snapshot. |
| `snapshot()` | Capturar buffer y cursor. |
| `push_undo()` | Añadir un snapshot y aplicar límites. |
| `discard_last_undo()` | Retirar un snapshot y actualizar memoria. |
| `apply_snapshot()` | Restaurar un snapshot. |
| `do_undo()` | Deshacer. |
| `do_redo()` | Rehacer. |

### 35.7. Entrada y guardado

| Función | Responsabilidad |
|---|---|
| `clamp_cursor()` | Mantener el cursor dentro del buffer. |
| `text_view_height()` | Calcular filas de texto disponibles. |
| `text_view_width()` | Calcular columnas disponibles. |
| `ensure_visible()` | Mantener la línea en el viewport. |
| `read_key()` | Leer teclas y secuencias UTF-8. |
| `ask_input()` | Mostrar una entrada inline en la barra inferior; acepta un texto inicial y ganchos de teclado (los usa la búsqueda del panel). |
| `do_save()` | Guardar atómicamente. |

### 35.8. Búsqueda y reemplazo

| Función | Responsabilidad |
|---|---|
| `do_search()` | Solicitar un patrón y buscarlo. |
| `set_search_pattern()` | Distinguir literal de regex y validar el patrón. |
| `find_next_from()` | Buscar desde una línea y columna concretas. |
| `find_next()` | Buscar hacia adelante. |
| `expand_replacement()` | Expandir grupos `$1`, `$2`, etc. |
| `do_replace()` | Ejecutar reemplazo literal o regex. |
| `find_prev()` | Buscar hacia atrás. |

### 35.9. Navegación y edición avanzada

| Función | Responsabilidad |
|---|---|
| `do_goto_line()` | Ir a una línea introducida por el usuario. |
| `goto_definition()` | Buscar una definición simple en el archivo. |
| `completion_keywords()` | Obtener palabras clave por extensión. |
| `reset_completion()` | Limpiar estado de autocompletado. |
| `autocomplete_word()` | Generar y aplicar sugerencias. |
| `command_palette()` | Ejecutar comandos escritos mediante F5. |
| `sort_lines()` | Ordenar líneas. |
| `transform_current_line()` | Convertir una línea. |
| `match_bracket()` | Buscar delimitador coincidente. |
| `comment_syntax()` | Seleccionar sintaxis de comentario. |
| `toggle_comment()` | Comentar o descomentar. |
| `toggle_bookmark()` | Colocar o quitar marcador. |
| `next_bookmark()` | Saltar al siguiente marcador. |
| `normalize_bookmarks()` | Eliminar marcadores inválidos. |
| `nearest_indent()` | Calcular indentación cercana. |
| `effective_indent()` | Calcular guías visibles en una línea. |
| `sel_rows()` | Obtener rango de líneas afectado. |
| `go_top()` | Ir al comienzo. |
| `go_end()` | Ir al final. |
| `delete_lines()` | Borrar líneas. |
| `move_lines()` | Mover líneas o bloques. |
| `shift_indent()` | Indentar o desindentar. |
| `trim_trailing()` | Quitar espacios finales. |
| `show_stats()` | Mostrar estadísticas. |

### 35.10. Unicode y renderizado

| Función | Responsabilidad |
|---|---|
| `char_visual_width()` | Ancho Unicode de un carácter. |
| `visual_width()` | Ancho de una cadena incluyendo tabuladores. |
| `visual_slice()` | Cortar por columnas visuales. |
| `caddstr()` | Codificar y escribir texto en Curses. |
| `expanded_line()` | Expandir tabuladores para dibujar. |
| `cursor_visual_x()` | Convertir columna lógica en columna visual. |
| `ensure_horizontal_visible()` | Mantener el cursor dentro del scroll horizontal. |
| `draw_screen()` | Renderizar todo el viewport, gutter, barras y estado. |
| `confirm_quit()` | Confirmar salida con cambios pendientes, también en las demás pestañas. |

### 35.11. Panel de archivos

| Función | Responsabilidad |
|---|---|
| `panel_enter()` / `panel_close()` | Abrir y enfocar el panel / cerrarlo. |
| `panel_handle_key()` | Atender las teclas con el foco en el panel; deja pasar `Ctrl+Q`, `Ctrl+S`, `F1` y `F5`. |
| `panel_width()` | Calcular el ancho del panel (0 si la terminal es demasiado estrecha). |
| `panel_read_dir()` | Leer una carpeta con tope de entradas y ordenarla. |
| `panel_walk()` / `panel_rebuild()` | Construir la lista visible del árbol. |
| `panel_open_file()` | Abrir un archivo con todas las comprobaciones previas. |
| `panel_new_entry()` | Crear un archivo o una carpeta. |
| `panel_rename()` / `panel_after_rename()` | Renombrar y actualizar pestañas y carpetas desplegadas. |
| `panel_delete()` | Borrar con confirmación (solo archivos, enlaces y carpetas vacías). |
| `panel_readonly_guard()` | Impedir crear, renombrar o borrar en modo solo lectura. |
| `panel_goto()` / `panel_locate_current()` | Ir a una ruta / ubicar el archivo actual. |
| `panel_copy_path()` / `panel_cycle_sort()` / `panel_resize()` | Copiar la ruta, cambiar el orden, cambiar el ancho. |
| `panel_build_index()` | Recorrer el disco una vez por búsqueda y guardar el índice en memoria. |
| `panel_search_includes_hidden()` | Decidir si la búsqueda incluye archivos ocultos según `search_hidden`. |
| `panel_parse_query()` / `panel_score_token()` | Interpretar la consulta y puntuar cada coincidencia. |
| `panel_name_search()` / `panel_text_search()` | Búsqueda por nombre / dentro de los archivos. |
| `panel_search_start()` | Búsqueda en vivo con teclas especiales. |
| `panel_goto_match()` | Llevar el cursor a la línea y columna de una coincidencia. |
| `draw_panel()` / `panel_put()` | Dibujar el panel y escribir cada trozo con su estilo. |

### 35.12. Pantalla y dibujo directo

| Función | Responsabilidad |
|---|---|
| `probe_curses_wide()` | Comprobar al arrancar si `Curses` dibuja bien caracteres de varios bytes. |
| `screen_info()` | Describir el modo de pantalla (comando `pantalla` y tecla `i` del panel). |
| `overlay_flush()` | Enviar a la terminal, con posicionamiento absoluto, los trozos pintados en bruto. |
| `row_put()` / `row_fit()` | Dibujar y ajustar una fila completa (estado, mensaje, aviso inferior). |
| `raw_chars()` | Convertir los bytes UTF-8 de un nombre de archivo en caracteres antes de medirlos. |
| `panel_ascii()` / `panel_show()` | Quitar tildes cuando la pantalla no admite Unicode. |

### 35.13. Guías por tipo de archivo

| Función | Responsabilidad |
|---|---|
| `guides_rule()` | Decidir según el nombre del archivo y las listas de configuración. |
| `guides_entry_matches()` | Comparar un nombre con un elemento de lista (extensión, nombre o patrón). |
| `guides_active()` | Decidir si el archivo actual lleva guías, contando lo hecho a mano. |
| `guides_status()` | Texto de estado con la regla aplicada. |

### 35.14. Portapapeles del sistema

| Función | Responsabilidad |
|---|---|
| `clipboard_programs()` | Elegir las herramientas de lectura o escritura según las variables de sesión Wayland/X11. |
| `write_system_clipboard()` | Enviar el texto UTF-8 a `wl-copy`, `xclip` o `xsel` y devolver el backend que funcionó. |
| `import_system_clipboard()` | Leer el portapapeles del sistema; lo usa `Ctrl+U` y el comando `system-paste`. |
| `do_copy()` / `do_cut()` | Actualizar la copia interna, intentar sincronizar el sistema y mostrar el resultado. |
| `do_paste()` | Importar el portapapeles del sistema si tiene contenido; en otro caso pegar la copia interna. |

### 35.15. Indicador de pestaña

| Función | Responsabilidad |
|---|---|
| `next_tab()` | Guardar el estado actual y pasar a la siguiente pestaña, de forma circular. |
| `goto_tab()` | Cambiar a la pestaña seleccionada por el panel de archivos. |
| `draw_screen()` | Mostrar `TAB:actual/total` y el nombre del archivo activo en la barra informativa. |

No se dibuja una fila de pestañas independiente ni se listan los nombres de las pestañas inactivas.

### 35.x. Motor de resaltado de sintaxis

El motor vive al principio de `edit.pl`, en paquetes separados de la lógica de edición. El editor solo llama a unas pocas funciones (sección 66.9).

| Paquete | Responsabilidad |
|---|---|
| `Syn::Theme` | Temas: clase de token → color y atributos. No conoce Curses. |
| `Syn::Lexer` | Analizador léxico por líneas con estados y pila de delimitadores. |
| `Syn::Lang` | Perfiles de lenguaje y detección por nombre, extensión o `#!`. |
| `Syn::Doc` | Caché incremental por documento. |
| `Syn::Render` | Dibujo con Curses y volcado ANSI. |
| `Syn` | Fachada: opciones, pareja bajo el cursor, contexto para el autocierre. |

Funciones del editor relacionadas: `syn_autopair_insert()`, `syn_autopair_backspace()`, `syn_between_pair()`, `syn_command()`, `syn_theme_command()` y `match_bracket()`; el dibujo se enlaza en `draw_screen()`.

---

## 36. Flujo principal del programa

El flujo general es:

```text
Procesar argumentos (en cualquier orden)
        ↓
Cargar configuración
        ↓
Cargar archivo y registrar recientes
        ↓
Elegir un locale UTF-8
        ↓
Inicializar Curses
        ↓
Inicializar dimensiones y colores
        ↓
Detectar si Curses dibuja bien UTF-8
        ↓
Comprobar recuperación
        ↓
Abrir el panel si panel_open=yes
        ↓
Dibujar pantalla
        ↓
Leer una tecla
        ↓
Ejecutar comando o edición
        ↓
Autoguardar si corresponde
        ↓
Redibujar
        ↓
Repetir hasta Ctrl+Q
```

Al finalizar, el bloque `END` intenta ejecutar `endwin()` para restaurar la terminal incluso si termina por una excepción controlada.

---

## 37. Tutorial 1: editar y guardar un archivo

Crear un archivo de prueba:

```bash
printf 'print("hola")\n' > prueba.py
```

Abrirlo:

```bash
./edit.pl prueba.py
```

Pasos:

1. Mover el cursor con las flechas.
2. Pulsar `End`.
3. Pulsar `Enter`.
4. Escribir:

   ```python
   print("segunda línea")
   ```

5. Pulsar `Ctrl+S`.
6. Pulsar `Ctrl+Q`.

Verificar:

```bash
cat prueba.py
```

---

## 38. Tutorial 2: buscar y reemplazar

Abrir un archivo:

```bash
./edit.pl datos.txt
```

Buscar:

```text
Ctrl+F
```

Escribir:

```text
error
```

Pulsar `Enter`.

Usar:

```text
F3     siguiente
F4     anterior
```

Para reemplazar:

```text
Ctrl+R
```

Introducir el texto viejo, el nuevo y después elegir:

```text
t       todas
c       confirmar
s       solo una
```

---

## 39. Tutorial 3: regex con grupos

Con un documento que contenga:

```text
usuario-123
usuario-456
```

Pulsar `Ctrl+R` y escribir:

```text
Buscar: re:(usuario)-([0-9]+)
Reemplazar: $2_$1
Modo: t
```

Resultado:

```text
123_usuario
456_usuario
```

Antes de hacer una sustitución masiva conviene guardar una copia externa:

```bash
cp archivo.txt archivo.txt.bak
```

---

## 40. Tutorial 4: plegar una función

Abrir un archivo con una función:

```python
def conectar(host):
    if host:
        print("conectando")
        return True
    return False
```

Colocar el cursor dentro de la función y pulsar:

```text
F9
```

El bloque se muestra como una sola fila con `▶`.

Pulsar `F9` de nuevo para desplegarlo.

Para plegar funciones principales:

```text
F11
```

Para desplegar todo:

```text
F10
```

---

## 41. Tutorial 5: marcadores

1. Colocar el cursor en una línea importante.
2. Pulsar `F6`.
3. Repetir en otras líneas.
4. Pulsar `F7` para saltar al siguiente marcador.
5. Pulsar `F6` nuevamente para eliminar el marcador actual.

---

## 42. Tutorial 6: comentarios por lenguaje

En un archivo JavaScript:

```bash
./edit.pl app.js
```

Colocar el cursor en una línea y pulsar:

```text
Ctrl+/
```

El resultado usará `//`.

En Python utilizará `#`.

En HTML utilizará `<!-- -->`.

Con una selección de líneas, `Ctrl+/` aplica la operación a todo el bloque.

---

## 43. Tutorial 7: recuperación después de un cierre inesperado

1. Abrir un archivo.
2. Modificarlo sin guardar.
3. Esperar el intervalo de autoguardado.
4. Terminar el proceso o cerrar la terminal abruptamente.
5. Abrir de nuevo el mismo archivo.
6. Responder `s` cuando el editor pregunte si desea restaurar.
7. Guardar con `Ctrl+S`.

Consultar la ruta configurada:

```bash
printf '%s\n' "${EDIT_RECOVERY_DIR:-$HOME/.local/state/perl-editor/recovery}"
```

---

## 44. Tutorial 8: configurar dos espacios y soft-wrap

Crear:

```bash
mkdir -p ~/.config/perl-editor
cat > ~/.config/perl-editor/config <<'EOF'
tab_width=2
autosave_seconds=2
soft_wrap=true
readonly=false
EOF
```

Abrir:

```bash
./edit.pl archivo.py
```

Ahora `Tab` utiliza un ancho visual de dos columnas y las líneas largas pueden ocupar varias filas visuales.

---

## 45. Tutorial 9: modo solo lectura

```bash
./edit.pl --readonly archivo.py
```

Se puede:

- buscar;
- navegar;
- plegar y desplegar visualmente según la versión;
- revisar estadísticas;
- consultar ayuda.

No se puede modificar el buffer. La barra muestra `[RO]`.

---

## 46. Tutorial 10: pestañas y definición

Abrir el primer archivo:

```bash
./edit.pl main.py
```

Abrir otro desde el editor:

```text
F5
```

Escribir:

```text
tab utils.py
```

Cambiar:

```text
F5 → next
```

Buscar una definición:

```text
F5 → def
```

Cuando solicite el nombre, escribir por ejemplo:

```text
conectar
```

---

## 47. Solución de problemas

### `Can't locate Curses.pm`

Instalar:

```bash
sudo apt install libcurses-perl
```

O:

```bash
cpanm Curses
```

### `Can't locate Text/CharWidth.pm`

Instalar:

```bash
sudo apt install libtext-charwidth-perl
```

O:

```bash
cpanm Text::CharWidth
```

### La terminal queda con caracteres extraños

Salir normalmente con `Ctrl+Q`. Si el proceso terminó abruptamente, ejecutar:

```bash
stty sane
reset
```

### `Ctrl+S` no funciona como se espera

El editor usa `raw()` para impedir que la terminal interprete `Ctrl+S` y `Ctrl+Q` como control de flujo XON/XOFF. Si el terminal emulador intercepta la combinación, revisar su configuración.

### `Ctrl+C` no termina el editor

Esto es intencional. El editor usa `raw()` y utiliza `Ctrl+C` para copiar.

### Los emojis se ven mal

Comprobar:

```bash
locale
```

Usar un locale UTF-8 y una fuente con cobertura suficiente. El ancho de emojis puede variar entre terminales.

### El editor no encuentra una recuperación

Comprobar:

```bash
find ~/.local/state/perl-editor/recovery -type f -name '*.manus-recovery'
```

Si se utilizó una ruta personalizada:

```bash
find "$EDIT_RECOVERY_DIR" -type f
```

### El plegado no reconoce un bloque

El plegado es heurístico. Revisar:

- que el archivo tenga una extensión reconocida;
- que las llaves estén equilibradas;
- que la indentación sea consistente;
- que no se trate de una cadena multilínea;
- que el bloque no dependa de una sintaxis especial del lenguaje.

### La interfaz se deforma al redimensionar

La versión actual recalcula las dimensiones mediante `KEY_RESIZE` y fuerza un repintado completo. Si el emulador no envía ese evento, ejecutar el editor de nuevo o cambiar temporalmente el tamaño de la terminal para provocar un redibujado.

### El archivo parece vacío

El editor muestra una línea vacía cuando:

- el archivo no existe;
- el archivo tiene cero bytes;
- el archivo no pudo cargarse como una ruta válida.

Revisar los mensajes de error de permisos y la ruta introducida.

### Aparecen signos como `~T~B` o `V` en lugar de líneas y triángulos

La `Curses` instalada no está enlazada a `libncursesw` o el locale no es UTF-8. Con la versión actual el editor lo detecta y adapta el panel y las filas inferiores. Si aun así ocurre:

- pulsar `i` con el foco en el panel, o `F5` y escribir `pantalla`, para ver el modo en uso;
- probar `panel_overlay = yes` o `panel_unicode = no` en la configuración;
- reinstalar `Curses` enlazada a `libncursesw` (sección 64).

### El texto de mis documentos con tildes se ve mal o el cursor se desalinea

Es la limitación de una `Curses` sin `libncursesw`: el texto de los documentos lo dibuja `Curses`. La solución es reinstalarla enlazada a la versión ancha.

### `Ctrl+V` no abre el panel

Algunas terminales interceptan `Ctrl+V` (por ejemplo, para pegar). Cambiar la tecla con `panel_key = ctrl+LETRA` en la configuración; no valen I, J, M ni H.

### `F5` no hace nada

Algunas terminales envían una secuencia distinta para `F5` según el valor de `TERM`; probar `TERM=xterm-256color`. `F5` funciona también con el foco en el panel de archivos.

### No puedo crear, renombrar o borrar desde el panel

Si el modo solo lectura está activo, esas acciones se bloquean. Se desactiva con `F5` → `readonly`, o quitando `--readonly` y `readonly=true`.

### No veo los archivos que empiezan por punto en el panel

Están ocultos por defecto. Con el foco en el panel, pulsar `.` para mostrarlos; para que arranque mostrándolos, `panel_show_hidden = yes` (sección 62.6).

### La búsqueda no encuentra un archivo oculto

Por defecto sí los incluye (`search_hidden = yes`). Si se configuró `no`, o `follow` con los ocultos escondidos, no aparecerán. Tampoco se entra en carpetas como `.git`, `node_modules` o `.cache` (sección 63).

### Quiero crear un archivo vacío con el nombre que yo elija

Con el foco en el panel: seleccionar la carpeta, pulsar `a`, escribir el nombre y `Enter` (sección 62.7).

### Copio con `Ctrl+C` pero no puedo pegar en otras aplicaciones

Revisa el mensaje que aparece al copiar: debe indicar `portapapeles del sistema: wl-copy`, `xclip` o `xsel`. Si dice que no se pudo acceder al portapapeles del sistema, instala la herramienta adecuada y prueba los comandos directos de la sección 53. En Wayland instala `wl-clipboard`; en X11 instala `xclip` o `xsel`.

### Copio fuera del editor y `Ctrl+U` no pega lo nuevo

`Ctrl+U` intenta leer el portapapeles del sistema en cada pegado. Verifica que la herramienta de lectura de la sesión esté instalada (`wl-paste` en Wayland; `xclip` o `xsel` en X11) y que el editor se haya iniciado desde la misma sesión gráfica. `F5` → `system-paste` permite solicitar la importación manualmente.

### Al copiar aparecen mensajes extraños sobre la pantalla

La integración depende de programas externos. Comprueba que estén instalados y prueba la escritura y lectura desde una terminal gráfica de la misma sesión (sección 53).

### No sé en qué pestaña estoy

La barra informativa muestra `TAB:actual/total` y, a continuación, el nombre del archivo activo. Para cambiar de pestaña, abre `F5` y usa `next` (sección 28); el panel de archivos también permite abrir o seleccionar archivos en pestañas.

### Un archivo con guías no las muestra, o un `.txt` sí las muestra

Pulsar `F5` y escribir `guides`: el mensaje indica qué regla se aplicó (sección 19).

---

## 48. Seguridad y límites

El editor realiza estas operaciones sobre el sistema de archivos:

- lee el archivo solicitado;
- crea archivos temporales de guardado junto al destino;
- reemplaza el destino mediante `rename` al guardar;
- crea directorios de recuperación;
- escribe archivos de recuperación;
- elimina la recuperación después de guardar o descartar;
- registra rutas recientes.

No ejecuta el código que se está editando.

No proporciona aislamiento de permisos. Se ejecuta con los permisos del usuario que lo inicia.

No debe ejecutarse con `sudo` salvo que se comprenda que los archivos creados y las recuperaciones pueden quedar propiedad de `root`.

---

## 49. Desarrollo y comprobaciones

Validar sintaxis:

```bash
perl -c edit.pl
```

Comprobar dependencias:

```bash
perl -MCurses -MText::CharWidth -e 'print "dependencias OK\n"'
```

Comprobar permisos:

```bash
test -x edit.pl && echo ejecutable
```

Ejecutar en una terminal:

```bash
TERM=xterm-256color ./edit.pl archivo.txt
```

Es importante probar manualmente:

- archivo vacío;
- archivo de una sola línea;
- archivo muy largo;
- líneas con tabuladores;
- Unicode y emojis;
- selección de varias líneas;
- cambio de tamaño de la terminal;
- archivo con llaves dentro de cadenas;
- archivo Python indentado;
- reemplazo regex con grupos;
- recuperación después de un cierre inesperado;
- modo solo lectura;
- terminal pequeña;
- panel de archivos: abrir, buscar, crear, renombrar y borrar en una carpeta de pruebas;
- nombres con tildes, emojis y escrituras orientales en el panel;
- archivos con y sin guías (`.txt`, `.log` y `README` frente a `.pl` y `.py`);
- `F5` → `pantalla` para ver el modo de pantalla en uso.

---

## 50. Limitaciones conocidas

El editor es un editor de terminal ligero, no un IDE completo. Actualmente no incluye:

- parser completo para cada lenguaje;
- servidor LSP;
- diagnósticos de sintaxis en tiempo real más allá de los errores léxicos y de delimitadores (sección 66);
- autocompletado semántico por tipos;
- navegación de definiciones entre proyectos;
- múltiples cursores;
- macros de teclado persistentes;
- historial de Undo persistente en disco;
- interfaz visual completa para seleccionar pestañas;
- comparación visual de archivos;
- integración Git incorporada;
- terminal integrada;
- configuración gráfica;
- plugins dinámicos;
- análisis sintáctico completo de cada lenguaje: el resaltado es léxico y heurístico (sección 66.12);
- bloqueo de archivos concurrentes;
- detección completa de cambios externos;
- soporte universal para todos los locales y emuladores;
- cierre individual de pestañas ni «guardar todo»;
- papelera: borrar desde el panel es permanente;
- expresiones regulares en la búsqueda de texto del panel;
- dibujo correcto del texto de los documentos con caracteres no ASCII cuando `Curses` no está enlazada a `libncursesw`.

El plegado, la búsqueda de definiciones y el autocompletado utilizan heurísticas deliberadamente ligeras para mantener el editor autocontenido y sin necesidad de un servidor externo.

---

## 51. Resumen rápido

```bash
# Instalar dependencias en Ubuntu/Debian
sudo apt update
sudo apt install perl libcurses-perl libtext-charwidth-perl

# Preparar
chmod +x edit.pl
perl -c edit.pl

# Ejecutar
./edit.pl archivo.py

# Ejecutar solo lectura
./edit.pl --readonly archivo.py

# Ver ayuda dentro del editor
F1

# Guardar
Ctrl+S

# Buscar
Ctrl+F

# Regex
Ctrl+F → re:patron

# Reemplazar
Ctrl+R

# Deshacer/Rehacer
Ctrl+Z / Ctrl+Y

# Plegar
F9

# Autocompletar
Ctrl+Space

# Paleta
F5

# Panel de archivos
Ctrl+V

# Buscar por nombre / en el contenido (con el foco en el panel)
/   f

# Guías de indentación solo en este archivo
Ctrl+B

# Salir
Ctrl+Q
```

---



## 53. Pegado rápido y portapapeles UTF-8

`Ctrl+C` copia la selección actual; si no hay una selección, copia la línea. `Ctrl+X` corta la selección o la línea. El texto queda guardado dentro del editor y se intenta escribir también en el portapapeles del sistema.

### Herramientas del sistema

El editor no necesita módulos Perl adicionales para esta integración; invoca programas instalados en el sistema, sin usar un shell:

| Programa | Sesión | Paquete Ubuntu/Debian |
|---|---|---|
| `wl-copy` / `wl-paste` | Wayland (`WAYLAND_DISPLAY`) | `wl-clipboard` |
| `xclip` | X11 (`DISPLAY`) | `xclip` |
| `xsel` | X11 (`DISPLAY`) | `xsel` |

Si están definidas ambas variables de sesión, primero se intenta Wayland y después X11. En X11 se intenta `xclip` y luego `xsel`. Si no existe la variable correspondiente, ese backend no se intenta. Instala las herramientas que correspondan a tu sesión:

```bash
# Wayland
sudo apt install wl-clipboard

# X11: instala uno de los dos
sudo apt install xclip
# o
sudo apt install xsel
```

### Qué indica el editor

Después de copiar o cortar, la barra de mensajes indica si se actualizó el portapapeles del sistema, por ejemplo:

```text
Copiadas 4 lineas (portapapeles del sistema: xclip)
Copiadas 4 lineas (copia interna lista; no se pudo acceder al portapapeles del sistema)
```

El nombre de la primera herramienta que aceptó el texto aparece entre paréntesis. Si falla la integración del sistema, la copia interna todavía se puede pegar dentro del editor.

### Cómo comprobar que el programa del portapapeles funciona

Primero verifica qué sesión y programas están disponibles:

```bash
printf 'XDG_SESSION_TYPE=%s\nWAYLAND_DISPLAY=%s\nDISPLAY=%s\n' \
  "$XDG_SESSION_TYPE" "$WAYLAND_DISPLAY" "$DISPLAY"
command -v wl-copy wl-paste xclip xsel
```

En Wayland, prueba una escritura y lectura directa:

```bash
printf 'prueba Wayland: áéíóú ñ 😀\n' | wl-copy
wl-paste --no-newline
printf '\n'
```

En X11, prueba `xclip`:

```bash
printf 'prueba X11: áéíóú ñ 😀\n' | xclip -selection clipboard
xclip -selection clipboard -o
printf '\n'
```

Si usas `xsel` en X11:

```bash
printf 'prueba X11 con xsel: áéíóú ñ 😀\n' | xsel --clipboard --input
xsel --clipboard --output
printf '\n'
```

El texto devuelto debe coincidir con el texto de prueba. Estos comandos deben ejecutarse dentro de una terminal gráfica de la misma sesión, no con `sudo`; si aparece un error como “cannot open display” o no está definida `WAYLAND_DISPLAY`, revisa que la terminal pertenezca a la sesión gráfica correcta.

### Comprobarlo con el editor

1. Abre el editor desde esa misma terminal gráfica: `perl ./edit.pl archivo_prueba.txt`.
2. Selecciona texto y pulsa `Ctrl+C`. La barra debe indicar el backend, por ejemplo `portapapeles del sistema: wl-copy` o `xclip`.
3. Pega en otra aplicación con su atajo habitual. En muchas terminales es `Ctrl+Shift+V`; en aplicaciones gráficas suele ser `Ctrl+V`.
4. Para probar el camino inverso, copia una frase desde otra aplicación y vuelve al editor. Coloca el cursor donde quieras y pulsa `Ctrl+U`; debe insertar el contenido del portapapeles del sistema.
5. Si la lectura del sistema no está disponible, `Ctrl+U` usa la última copia interna del editor. También puedes abrir `F5` y ejecutar `system-paste` para importar manualmente; el comando alternativo es `pegar-sistema`.

Si la prueba directa de `wl-paste`/`xclip`/`xsel` funciona pero el editor no, comprueba que lo ejecutaste desde la misma sesión gráfica y que la barra de mensajes no indica que el backend falló.

### Prueba de texto y Undo

Copiar y pegar este bloque para verificar Unicode, líneas vacías y saltos de línea:

```text
primera línea: áéíóú ñ

segunda línea: 😀 🚀 ∑ ≠ 中文
tercera línea con tabulador:    fin
```

Después de pegarlo, `Ctrl+Z` debe deshacer el bloque y `Ctrl+Y` rehacerlo. El pegado se registra como una operación de Undo.

### Notas de rendimiento

El contenido pegado sigue pasando por un snapshot de Undo para mantener la seguridad de la edición. Por eso, en documentos enormes, el coste principal puede seguir siendo la copia del buffer para Undo, no el algoritmo de pegado. El historial está limitado a 200 operaciones y aproximadamente 32 MiB.



## 54. Lectura y navegación optimizadas para líneas enormes

La versión actual evita recalcular todo el documento cada vez que se pulsa una flecha. Esto es especialmente importante en archivos con líneas de miles o cientos de miles de caracteres.

### Caché de layout

El editor mantiene un estado de layout y solamente vuelve a construir las filas visibles cuando cambia algo relevante:

- edición del buffer;
- plegado o desplegado;
- cambio de pestaña;
- cambio de tamaño de la terminal;
- cambio de soft-wrap.

La navegación normal reutiliza el layout existente. La función `refresh_display_rows()` retorna inmediatamente cuando el layout sigue válido.

### Índice de filas visibles

El mapa `%display_index_by_row` relaciona las líneas lógicas con sus filas visibles. Esto evita recorrer todas las filas desde el principio cada vez que se cambia de línea.

Los bloques plegados solamente registran su fila inicial visible; no se recorren todas las líneas ocultas para construir el índice.

### Caché de métricas visuales

Se utilizan cachés para evitar repetir cálculos costosos:

```perl
%visual_width_cache
%expanded_line_cache
%visual_columns_cache
```

Estos cachés almacenan:

- ancho visual de una línea;
- expansión de tabuladores;
- columnas acumuladas para posicionar el cursor.

La tabla de columnas permite obtener directamente la posición visual del cursor sin volver a calcular el ancho de todo el prefijo mediante `substr`.

### Ruta rápida ASCII

Cuando una línea solo contiene caracteres ASCII, `visual_slice()` utiliza directamente `substr()` para obtener el tramo visible. Para Unicode, emojis o caracteres de ancho doble conserva el recorrido seguro por columnas visuales.

### Invalidación segura

Los cachés se limpian cuando el buffer cambia. También se invalidan cuando se modifica el viewport o el estado de plegado. Esto evita mostrar métricas antiguas después de una edición.

### Resultado de prueba

Se probó con:

```text
1.200 líneas
5.000 caracteres por línea
800 movimientos verticales
```

La navegación terminó sin errores de Curses, `substr` ni valores no inicializados.

### Coste que permanece

La primera lectura o el primer dibujo de una línea enorme todavía debe calcular sus métricas. Después de esa primera operación, las navegaciones posteriores reutilizan el resultado.

Una edición que cambia una línea invalida las métricas de esa sesión de renderizado para garantizar consistencia. El Undo sigue usando snapshots completos limitados a 200 operaciones y aproximadamente 32 MiB.



## 55. Barras inferiores y mensajes de estado

La interfaz reserva filas independientes para evitar que los mensajes temporales sobrescriban la información fija o la ayuda. De arriba hacia abajo, la parte inferior queda organizada así:

```text
[barra de información del archivo]
[F1 Ayuda | Ctrl+S Guardar | Ctrl+F Buscar | ...]
[Mensaje: Guardado en archivo.txt]
```

### Barra de información

Muestra permanentemente datos como:

- archivo actual;
- estado `OK`, `MOD`, `REC` o `RO`;
- codificación UTF-8;
- extensión;
- línea y columna;
- longitud lógica y visual;
- indentación y ancho de tabulador;
- scroll vertical y horizontal;
- tamaño del viewport;
- bloques plegados;
- marcadores;
- operaciones Undo/Redo;
- cantidad de líneas del portapapeles.

Esta barra no cambia cuando se ejecuta un guardado o una búsqueda.

### Barra de ayuda

Muestra permanentemente los atajos principales:

```text
F1 Ayuda | Ctrl+S Guardar | Ctrl+F Buscar | Ctrl+A Todo | Ctrl+C/X/U Copiar/Cortar/Pegar | Ctrl+Q Salir | Ctrl+V Archivos
```

La ayuda ya no es reemplazada por `$status_msg`.

### Barra de mensajes

Los avisos temporales aparecen exclusivamente en la tercera barra:

```text
Mensaje: Guardado en kk.txt
```

Otros ejemplos:

```text
Mensaje: Cambios recuperados; guarda para conservarlos
Mensaje: Pegado
Mensaje: Modo solo lectura
Mensaje: No se encontro pareja
```

Cuando no existe un aviso, la barra muestra:

```text
Listo
```

El área de texto se reduce para reservar estas filas, de modo que el contenido nunca se dibuja encima de ellas.

---

## 56. Líneas vacías y final de archivo

El editor conserva la línea vacía lógica que aparece después de un salto de línea final. Por ejemplo, este archivo contiene dos líneas de texto y una posición de edición vacía al final:

```text
uno
dos

```

Internamente se interpreta como:

```text
línea 1: uno
línea 2: dos
línea 3: vacía
```

Esto permite colocar el cursor en la línea final y escribir como en otros editores.

### Comportamiento de `Enter`

Al pulsar `Enter`:

1. se divide la línea actual;
2. se crea la línea siguiente;
3. se conserva la indentación inicial;
4. el cursor se mueve a la nueva línea;
5. el layout anterior se invalida;
6. se recalculan el scroll y la posición visual;
7. el cursor queda listo para continuar escribiendo.

La invalidación ocurre antes de `ensure_visible()`. Esto evita que el índice de filas anterior devuelva el cursor al principio del documento después de pulsar `Enter`.

Ejemplo:

```text
texto original|
                Enter
texto original
|
```

Con indentación:

```python
    print("hola")|
                   Enter
    print("hola")
    |
```

### Movimiento entre líneas

El cursor sigue el comportamiento habitual de un editor:

- `Right` avanza carácter por carácter;
- `Right` en el final de línea pasa a la columna 0 de la siguiente;
- `Left` en la columna 0 vuelve al final de la línea anterior;
- una línea vacía recibe correctamente el cursor en la columna 0;
- el scroll horizontal se reajusta después del movimiento;
- el último fragmento de líneas enormes permanece visible.

### Guardado del final de archivo

El guardado conserva como máximo un salto de línea final normal:

```text
uno\ndos\n
```

No se añade automáticamente una segunda línea vacía en disco:

```text
uno\ndos\n\n
```

La línea vacía final se conserva para la edición visual, pero no se transforma en un salto adicional al guardar. La misma política se utiliza para el archivo de recuperación automática.

Un archivo vacío puede seguir guardándose vacío; el editor no le agrega contenido artificial.

### Diferencia entre pantalla y archivo

La fila vacía final visible es una posición de edición del buffer. No significa necesariamente que el archivo tenga dos saltos de línea finales. Al guardar, el serializador escribe el contenido textual y, si corresponde, un único `LF` final.



## 58. Barra temporal enriquecida

La barra de mensajes ahora muestra información adicional sin invadir las otras barras:

```text
[OK #17] Guardado en kk.txt
[ERROR #18] Error al guardar: permiso denegado
[INFO #19] Sugerencia 2/5: conectar (Ctrl+Space otra)
[IDLE] Listo | mensajes:19
```

### Componentes

- **Tipo:** `OK`, `ERROR`, `INFO` o `IDLE`.
- **Secuencia:** contador incremental del mensaje mostrado.
- **Texto:** descripción de la acción o del error.
- **Contador:** número de mensajes conservados en el historial breve cuando no hay un aviso activo.

El editor conserva los últimos 12 mensajes en memoria. La barra solamente muestra el mensaje activo; el historial se consulta mediante el comando `messages` o `mensajes`.

La clasificación es automática. Los avisos de guardado, pegado, búsqueda, plegado, Undo y acciones exitosas se clasifican como `OK`; errores, búsquedas sin resultado y comandos inexistentes como `ERROR`; el resto como `INFO`.

---

## 59. Comandos adicionales de la paleta

La paleta se abre con su atajo habitual y acepta los siguientes comandos: 

| Comando | Alias | Función |
|---|---|---|
| `save` | `guardar` | Guarda el archivo actual. |
| `undo` | `deshacer` | Deshace la última operación. |
| `redo` | `rehacer` | Rehace la última operación. |
| `goto N` | `ir N` | Va a la línea `N`. |
| `tab RUTA` | — | Abre una ruta en una pestaña. |
| `next` | `siguiente` | Cambia a la siguiente pestaña. |
| `fold` | `plegar` | Pliega el bloque de la línea actual. |
| `unfold` | `desplegar` | Despliega todos los bloques. |
| `fold-top` | `plegar-nivel-1` | Pliega bloques principales. |
| `fold-all` | `plegar-todo` | Pliega todos los bloques detectados. |
| `comment` | `comentar` | Comenta o descomenta la línea o selección. |
| `mark` | `marcar` | Alterna un marcador en la línea actual. |
| `next-mark` | `siguiente-marca` | Va al siguiente marcador. |
| `messages` | `mensajes` | Muestra un resumen del historial temporal. |
| `trim` | `quitar-espacios` | Elimina espacios finales. |
| `wrap` | `soft-wrap` | Activa o desactiva el ajuste visual. |
| `readonly` | `solo lectura` | Activa o desactiva el modo protegido. |
| `system-paste` | `pegar-sistema` | Importa el portapapeles del sistema. |
| `sort` | `ordenar` | Ordena las líneas seleccionadas. |
| `upper` | `mayusculas` | Convierte la línea actual a mayúsculas. |
| `lower` | `minusculas` | Convierte la línea actual a minúsculas. |
| `match` | `pareja` | Busca el delimitador coincidente. |
| `def` | `definicion` | Busca la definición de un nombre en el archivo actual. |
| `files` | `archivos`, `panel` | Abre y enfoca el panel de archivos. |
| `guides` | `guias` | Muestra si hay guías de indentación y por qué regla; admite `on`, `off` y `auto`. |
| `pantalla` | `screen` | Muestra el modo de pantalla en uso y el locale. |
| `recientes` | — | Muestra archivos recientes. |

Los comandos que modifican el buffer respetan el modo solo lectura y el historial Undo/Redo.

## 60. Licencia

El archivo no contiene una declaración de licencia en su cabecera. Antes de distribuirlo públicamente, añadir una licencia explícita, por ejemplo MIT, GPL-3.0 o la que corresponda al proyecto.

También conviene documentar la procedencia y licencia de las dependencias Perl y de cualquier código incorporado posteriormente.

## 61. Pegado del mouse sin indentación acumulativa

El pegado realizado con el botón central del mouse ahora utiliza el protocolo **bracketed paste** de la terminal. La terminal envía el contenido entre `ESC[200~` y `ESC[201~`; el editor lo reconoce como una sola operación y no procesa cada salto de línea como si el usuario hubiera presionado Enter.

Esto corrige el caso de copiar `.bashrc`, archivos de configuración o código con indentación existente hacia un archivo vacío. Se conservan:

- espacios iniciales y finales;
- tabuladores;
- saltos de línea;
- líneas vacías;
- Unicode y caracteres especiales;
- la indentación original, sin agregar la indentación del contexto de destino.

El pegado se registra como una única operación de **Undo**. Los saltos `CRLF` se normalizan internamente a `LF`, igual que al cargar otros archivos, sin alterar el contenido visible.

Al salir, el editor desactiva nuevamente el modo bracketed paste para no dejar cambios en la terminal.

## 62. Panel de archivos

`Ctrl+V` abre el panel a la izquierda y le da el foco. Con el foco en el panel, `Ctrl+V` lo cierra. `Esc` o `Tab` devuelven el foco al editor sin cerrarlo. Se puede abrir al iniciar con `panel_open = yes`, y cambiar la tecla con `panel_key`.

El panel se oculta solo si la terminal tiene menos de 70 columnas. Su ancho automático es un tercio de la pantalla (entre 20 y 32 columnas); con `<` y `>` se ajusta hasta la mitad de la pantalla y con `0` vuelve al automático.

### 62.1. Qué muestra

- **Título:** la carpeta raíz (si es larga, se conserva el final de la ruta).
- **Árbol:** carpetas primero, con guías `├ └ │`, carpetas en cian y el archivo actual en verde si la terminal tiene color; los archivos abiertos llevan `•`.
- **Columna derecha:** el tamaño (`999B`, `1.5K`, `12M`) o la fecha si se ordena por fecha (`HH:MM`, `dd/mm` o el año).
- **Pie:** posición y orden (`4/45  nombre`) o, con el foco, los atajos principales.
- **Barra de desplazamiento:** el separador marca con `┃` la parte visible.

Los enlaces simbólicos a carpetas se marcan con `@` y no se despliegan (se entra en ellos como nueva raíz). Los archivos especiales (FIFO, sockets, enlaces rotos) se muestran atenuados y no se abren.

### 62.2. Teclas con el foco en el panel

| Tecla | Acción |
|---|---|
| `↑` `↓` `Re Pág` `Av Pág` `Inicio` `Fin` | Mover la selección. |
| `Enter` o `→` | Abrir el archivo, o desplegar la carpeta. |
| `←` | Contraer la carpeta, o ir a la carpeta contenedora. |
| `Retroceso` | Subir a la carpeta superior. |
| `/` | Buscar por nombre (sección 63). |
| `f` | Buscar texto dentro de los archivos (sección 63). |
| `a` / `A` | Nuevo archivo / nueva carpeta. |
| `m` o `F2` | Renombrar. |
| `x` o `Supr` | Borrar. |
| `g` | Ir a una carpeta escribiendo la ruta (acepta `~` y rutas relativas). |
| `c` | Ubicar en el árbol el archivo que se está editando. |
| `y` | Copiar la ruta al portapapeles interno del editor (se pega con `Ctrl+U`). |
| `o` | Ordenar: nombre, fecha, tamaño. |
| `<` `>` `0` | Ancho del panel: menos, más, automático. |
| `.` | Mostrar u ocultar archivos ocultos. |
| `r` | Actualizar el listado. |
| `?` | Abrir la ayuda integrada. |
| `i` | Mostrar el modo de pantalla en uso. |
| `Esc` o `Tab` | Volver al editor. |
| `Ctrl+Q`, `Ctrl+S`, `F1`, `F5` | Funcionan como en el editor. |

### 62.3. Abrir archivos

`Enter` abre el archivo seleccionado y devuelve el foco al editor. El panel comprueba antes de abrir:

- si ya está abierto, cambia a su pestaña en lugar de duplicarlo;
- los archivos que no son regulares o no se pueden leer se rechazan con un mensaje;
- los archivos binarios (con bytes nulos) se rechazan;
- los de más de 100 MB se rechazan, y los de más de 5 MB piden confirmación;
- si el contenido no es UTF-8 válido, pide confirmación, porque al guardar se reemplazarían los bytes no válidos.

### 62.4. Crear, renombrar y borrar

- **Crear (`a`, `A`):** el nombre se escribe en la barra inferior y se crea dentro de la carpeta seleccionada (o la que contiene al archivo seleccionado). Un archivo nuevo se abre para editarlo. No admite `/` en el nombre ni los nombres `.` y `..`, y nunca sobrescribe lo existente.
- **Renombrar (`m`, `F2`):** el aviso trae el nombre actual para editarlo. Si el archivo, o una carpeta que lo contiene, está abierto en una pestaña, se actualizan la pestaña, el nombre del archivo actual y las carpetas desplegadas, de modo que `Ctrl+S` guarde en la ruta nueva.
- **Borrar (`x`, `Supr`):** pide confirmación y es **permanente**. Solo borra archivos, enlaces (sin tocar su destino) y carpetas vacías, y se niega si el archivo está abierto en el editor.
- En modo solo lectura (`--readonly`, `readonly=true` o `F5` → `readonly`) estas tres acciones se bloquean.

### 62.5. Límites de seguridad

- Se leen como máximo 5000 entradas por carpeta y 20 000 filas en total; el resto se indica con una fila «(+N más)».
- Los nombres con caracteres de control se muestran con `?` para no romper la pantalla.
- Un error de permisos, una carpeta que desaparece o un archivo ilegible se muestran como mensaje y no cierran el editor.

### 62.6. Archivos ocultos

En Linux son ocultos los archivos y carpetas cuyo nombre empieza por punto (`.bashrc`, `.config`, `.env`). El panel los esconde por defecto.

- **Mostrarlos u ocultarlos:** con el foco en el panel, pulsar `.`. Mientras estén visibles, el pie del panel muestra `+ocultos`.
- **Arrancar mostrándolos:** `panel_show_hidden = yes` en la configuración.
- **Búsqueda:** por defecto la búsqueda sí incluye los ocultos (sección 63); se controla con `search_hidden`.

### 62.7. Crear un archivo vacío para empezar a editarlo

1. `Ctrl+V` abre el panel.
2. Moverse a la carpeta donde se quiere crear el archivo. El archivo se crea dentro de la carpeta seleccionada o, si hay un archivo seleccionado, en la carpeta que lo contiene. Con `g` se puede escribir directamente la ruta de la carpeta (acepta `~`).
3. Pulsar `a`. En la barra inferior aparece `Nuevo archivo en <carpeta>:`.
4. Escribir el nombre que se quiera, con su extensión (`notas.md`; también puede empezar por punto, como `.env`), y `Enter`.

El archivo se crea vacío y se abre en el editor para empezar a escribir (en una pestaña propia o en la actual, según `open_in_tabs`). Si ya existe un archivo con ese nombre no se sobrescribe y aparece un mensaje. `A` crea una carpeta de la misma manera. Un archivo oculto recién creado se abre, pero no aparece en el árbol hasta mostrar los ocultos con `.`.

### 62.8. Una pestaña por archivo (`open_in_tabs`)

| Valor | Efecto |
|---|---|
| `yes` (predeterminado) | Cada archivo que se abre desde el panel (con `Enter`, desde una búsqueda o recién creado con `a`) va a su propia pestaña. |
| `no` | El archivo se abre en la pestaña actual, reemplazándola, siempre que no tenga cambios sin guardar. |

Con `no`, si la pestaña actual tiene cambios sin guardar, el archivo se abre en una pestaña nueva y la barra de mensajes lo avisa, para no perder trabajo. En ambos modos, si el archivo ya está abierto en otra pestaña, se cambia a ella. Al reemplazar, se reinician el historial de Undo/Redo, los marcadores y el plegado de la pestaña.

Esta opción no afecta al comando `tab RUTA` de la paleta, que siempre abre una pestaña nueva.

---

## 63. Búsqueda en el panel

### 63.1. Por nombre (`/`)

Los resultados cambian con cada tecla. El disco se recorre una sola vez al empezar la búsqueda (hasta 40 000 entradas y 12 niveles, sin seguir enlaces) y cada tecla filtra ese índice en memoria.

La búsqueda ignora mayúsculas y tildes. Admite:

- **varias palabras:** todas deben aparecer (`doc man`);
- **comodines:** `*` y `?` sobre el nombre (`*.md`, `inv*`);
- **carpeta y nombre:** una palabra con `/` se compara con la ruta relativa (`docs/man`);
- **coincidencia difusa:** desde 3 letras, en orden pero no seguidas (`invnan` encuentra `Investigación Ñandú.txt`).

Los resultados se ordenan por relevancia: nombre exacto, nombre que empieza por el texto, inicio de palabra, coincidencia en el interior, coincidencia solo en la carpeta y por último la difusa. A igualdad, los nombres más cortos y menos profundos van primero. Lo que coincide se resalta (negrita, o amarillo con color) y la carpeta se muestra en tenue después del nombre.

Dentro de la búsqueda:

| Tecla | Acción |
|---|---|
| Letras, `Retroceso` | Editar la consulta. |
| `↑` `↓` `Re Pág` `Av Pág` `Inicio` `Fin` | Mover la selección entre los resultados. |
| `Tab` | Cambiar entre búsqueda por nombre y por contenido. |
| `Enter` | Abrir el resultado seleccionado (una carpeta pasa a ser la nueva raíz). |
| `Esc` | Cancelar y volver al árbol con la selección anterior. |

Se muestran como máximo 500 resultados; si hay más, una última fila lo indica.

**Archivos ocultos.** Los archivos y carpetas que empiezan por punto **sí se incluyen** por defecto, de modo que `bashrc` encuentra `.bashrc`. La clave `search_hidden` lo controla:

| Valor | Efecto |
|---|---|
| `yes` (predeterminado) | Incluye siempre los ocultos. |
| `no` | Nunca los incluye. |
| `follow` | Los incluye solo mientras estén visibles en el panel (tecla `.`). |

No se entra en el contenido de `.git`, `.svn`, `.hg`, `node_modules`, `__pycache__`, `.cache`, `.npm`, `.cargo`, `.rustup`, `.gradle`, `.m2` y `.venv`; esas carpetas sí pueden aparecer como resultado.

### 63.2. Dentro de los archivos (`f`)

Se escribe el texto y se pulsa `Enter` para buscar (no es en vivo, porque hay que leer los archivos). Todas las palabras deben aparecer **en la misma línea**; la comparación ignora mayúsculas y tildes y es literal, sin expresiones regulares. Los resultados se muestran como `archivo:línea`; con el foco en el panel, el pie muestra el texto de la línea.

Al abrir un resultado, el editor salta a esa línea y deja el cursor en la columna de la coincidencia.

Para no bloquear el editor, la búsqueda:

- omite los archivos binarios y los de más de 1 MB, e incluye los ocultos según `search_hidden`;
- lee como máximo 4000 archivos y 40 MB;
- se detiene a los 2,5 segundos;
- muestra hasta 20 coincidencias por archivo y 500 en total.

Si se alcanza algún límite, una última fila indica «(búsqueda parcial)».

---

## 64. Modos de pantalla y soporte Unicode

Una `Curses` de Perl enlazada a `libncurses` sin la «w», o iniciada con un locale que no es UTF-8, no puede dibujar caracteres de varios bytes: los símbolos aparecen como `~T~B`, `V` o similares, y las filas se desalinean. Para evitarlo, el editor hace dos cosas al arrancar:

1. **Elige un locale UTF-8:** el del entorno si lo es; si no, prueba `C.UTF-8`, `en_US.UTF-8`, `es_EC.UTF-8` y `es_ES.UTF-8`.
2. **Comprueba si `Curses` dibuja bien UTF-8** escribiendo un carácter de prueba y mirando cómo queda en pantalla.

Según el resultado hay tres modos:

| Modo | Qué significa |
|---|---|
| `Curses` con UTF-8 ancho | Todo se dibuja con símbolos Unicode. |
| `Curses` sin UTF-8 ancho: dibujo directo | El panel y las filas inferiores con texto no ASCII se pintan directamente en la terminal justo después de `refresh()`, con secuencias estándar y restaurando el cursor. Los nombres con ñ, tildes, emojis y escrituras orientales salen reales. |
| Solo ASCII | Símbolos ASCII (`\|`, `#`, `>`, `v`) y nombres sin tildes. Se activa con `panel_overlay = no` o `panel_unicode = no`. |

El dibujo directo cubre el panel de archivos, la barra de estado (nombre del archivo), la barra de mensajes y el aviso inferior donde se escribe o se renombra. **No cubre el texto de los documentos**, que sigue dibujando `Curses`: con una `Curses` sin `libncursesw`, las letras acentuadas, la ñ y los emojis dentro del documento pueden verse mal y desalinear el cursor.

### 64.1. Cómo saber qué modo se está usando

- Con el foco en el panel, pulsar `i`.
- O bien `F5` y escribir `pantalla`.

El mensaje indica el modo y el locale, por ejemplo:

```text
Pantalla: Curses con UTF-8 ancho (locale C.UTF-8)
```

### 64.2. Claves de configuración

| Clave | Valores | Efecto |
|---|---|---|
| `panel_unicode` | `auto`, `yes`, `no` | `no` fuerza ASCII; `yes` supone que `Curses` dibuja bien Unicode. |
| `panel_overlay` | `auto`, `yes`, `no` | `no` desactiva el dibujo directo; `yes` lo fuerza. |

### 64.3. Solución definitiva

Reinstalar la `Curses` de Perl enlazada a `libncursesw` (sección 5 explica cómo comprobarlo). Con eso, todo el editor, incluido el texto de los documentos, usa Unicode de forma nativa.

---

## 65. Cambios de comportamiento recientes

Resumen de lo que cambia respecto a versiones anteriores de esta documentación:

- **Guías de indentación:** ya no se dibujan en texto corriente (`.txt`, `.log`, `.md`, `README`, `LICENSE`, `COPYING`...). Se configuran con `guides_off`, `guides_on`, `guides_defaults`, `guides_unnamed` e `indent_guides` (sección 19).
- **`Ctrl+B`:** ahora actúa solo en el archivo actual, no en todos a la vez.
- **Panel de archivos:** nueva función con `Ctrl+V` (secciones 62 y 63).
- **Opciones de línea de comandos:** pueden ir en cualquier orden. Antes, `--config` seguido de `--recovery-dir` hacía que el editor abriera un archivo llamado `--recovery-dir`.
- **Configuración:** se admite un comentario al final de una línea (`clave = valor   # nota`). Antes ese texto se interpretaba como parte del valor.
- **Pestañas:** cada una tiene su propio historial de Undo/Redo; abrir un archivo con error de lectura ya no daña el buffer actual; `tab RUTA` respeta las mayúsculas de la ruta.
- **Salir con `Ctrl+Q`:** avisa también cuando hay cambios sin guardar en otras pestañas.
- **Modo solo lectura:** bloquea también crear, renombrar y borrar desde el panel.
- **Pantalla:** selección automática de locale UTF-8, detección del soporte Unicode de `Curses` y dibujo directo de los nombres (sección 64). Los marcadores de plegado y de línea pasan a ASCII (`v`, `>`, `*`) cuando `Curses` no admite caracteres anchos.
- **Redimensionado:** fuerza un repintado completo para evitar restos.
- **Ayuda integrada (`F1`):** incluye las secciones del panel de archivos y de las guías de indentación.
- **Búsqueda y archivos ocultos:** la búsqueda por nombre y por contenido ahora incluye por defecto los archivos y carpetas ocultos (`search_hidden`); antes los omitía salvo que se hubieran mostrado con `.`. No entra en carpetas pesadas como `.git` o `.cache`.
- **Panel:** nueva opción `panel_show_hidden` para arrancar mostrando los ocultos.
- **Portapapeles del sistema:** `Ctrl+C` y `Ctrl+X` intentan sincronizar la copia con `wl-copy`, `xclip` o `xsel`; el mensaje informa si funcionó. `Ctrl+U` lee el portapapeles del sistema y, si no está disponible, usa la copia interna. Se documentan pruebas directas para X11 y Wayland en la sección 53.
- **Resaltado de sintaxis:** ya no se ve todo el texto en blanco. Nuevo motor modular con 22 lenguajes (más `plain` y `generic`), parejas coloreadas por nivel, errores en rojo, línea actual, palabra bajo el cursor, espacios finales opcionales, selección con colores, código incrustado en Markdown, autocierre y `Ctrl+]` (sección 66). Opciones nuevas: `--highlight`, `--syntax`, `--list-syntax`, y las claves `syntax*`, `bracket_colors`, `match_brackets`, `auto_pair`, `cursor_line` en la configuración.
- **Paleta de comandos:** la pista de `F5` se acorta a `(save, undo, redo, goto, theme, pantalla)`; se aceptan unos 60 comandos nuevos y existentes (sección 30). Nuevos: `save-as`, `reload`, `insert`, `top`, `bottom`, `info`, `stats`, `help`, `numbers`, `tabwidth`, `copy-all`, `date`, `time`, `datetime`, `dup`, `join`, `title`, `reverse`, `dedupe`, `unique`, `delblank`, `squeeze`, `sort-r`, `sort-n`, `sort-u`, `detab`, `entab`, `fmt`, `export` y `formats`. `goto` sin número ya pregunta la línea. `Esc` o `Enter` vacío cancelan sin mensaje. En modo solo lectura la paleta bloquea los comandos que modifican (antes `trim`, `comment`, `undo`, `redo` y `save` no estaban protegidos y podían ejecutarse desde `F5`).
- **Idioma de la interfaz:** `F5 language` cambia entre español, inglés y portugués (más los paquetes `.lang` que se añadan), con lista interactiva, y **se guarda** en el archivo `prefs`; `F5 reset` borra solo esas preferencias guardadas y vuelve a los valores de fábrica. Opción `--lang`, clave `language` y `lang_dir` (secciones 30.8 y 68). También se corrigió que `goto N` ignoraba el número y volvía a preguntarlo.
- **Exportación:** `export FORMATO` genera `txt`, `html`, `md`, `rtf`, `ansi`, `json` y `pdf` con los colores del resaltado, sin programas externos (sección 67).
- **Indicador de pestañas:** la barra informativa muestra `TAB:actual/total` y el nombre del archivo activo; `F5` → `next` cambia a la pestaña siguiente.
- **Idioma:** nuevo comando `language` (menú, persistente en `prefs`) y `reset` (sección 68).
- **Barra informativa:** muestra la extensión y el lenguaje de sintaxis activo, por ejemplo `[PL/perl]`.
- **Abrir archivos desde el panel:** nueva opción `open_in_tabs`; el valor predeterminado (`yes`) mantiene el comportamiento anterior de una pestaña por archivo, y `no` reutiliza la pestaña actual cuando no tiene cambios.

---

## 66. Resaltado de sintaxis avanzado

El editor incluye un motor de resaltado propio, escrito en Perl puro y sin módulos adicionales. Funciona con la terminal de siempre (16 o 256 colores), no ralentiza la escritura y está separado de la lógica de edición.

### 66.1. Qué se resalta

| Elemento | Ejemplo | Clase de color |
|---|---|---|
| Comentarios | `# nota`, `// nota`, `/* ... */` | `comment` (y `todo` para `TODO`, `FIXME`, `XXX`, `HACK`, `BUG`, `NOTE`, `OJO`, `NOTA`) |
| Cadenas | `"texto"`, `'texto'`, `` `texto` `` | `string` |
| Caracteres de escape | `\n`, `\t`, `\\`, `\"`, `\x41` | `escape` |
| Números enteros y decimales | `42`, `3.14`, `0xFF`, `1e-3` | `number` |
| Valores booleanos | `true`, `false` | `boolean` |
| Constantes | `null`, `undef`, `None`, `STDERR` | `constant` |
| Palabras reservadas | `if`, `else`, `while`, `for`, `return`, `my`, `sub`, `use` | `keyword` |
| Funciones integradas | `print`, `push`, `len`, `console` | `builtin` |
| Variables | `$x`, `@lista`, `%hash`, `$ENV{HOME}`, `${NOMBRE}` | `variable` |
| Nombres de funciones y su definición | `sub guardar`, `def f(x)`, `llamada(...)` | `function`, `funcdef` |
| Clases y módulos | `Foo::Bar->new`, `class A`, `use strict` | `type` |
| Operadores | `= == != + - * / < >` | `operator` |
| Separadores | `: ; , .` | `separator` |
| Corchetes, paréntesis y llaves | `[ ] ( ) { }` | `bd0`…`bd5` (por nivel), `bracket_error` |
| URLs | `http://…`, `https://…` (también dentro de cadenas y comentarios) | `url` |
| Rutas | `/etc/hosts`, `~/doc`, `./x`, `{HOME}/Juegos` | `path` |
| Secciones de configuración | `[section.web]` | `section` |
| Claves | `Escritorio = …`, `"nombre":`, `clave:` | `key` |
| Expresiones regulares | `/ab+c/i`, `m{…}x`, `s/a/b/g` | `regex` |
| Errores | cierre sin apertura, cadena sin cerrar, valor inválido en JSON | `error`, `bracket_error`, `unterminated` |

Los delimitadores que aparecen dentro de cadenas o comentarios **no** se colorean como delimitadores ni cuentan para las parejas.

### 66.2. Lenguajes y detección

El lenguaje se elige, por este orden:

1. Lo que se haya forzado con `F5` → `syntax LENGUAJE` (solo para ese archivo y esa sesión) o con `--syntax`.
2. Las asociaciones del usuario (`syntax_assoc`).
3. El nombre del archivo (`.bashrc`, `PKGBUILD`, `.gitconfig`…) o su extensión.
4. La primera línea `#!` (por ejemplo `#!/usr/bin/env python3`).
5. Si no se reconoce nada, el perfil `generic`.

| Perfil | Extensiones principales |
|---|---|
| `perl` | `pl`, `pm`, `t`, `psgi`, `cgi` |
| `bash` | `sh`, `bash`, `zsh`, `ksh`, `.bashrc`, `.profile`, `PKGBUILD` |
| `python` | `py`, `pyw`, `pyi` |
| `javascript` | `js`, `mjs`, `cjs`, `jsx` |
| `typescript` | `ts`, `tsx`, `mts`, `cts` |
| `json` | `json`, `jsonc`, `json5`, `geojson` |
| `yaml` | `yml`, `yaml` |
| `toml` | `toml` |
| `ini` | `ini`, `conf`, `cfg`, `desktop`, `service`, `properties`, `.gitconfig` |
| `html` | `html`, `htm`, `xhtml` (con `<script>` y `<style>` incrustados) |
| `xml` | `xml`, `svg`, `xsl`, `xsd`, `rss`, `plist` |
| `css` | `css`, `scss`, `less` (aproximado) |
| `markdown` | `md`, `markdown` (los bloques ```` ```perl ````, ```` ```python ````, etc. se colorean con su lenguaje) |
| `c` | `c`, `h` |
| `cpp` | `cpp`, `cc`, `cxx`, `hpp`, `hh` |
| `java` | `java` |
| `go` | `go` |
| `rust` | `rs` |
| `sql` | `sql`, `psql`, `mysql` |
| `diff` | `diff`, `patch`: líneas añadidas en verde, borradas en rojo, cabeceras y `@@` |
| `makefile` | `Makefile`, `GNUmakefile`, `mk` |
| `dockerfile` | `Dockerfile`, `Containerfile` |
| `plain` | `txt`, `log`, `rst`, `csv`, `README`, `LICENSE` (solo URLs) |
| `generic` | cualquier otro archivo: comentarios `#` y `//`, cadenas, números, URLs, rutas y delimitadores |

La barra informativa muestra el lenguaje activo junto a la extensión, por ejemplo `[PL/perl]` o `[CONF/ini]`.

Comandos útiles:

```text
F5 → syntax              ver el lenguaje actual
F5 → syntax list         listar los lenguajes
F5 → syntax python       forzar Python en este archivo
F5 → syntax auto         volver a la detección automática
F5 → syntax off          desactivar el resaltado (on para reactivarlo)
```

El perfil `ini` cubre los archivos de configuración propios, como el `jgmenu.conf`: secciones `[section.web]`, claves `Nombre = valor`, directivas `@sep1`, marcadores `{HOME}`, URLs, rutas, `|` y `;`. Un `#` o `;` solo inicia un comentario al principio de la línea, de modo que `https://sitio/#ancla` o `#ff0000` dentro de un valor no se confunden con comentarios.

### 66.3. Colores y temas

El motor trabaja con clases de color (`comment`, `string`, `keyword`…) y un tema las traduce a colores de terminal. Cambiar los colores nunca exige tocar el analizador.

Temas incluidos:

| Tema | Uso |
|---|---|
| `default` | Fondos oscuros. |
| `light` | Fondos claros. |
| `mono` | Sin colores: solo negrita, tenue y subrayado. |

```text
F5 → theme            ver el tema actual y los disponibles
F5 → theme light      cambiar de tema
```

Profundidad de color:

- Con **256 colores** se usan los colores extendidos (por ejemplo el naranja de los números).
- Con **16 u 8 colores** cada color se sustituye por el color ANSI más cercano, de modo que el resultado respeta la paleta de la terminal.
- `syntax_colors = 16` fuerza el modo de 16 colores aunque la terminal admita más.
- Se usa el fondo predeterminado de la terminal; el editor nunca pinta un fondo propio salvo para la línea actual, los errores y la pareja resaltada.

Esquema predeterminado:

| Clase | Color |
|---|---|
| `comment` | verde |
| `string` | amarillo |
| `number` | naranja (256 colores) o magenta |
| `keyword` | magenta, en negrita |
| `operator` | cian |
| `separator` | gris claro |
| `url` | azul, subrayado |
| `path` | cian verdoso |
| `section` | cian intenso, negrita |
| `variable` | blanco |
| `function` / `funcdef` | azul |
| `type` | verde brillante |
| `key` | cian |
| `error`, `bracket_error` | blanco sobre rojo |
| `unterminated` | rojo, subrayado |

Para cambiar una clase se añade una línea `syntax_color.CLASE = ESTILO` a la configuración. El estilo se escribe como:

```text
FG256/FG16  on  BG256/BG16  bold dim ul italic rev
```

Cada color es un número 0-255 o un nombre (`black red green yellow blue magenta cyan white gray` y las variantes brillantes `bred bgreen byellow bblue bmagenta bcyan bwhite`). `FG256` se usa con 256 colores y `FG16` con 16 u 8; si falta `FG16` se calcula solo.

```ini
syntax_color.comment = 244 italic         # comentarios en gris
syntax_color.string  = 215/yellow         # naranja con respaldo amarillo
syntax_color.error   = 231/15 on 160/1    # blanco sobre rojo
syntax_color.cursorline = on 238/0        # fondo de la línea actual
syntax_color.match   = 231/15 on 22/2 bold   # pareja resaltada
```

Clases disponibles: `comment todo string escape number boolean constant keyword builtin type function funcdef variable key operator separator regex url path section meta attribute tag heading bold italic code link quote error unterminated bracket_error match cursorline diff_add diff_del trailing` y, para las parejas, `bd0`…`bd5` (por nivel), `bp0`…`bp5` (paréntesis), `bs0`…`bs5` (corchetes) y `bc0`…`bc5` (llaves).

### 66.4. Parejas coloreadas y anidamiento

Cada nivel de anidamiento tiene un color distinto, y el color es **consistente**: el mismo nivel siempre se ve igual en todo el archivo. Los colores se reutilizan cada seis niveles.

```text
{                          nivel 0
    [section.web]
    opciones = {           nivel 1
        nombre: "Claude",
        configuracion: {   nivel 2
            activa: true
        }
    }
}
```

Dos modos (`F5` → `brackets` los alterna, o `bracket_colors` en la configuración):

| Modo | Efecto |
|---|---|
| `depth` (predeterminado) | El color depende solo del nivel; `( ) [ ] { }` comparten la misma paleta. |
| `type` | Cada tipo tiene su propia paleta: paréntesis cálidos, corchetes fríos, llaves violetas. El nivel se cuenta por tipo. |

El analizador conoce los **estados** de cada lenguaje: los delimitadores dentro de `"…"`, `'…'`, comentarios, expresiones regulares y heredocs no se cuentan. La profundidad y los estados se arrastran entre líneas, de modo que los bloques de varias líneas se colorean bien.

Marcas de error:

- Un delimitador de cierre sin apertura, o que no coincide con el último abierto, se muestra en `bracket_error`.
- Una cadena de una sola línea que no se cierra se pinta en `unterminated` hasta el final de la línea (los archivos de configuración son más tolerantes: una comilla sin pareja se deja como texto).
- En JSON se marcan como `error` las palabras sueltas y los caracteres inválidos.

Un delimitador sin cierre al final del archivo no se marca (sería molesto mientras se escribe un bloque).

### 66.5. Pareja bajo el cursor

Con el cursor sobre un delimitador (o justo detrás), ese delimitador y su pareja se resaltan en pantalla (clase `match`). `Ctrl+]` (o `F5` → `match`) salta a la pareja. Se ignoran los delimitadores de cadenas y comentarios. La búsqueda se limita a unas 2500 líneas alrededor del cursor.

```text
F5 → matchbrackets off    desactivar el resaltado de la pareja
```

### 66.6. Autocierre de delimitadores

| Al escribir | Resultado |
|---|---|
| `(`, `[`, `{` | Inserta también el cierre y deja el cursor en medio. Solo si lo que sigue es fin de línea, espacio o un cierre. |
| `)`, `]`, `}` | Si el siguiente carácter ya es ese cierre y hay una apertura sin cerrar en la línea, lo salta en vez de duplicarlo. |
| `"`, `'`, `` ` `` | Inserta la pareja salvo después de una letra o número (apóstrofos), antes de una palabra, tras una barra invertida o al cerrar una cadena abierta. |
| `Backspace` entre una pareja vacía | Borra los dos caracteres. |
| `Enter` entre `{}`, `()` o `[]` | Abre un bloque: sangría en la línea del medio y el cierre en su propia línea. |

No se autocierra dentro de comentarios, ni cuando hay una selección activa. Cada perfil decide qué delimitadores se cierran solos (en Markdown y texto plano no se autocierran las comillas).

```text
F5 → autopair off      desactivar el autocierre (on para reactivarlo)
```

### 66.7. Línea actual e indentación

- **Línea actual:** la fila del cursor se resalta con un fondo discreto (clase `cursorline`) y el número de línea pasa a negrita. `F5` → `cursorline off` lo desactiva.
- **Palabra bajo el cursor:** las demás apariciones de la palabra o variable sobre la que está el cursor se subrayan en las líneas visibles (por ejemplo todas las `$contador`; `$contador2` no cuenta). Se ignoran las palabras de menos de 2 caracteres y los números. `F5` → `wordhl off` o `word_highlight = no` lo desactiva.
- **Espacios finales:** con `F5` → `trailing on` (o `trailing_ws = yes`) los espacios y tabuladores al final de la línea se marcan con un fondo rojo tenue (clase `trailing`). La línea del cursor no se marca para no parpadear mientras se escribe. Está desactivado por defecto.
- **Selección:** el texto seleccionado conserva los colores de sintaxis (se añade vídeo inverso).
- **Niveles de indentación:** se muestran con las guías de colores de la sección 19, que ya tenían un color por nivel y destacan la guía del bloque actual. En la línea actual conservan su color sobre el fondo resaltado.

### 66.8. Contexto de cada elemento

El analizador no se basa en una sola expresión regular: sabe en qué contexto está cada carácter. Algunos ejemplos:

- En Perl, `/` es una expresión regular tras `=~`, `(`, `,` o `split`, y una división tras una variable o un número; también se reconocen `m//`, `s///`, `tr///`, `qr//`, `q//`, `qq//`, `qw//` con cualquier delimitador, heredocs (`<<"EOF"`, `<<~EOF`), POD y `__END__`.
- En Bash se reconocen heredocs, `$var`, `${var}`, `$(…)`, comentarios solo al principio de palabra, opciones `--flag` y las ramas de `case` (`-h|--help)`).
- En Perl, `qw( ... )`, `q( )`, `qq( )` y `qr( )` con delimitadores de pareja pueden ocupar **varias líneas**.
- En Markdown, los bloques de código con lenguaje se colorean con el perfil de ese lenguaje y, al cerrar el bloque, se reinicia la cuenta de delimitadores.
- En C, C++, Java, Go y Rust: preprocesador y `#include <...>`, anotaciones `@Algo`, atributos `#[derive(...)]`, macros `println!`, vidas `'a`, cadenas crudas de Go entre comillas invertidas, bloques de texto `"""` de Java y comentarios de bloque.
- En SQL, palabras reservadas sin distinguir mayúsculas, identificadores entre comillas, `''` dentro de cadenas y comentarios `--`.
- En Makefile, objetivos, asignaciones, directivas y `$(VAR)`/`$@`; en Dockerfile, instrucciones, `--opciones` y `$VAR`.
- En Python, las cadenas triples y las f-strings (`{expr}` se marca como variable) y los decoradores.
- En JavaScript, expresiones regulares, plantillas con `${…}`, comentarios de bloque y claves de objetos.
- En JSON, las claves y los valores se colorean distinto.
- En YAML, bloques `|` y `>`, anclas, etiquetas y colecciones `[ ]`/`{ }`.
- En HTML, etiquetas, atributos, entidades, comentarios, y el contenido de `<script>` y `<style>` se colorea como JavaScript y CSS.
- En Markdown, encabezados, listas, citas, `código`, **negrita**, *cursiva*, enlaces y bloques de código.

### 66.9. Rendimiento y arquitectura

El editor llama al motor una vez por pantalla y solo pide los tramos de las líneas visibles.

- **Caché incremental por línea:** cada línea guarda su texto, el estado con el que empezó y sus tramos. Al editar solo se recalcula desde la primera línea cambiada y el proceso se detiene en cuanto el estado final coincide con el que ya estaba guardado. Escribir en una línea no recalcula el resto del documento.
- **Caché global** por (estado, texto): las líneas desplazadas por una inserción o un borrado no se vuelven a analizar.
- **Comentarios y cadenas multilínea:** el estado (cadena abierta, comentario de bloque, heredoc, bloque de código, pila de delimitadores) pasa de una línea a la siguiente.
- **Archivos muy grandes:** si se salta muy lejos (por ejemplo `Ctrl+E` en un archivo de decenas de miles de líneas), el motor no recorre todo el archivo: analiza solo una ventana alrededor de la zona visible con el estado inicial supuesto (`syntax_scan_budget`, 6000 líneas por defecto). Al desplazarse línea a línea el estado es siempre exacto.
- **Líneas enormes:** las líneas de más de `syntax_max_line` caracteres (6000 por defecto) no se colorean.
- Sin dependencias nuevas: solo `Curses`, que el editor ya usa.

Medidas orientativas (Perl 5.38, una sola pasada completa): `edit.pl` con 4 000 líneas se analiza entero en menos de un segundo, y un archivo de 36 000 líneas se abre al final en unos 0,6 s. En el uso normal solo se recalculan las líneas que cambian.

Paquetes del motor (todos en `edit.pl`, antes del código del editor):

| Paquete | Responsabilidad |
|---|---|
| `Syn::Theme` | Asignación de colores: clases → estilo, 16/256 colores, temas y ajustes del usuario. |
| `Syn::Lexer` | Análisis léxico por línea, reconocimiento de tokens, estados y detección de delimitadores. |
| `Syn::Lang` | Perfiles de lenguaje y detección por extensión, nombre o `#!`. |
| `Syn::Doc` | Estado del documento y caché incremental. |
| `Syn::Render` | Renderizado con Curses (pares de color y atributos) y ANSI (`--highlight`). |
| `Syn` | Fachada: opciones, pareja bajo el cursor, contexto para el autocierre. |

### 66.10. Añadir un lenguaje

Un perfil es una tabla de datos. Cada archivo `*.pl` del directorio `syntax_dir` debe terminar devolviendo un perfil (con `return`):

```perl
# ~/.config/perl-editor/syntax/registro.pl
return {
    name    => 'registro',
    title   => 'Registro',
    exts    => ['log2'],              # también: names => ['miarchivo'], shebang => qr/^#!.*mi-lenguaje/
    comment => ['#', ''],             # usado por la acción de comentar (Ctrl+/)
    pairs   => '()[]{}"',             # delimitadores que se autocierran
    states  => {
        root => [
            [qr/\s+/, ''],
            [qr/\b(?:ERROR|FATAL)\b/, 'error'],
            [qr/\bWARN(?:ING)?\b/,    'todo'],
            [qr/\b\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}\b/, 'number'],
            [qr{https?://\S+},        'url'],
            [qr/\S+/,                 ''],
        ],
    },
};
```

Reglas del analizador:

- Cada regla es `[ regex, clase, acción, guarda ]` y se prueban en orden en la posición actual (la expresión se ancla sola con `\G`). Si ninguna coincide se avanza un carácter. La clase `''` es el color normal de la terminal.
- `clase` puede ser un nombre, una lista (una clase por grupo de captura), `'#bracket'` (delimitador con color por nivel y control de errores) o una función que consume texto y devuelve `[clase, longitud, …]`.
- `acción`: `#push:ESTADO`, `#pop`, `#set:ESTADO` o `#pushnext:ESTADO` (entra en el estado al terminar la línea, útil para heredocs y bloques).
- `guarda`: función opcional que decide si la regla vale (por ejemplo, «solo al principio de la línea»).
- Un estado puede ser una lista de reglas, un texto delimitado (`kind => 'string'`, con `term`, `escape`, `class`, `split` y `single`) o líneas completas (`kind => 'lines'`, con `ends`).

Para asociar extensiones o nombres sin crear un perfil nuevo:

```ini
syntax_assoc = ini: .conf, .cfg, jgmenu.conf
syntax_assoc = bash: .zz, mi-script
```

### 66.11. Comprobar los colores sin abrir el editor

```bash
./edit.pl --highlight archivo.pl | less -R
./edit.pl --syntax json --highlight datos.txt
./edit.pl --list-syntax
```

`--highlight` imprime el archivo con códigos de color ANSI y termina. Usa 256 colores si `TERM` contiene `256` o `COLORTERM` está definido, y 16 colores en caso contrario.

### 66.12. Limitaciones del resaltado

- Es un analizador **léxico** con heurísticas, no un parser completo. En casos raros de Perl (una `/` ambigua, una cita con delimitadores poco comunes) puede equivocarse.
- En Perl, solo `q`, `qq`, `qw` y `qr` con delimitadores de pareja `( [ { <` pueden ocupar varias líneas; `m`, `s`, `tr` y `y` multilínea no se reconocen.
- Los lenguajes añadidos en la versión 2 (C, C++, Java, Go, Rust, SQL, Makefile, Dockerfile) son léxicos y sencillos: no distinguen el contexto de tipos genéricos ni cadenas crudas de C++ o Rust.
- Los bloques `scss` y `less` se tratan como CSS; las anidaciones muy profundas pueden colorearse de forma aproximada.
- En archivos enormes, tras un salto lejano el estado inicial de la ventana es una suposición.
- Los delimitadores abiertos sin cerrar al final del archivo no se marcan como error.

### 66.13. Solución de problemas

| Síntoma | Solución |
|---|---|
| Todo el texto sigue en blanco | Comprobar `F5` → `syntax` (¿está `off`?) y que `syntax = no` no esté en la configuración. Comprobar `echo $TERM`; con `TERM=xterm` solo hay 8 colores: usar `xterm-256color`. |
| Los colores se ven mal sobre un fondo claro | `F5` → `theme light`, o `syntax_theme = light`. |
| El archivo no se reconoce | `F5` → `syntax LENGUAJE`, o `syntax_assoc = LENGUAJE: .ext`. |
| Quiero menos colores | `F5` → `theme mono`. |
| Un color concreto no me gusta | `syntax_color.CLASE = ESTILO` en la configuración. |
| Al escribir se cierran delimitadores que no quiero | `F5` → `autopair off`, o `auto_pair = no`. |
| La línea actual molesta | `F5` → `cursorline off`, o `cursor_line = no`. |
| La palabra subrayada me molesta | `F5` → `wordhl off`, o `word_highlight = no`. |
| Quiero ver los espacios sobrantes al final de línea | `F5` → `trailing on`, o `trailing_ws = yes`. |
| Un archivo grande tarda al saltar al final | Bajar `syntax_scan_budget` o desactivar con `F5` → `syntax off`. |

---

## 67. Exportar a otros formatos

El comando `export FORMATO [RUTA] [opciones]` (`exportar`) guarda el documento con los colores del resaltado en otro formato. Todo está escrito en Perl dentro de `edit.pl` (paquete `Syn::Export`): **no usa programas externos** ni módulos que no vengan con Perl.

```text
F5 → export pdf                       informe.pl → informe.pdf (junto al original)
F5 → export html ~/web/codigo.html -n con números de línea
F5 → export pdf oscuro                PDF con fondo oscuro
F5 → export md fragmento.md           (con una selección activa: solo el fragmento)
F5 → formats                          lista de formatos
```

### 67.1. Formatos

| Formato | Extensión | Contenido |
|---|---|---|
| `txt` | `.txt` | Texto plano UTF-8, con números de línea si se pide. |
| `html` | `.html` | Página autónoma con colores por clase CSS y fondo según el tema. |
| `md` | `.md` | Título y bloque de código con la etiqueta del lenguaje; si el archivo ya es Markdown se copia tal cual. |
| `rtf` | `.rtf` | Documento para Word o LibreOffice, con fuente de ancho fijo y colores sobre papel blanco. |
| `ansi` | `.ans` | Texto con colores ANSI para `cat` o `less -R`. |
| `json` | `.json` | Objeto con `file`, `language`, `line_count` y `lines`. |
| `pdf` | `.pdf` | A4, Courier de 9 pt, unas 95 columnas, colores, cabecera con el nombre y pie `Página X de N`. |

### 67.2. Opciones

| Opción | Efecto |
|---|---|
| `-n`, `numeros` | Números de línea. |
| `claro` | Paleta para papel blanco (predeterminada). |
| `oscuro` | Paleta del tema oscuro con fondo oscuro (HTML y PDF). |
| `mono` | Sin colores. |

El tema predeterminado de las exportaciones se cambia con `export_theme = claro | oscuro | mono` en la configuración.

### 67.3. Ruta y seguridad

- Sin ruta, el archivo se crea junto al original con la extensión del formato; si ya tiene esa extensión se añade `.export` (`notas.export.md`). Un documento sin nombre se exporta como `sin-titulo.ext`. Se admite `~`.
- Con una selección activa se exportan las líneas seleccionadas; sin selección, todo el documento. El mensaje final lo indica (`solo seleccion`).
- Si el destino existe, pregunta antes de sobrescribir. No exporta sobre el archivo abierto, ni sobre un directorio o enlace simbólico. Escribe en un archivo temporal y lo renombra.
- La exportación no cambia el documento ni su estado de guardado, y funciona en modo solo lectura.

### 67.4. Limitaciones del PDF

- Fuentes estándar de PDF sin incrustar (Courier y sus variantes en negrita y cursiva).
- Solo se imprimen los caracteres de Windows-1252 (acentos, ñ, ¿, ¡, €); los demás salen como `?`.
- Sin compresión: los archivos pesan más, pero son válidos y el texto es buscable.
- Exporta el código fuente con colores; no interpreta Markdown ni HTML.

### 67.5. Libro de comandos

El archivo **`LIBRO_DE_COMANDOS_F5.md`** reúne todos los comandos de la paleta con su sintaxis, efecto, peligros y recomendaciones.

---

## 68. Idioma de la interfaz

El editor es **multilingüe**: puede mostrar sus mensajes, preguntas, ayuda y panel de archivos en varios idiomas, y recuerda el idioma elegido entre sesiones.

### 68.1. Idiomas disponibles

| Código | Idioma |
|---|---|
| `es` | Español (predeterminado) |
| `en` | English |
| `pt` | Português |
| `auto` | El idioma del sistema (`LC_ALL`, `LC_MESSAGES` o `LANG`); si no hay paquete para él, inglés |

Se pueden añadir más idiomas con **paquetes de idioma** (sección 68.6).

### 68.2. Cambiar el idioma

Con `F5` se escribe:

| Comando | Efecto |
|---|---|
| `language` (`idioma`) | Abre una lista; se elige con las flechas y `Enter` (`Esc` cancela; también sirven los números `1`-`9`). |
| `language en` | Cambia directamente (acepta el código o el nombre: `english`, `español`, `português`). |
| `language auto` | Sigue el idioma del sistema. |
| `language list` | Lista los idiomas disponibles. |
| `language status` | Muestra el idioma actual y los disponibles. |
| `language reload` | Vuelve a leer los paquetes de idioma de la carpeta `lang`. |
| `language template CÓDIGO [Nombre]` | Crea la plantilla de un idioma nuevo (68.6). |
| `language reset` | Igual que `reset` (68.5). |

El cambio es **inmediato** (barra de estado, preguntas, ayuda `F1` y panel) y se **guarda** automáticamente.

Qué se traduce: la barra de ayuda inferior, los mensajes de estado, las preguntas de la paleta y de las confirmaciones, la pantalla de ayuda y los textos del panel de archivos.

Qué no se traduce:

- Los nombres de los comandos de `F5` (se mantienen en inglés y español) ni las claves de la configuración.
- Los textos de los archivos que se editan.
- Los mensajes de error que genera el sistema operativo (por ejemplo `Permission denied`).
- Los mensajes de uso que aparecen al arrancar con una opción incorrecta.

Las respuestas de confirmación valen en cualquier idioma: `s`, `si`, `y`, `yes`, `sim` (y `n`/`no` para negar). En «Reemplazar» las letras equivalentes son `t`/`a` (todas/*all*) y `s`/`o` (solo la siguiente/*only*).

### 68.3. Dónde se guarda y qué prioridad tiene

La preferencia se guarda en un archivo propio, **`prefs`**, junto al archivo de configuración:

```text
~/.config/perl-editor/prefs        (o $XDG_CONFIG_HOME/perl-editor/prefs)
```

Contenido (lo escribe el editor; no hace falta tocarlo):

```ini
# Preferencias de edit.pl (las cambia el propio editor; "reset" las borra)
language = en
```

Se usa un archivo aparte para que el editor **no reescriba nunca su archivo de configuración**, que sigue siendo solo suyo y con sus comentarios.

El idioma al arrancar se decide en este orden (gana el primero que exista):

1. `--lang CÓDIGO` en la línea de comandos (solo esa sesión; **no se guarda**).
2. La preferencia guardada en `prefs` (la que se cambia con `language`).
3. `language = ...` en el archivo de configuración.
4. Español.

La escritura es atómica (archivo temporal y renombrado). Si no se puede escribir (por ejemplo, carpeta de solo lectura), el cambio vale para la sesión y el mensaje lo dice: `Idioma cambiado a English (solo esta sesion: ...)`.

### 68.4. Configuración y opciones

En el archivo de configuración:

```ini
language = en                      # es | en | pt | auto | código de un paquete propio
lang_dir = ~/mis-idiomas           # carpeta extra con paquetes *.lang
```

En la línea de comandos:

```bash
./edit.pl --lang pt archivo.txt    # solo esta sesión
```

### 68.5. Restablecer (`reset`)

`reset` (o `restablecer`, o `language reset`) devuelve **solo las preferencias que guarda el editor** a sus valores predeterminados. Hoy esa preferencia es el idioma.

- Pide confirmación, con el texto: *se borrarán solo las preferencias guardadas por el editor; la configuración y lo demás no se tocan*.
- Quita únicamente las claves gestionadas del archivo `prefs`. Si no queda nada más, borra el archivo.
- El idioma vuelve al valor que tendría sin preferencia guardada: el de `language = ...` de la configuración, o el español si no hay.
- **No toca**: el archivo de configuración, los temas, los interruptores de `F5` (autocierre, línea actual, etc.), las sesiones, las copias de recuperación ni los paquetes de idioma.
- Si no hay nada guardado, lo dice (`No hay preferencias guardadas que restablecer`) y no hace nada.

### 68.6. Añadir un idioma (paquetes `.lang`)

1. Con `F5` → `language template fr Français` se crea `~/.config/perl-editor/lang/fr.lang` con **todos los textos del editor** (en español) y, como punto de partida, su traducción al inglés.
2. Se edita el archivo: a la derecha del separador `¦` se escribe la traducción.
3. Con `F5` → `language reload` se carga, y con `language fr` se elige. Al arrancar, el editor lee solos los `.lang` de esa carpeta (y de `lang_dir`).

Formato del archivo (codificación UTF-8):

```text
code: fr
name: Français

Guardado en {} ¦ Enregistré dans {}
Deshecho ¦ Annulé
Linea {#}: ¿reemplazar? (s/n/todas/q): ¦ Ligne {#} : remplacer ? (o/n/tous/q) :
```

- A la izquierda va el texto **en español, tal cual está en el editor**; a la derecha, la traducción.
- `{}` representa un dato variable (un nombre de archivo, un número...). `{#}` solo coincide con números. En la traducción se puede cambiar el orden con `{1}`, `{2}`...
- Las líneas que empiezan por `#` son comentarios.
- Lo que no se traduzca se muestra en **inglés** y, si tampoco existe, en español. Así un paquete incompleto sigue siendo utilizable.
- Si dos archivos definen el mismo código, el último cargado sustituye a los textos anteriores.
- Las preguntas de sí/no aceptan `s`, `y`, `sim`, `oui`, `o` y `ja`; el resto de respuestas del editor usa las letras indicadas en el propio texto.

### 68.7. Cómo funciona (para quien quiera ampliarlo)

El editor está escrito en español. Cada texto visible se traduce **al mostrarlo**, en `I18n::t()`: se busca el texto español en el paquete del idioma activo (primero por coincidencia exacta y después por plantilla). Los idiomas incluidos viven dentro de `edit.pl`, en un bloque de datos con tres columnas (`es ¦ en ¦ pt`) justo después del paquete `I18n`. Para traducir un texto nuevo del editor basta con añadir una línea a ese bloque.

Los trozos variables que son a su vez textos conocidos (por ejemplo `todo el documento` dentro de un mensaje) se traducen también.

### 68.8. Limitaciones

- Los nombres de comando de `F5` no cambian de idioma (se aceptan en inglés y en español).
- Los mensajes compuestos con partes que no están en el diccionario se muestran con esas partes en español.
- Las ayudas largas de los archivos de documentación (`README.md`, `LIBRO_DE_COMANDOS_F5.md`) están en español.
- El panel de archivos se reconstruye al cambiar de idioma; si hay una búsqueda en curso, se pierde.

### 68.9. Solución de problemas

| Síntoma | Qué hacer |
|---|---|
| El idioma vuelve al español al reiniciar | Comprobar que se puede escribir en `~/.config/perl-editor/` (el mensaje decía `solo esta sesion`) y que no hay `--lang` en el lanzador. |
| Quiero el idioma del sistema | `language auto`. |
| Un texto sigue en español | Falta en el diccionario: se añade al bloque de datos o a un `.lang`. |
| Mi paquete no aparece | Revisar que el archivo termine en `.lang`, que tenga `code:` y que esté en `lang/` o en `lang_dir`; luego `language reload`. |
| Quiero borrar lo guardado | `reset`. |

[![Ko-fi](https://img.shields.io/badge/Ko--fi-Apoya%20el%20proyecto-F16061?style=for-the-badge&logo=ko-fi&logoColor=white)](https://ko-fi.com/0era0)
