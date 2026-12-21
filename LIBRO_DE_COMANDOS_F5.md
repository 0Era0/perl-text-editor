# Libro de comandos de F5

Referencia completa de los comandos de la paleta de `edit.pl`: qué hace cada uno, qué efecto tiene, qué peligros puede traer y cómo usarlo para que funcione de forma óptima.

---

## Índice

1. [Cómo funciona la paleta de comandos](#1-cómo-funciona-la-paleta-de-comandos)
2. [Conceptos que se repiten](#2-conceptos-que-se-repiten)
3. [Tabla general de comandos](#3-tabla-general-de-comandos)
4. [Archivo y pestañas](#4-archivo-y-pestañas)
5. [Navegación](#5-navegación)
6. [Información y ayuda](#6-información-y-ayuda)
7. [Edición de líneas y texto](#7-edición-de-líneas-y-texto)
8. [Plegado y marcadores](#8-plegado-y-marcadores)
9. [Vista, pantalla e idioma](#9-vista-pantalla-e-idioma)
10. [Resaltado de sintaxis](#10-resaltado-de-sintaxis)
11. [Portapapeles](#11-portapapeles)
12. [Exportar a otros formatos (incluido PDF)](#12-exportar-a-otros-formatos-incluido-pdf)
13. [Recetas y combinaciones útiles](#13-recetas-y-combinaciones-útiles)
14. [Errores y mensajes frecuentes](#14-errores-y-mensajes-frecuentes)

---

## 1. Cómo funciona la paleta de comandos

Se abre con **`F5`**. En la barra inferior aparece:

```text
Comando (save, undo, redo, goto, theme, pantalla):
```

Esa línea es solo una pista corta (y se muestra en el idioma elegido con `language`). Se puede escribir **cualquiera** de los comandos de este libro (la lista completa está en la tabla de la sección 3, y con `help` o `comandos` se abre la ayuda con todos).

Reglas generales:

- Se escribe el comando y se pulsa `Enter`. `Esc` (o `Enter` sin escribir nada) cancela sin mostrar ningún mensaje.
- Las mayúsculas no importan (`SAVE` = `save`), pero **las rutas sí respetan mayúsculas** (`tab ~/Notas.txt`).
- Los espacios al principio y al final se ignoran.
- Cada comando tiene un nombre en inglés y uno en español; los dos hacen lo mismo.
- Si el comando no existe aparece `Comando no reconocido (escriba help para ver la lista)`.
- Los mensajes de resultado se muestran en la barra inferior con su tipo: `OK`, `INFO` o `ERROR`. El comando `messages` repite los últimos.

### Modo solo lectura

Con `readonly` activo, los comandos que **modifican el texto o el archivo** se bloquean con el mensaje `Solo lectura: comando 'X' bloqueado`. Los comandos de consulta, navegación, vista y exportación siguen funcionando. Los comandos bloqueados son:

`save`, `save-as`, `undo`, `redo`, `trim`, `comment`, `sort`, `sort-r`, `sort-n`, `sort-u`, `upper`, `lower`, `title`, `reload`, `insert`, `dup`, `join`, `reverse`, `dedupe`, `unique`, `delblank`, `squeeze`, `detab`, `entab`, `fmt`, `date`, `time`, `datetime` (y sus nombres en español).

---

## 2. Conceptos que se repiten

**Alcance «selección o todo el documento».** Los comandos `reverse`, `dedupe`, `unique`, `delblank`, `squeeze`, `sort-r`, `sort-n`, `sort-u`, `detab` y `entab` trabajan sobre las **líneas seleccionadas** (marca con `F8` y mueve el cursor) y, **si no hay selección, sobre TODO el documento**. El mensaje final indica cuál de los dos casos fue (`seleccion` o `todo el documento`). Si no quiere tocar todo el archivo, seleccione primero.

**Deshacer.** Los comandos que cambian el texto guardan antes una copia completa del documento, de modo que `Ctrl+Z` (o `undo`) los revierte. El historial guarda como máximo **200 pasos o 32 MB** por pestaña; en archivos enormes se agota antes. **Deshacer no revierte lo escrito en disco** (guardar, exportar, guardar como).

**Sin cambios.** Si un comando no cambia nada, lo dice (`Sin cambios`) y **no** añade un paso inútil al historial.

**Selección de líneas completas.** Cuando hay una selección, estos comandos usan las líneas completas desde la primera hasta la última tocadas por la selección, aunque la selección empiece o termine a mitad de línea.

**Comandos con argumento.** Si falta el argumento, la mayoría lo pregunta (`save-as`, `insert`, `goto`, `def`); `tab` sin ruta cambia de pestaña.

---

## 3. Tabla general de comandos

| Comando | Alias en español | Qué hace |
|---|---|---|
| `save` | `guardar` | Guarda el archivo |
| `save-as RUTA` | `guardar-como` | Guarda con otro nombre |
| `undo` | `deshacer` | Deshace el último cambio |
| `redo` | `rehacer` | Rehace lo deshecho |
| `goto [N]` | `ir [N]` | Va a la línea N |
| `top` | `inicio` | Va al principio del documento |
| `bottom` | `fin` | Va al final del documento |
| `tab [RUTA]` | — | Abre un archivo en otra pestaña (sin ruta, pasa a la siguiente) |
| `next` | `siguiente` | Pasa a la siguiente pestaña |
| `files` | `archivos`, `panel` | Abre el panel de archivos |
| `recientes` | — | Muestra los archivos abiertos recientemente |
| `reload` | `recargar` | Vuelve a leer el archivo desde disco |
| `insert RUTA` | `insertar` | Inserta el contenido de un archivo en el cursor |
| `info` | — | Ruta, tamaño, permisos y estado del archivo |
| `stats` | `estadisticas` | Líneas, palabras y caracteres |
| `pantalla` | `screen` | Modo de pantalla y locale |
| `messages` | `mensajes` | Últimos mensajes de estado |
| `help` | `ayuda`, `commands`, `comandos` | Abre la ayuda |
| `fold` | `plegar` | Pliega o despliega el bloque actual |
| `unfold` | `desplegar` | Despliega todos los bloques |
| `fold-top` | `plegar-nivel-1` | Pliega los bloques principales |
| `fold-all` | `plegar-todo` | Pliega todos los bloques |
| `mark` | `marcar` | Pone o quita un marcador en la línea |
| `next-mark` | `siguiente-marca` | Salta al siguiente marcador |
| `def` | `definicion` | Salta a la definición de una función o clase |
| `match` | `pareja` | Salta al delimitador pareja |
| `comment` | `comentar` | Comenta o descomenta |
| `trim` | `quitar-espacios` | Quita espacios finales de todas las líneas |
| `upper` | `mayusculas` | Línea actual en mayúsculas |
| `lower` | `minusculas` | Línea actual en minúsculas |
| `title` | `capitalizar` | Línea o selección en formato Título |
| `sort` | `ordenar` | Ordena la selección A-Z |
| `sort-r` | `ordenar-inverso` | Ordena Z-A |
| `sort-n` | `ordenar-numerico` | Ordena por el primer número de cada línea |
| `sort-u` | `ordenar-unico` | Ordena A-Z y quita duplicadas |
| `reverse` | `invertir` | Invierte el orden de las líneas |
| `dedupe` | `sin-repetidas` | Quita líneas repetidas consecutivas |
| `unique` | `unicas` | Quita todas las líneas repetidas (deja la primera) |
| `delblank` | `quitar-vacias` | Quita las líneas vacías |
| `squeeze` | `compactar` | Reduce varias líneas vacías a una |
| `dup` | `duplicar` | Duplica la línea o la selección |
| `join` | `unir` | Une líneas en una sola |
| `fmt [N]` | `reformatear` | Reajusta un párrafo a N columnas |
| `detab` | `expandir-tabs` | Tabuladores a espacios |
| `entab` | `tabular` | Espacios iniciales a tabuladores |
| `date` | `fecha` | Inserta la fecha |
| `time` | `hora` | Inserta la hora |
| `datetime` | `fecha-hora` | Inserta fecha y hora |
| `numbers [on\|off]` | `numeros` | Muestra u oculta los números de línea |
| `tabwidth N` | `ancho-tab` | Ancho del tabulador (1-16) |
| `language [X]` | `idioma`, `lang` | Cambia el idioma de la interfaz (se guarda) |
| `reset` | `restablecer` | Borra las preferencias guardadas (idioma) |
| `wrap` | `soft-wrap` | Alterna el ajuste de línea visual |
| `guides [on\|off\|auto]` | `guias` | Guías de sangría de este archivo |
| `readonly` | `solo lectura` | Alterna el modo solo lectura |
| `syntax [X]` | `sintaxis` | Lenguaje del resaltado |
| `theme [X]` | `tema` | Tema de colores |
| `brackets [depth\|type]` | `parejas` | Colores de parejas por nivel o por tipo |
| `cursorline [on\|off]` | `linea-actual` | Resalta la línea actual |
| `autopair [on\|off]` | `autocierre` | Autocierre de delimitadores |
| `wordhl [on\|off]` | `palabra` | Subraya la palabra bajo el cursor |
| `trailing [on\|off]` | `espacios` | Marca espacios finales |
| `matchbrackets [on\|off]` | `resaltar-pareja` | Resalta la pareja bajo el cursor |
| `system-paste` | `pegar-sistema` | Importa el portapapeles del sistema |
| `copy-all` | `copiar-todo` | Copia todo el documento |
| `export FORMATO [RUTA]` | `exportar` | Exporta a otro formato |
| `formats` | `formatos` | Lista los formatos de exportación |

---

## 4. Archivo y pestañas

### `save` · `guardar`

- **Sintaxis:** `save`
- **Para qué sirve:** guardar el documento en disco. Equivale a `Ctrl+S`.
- **Efecto:** escribe el texto en UTF-8 en un archivo temporal del mismo directorio y lo renombra sobre el original, de modo que nunca queda un archivo a medio escribir. Conserva propietario y permisos del archivo existente (un script ejecutable sigue siéndolo). Después marca el documento como sin cambios y borra su copia de recuperación. Si el documento no tiene nombre, pregunta uno.
- **Deshacer:** no. Lo guardado en disco no se revierte con `Ctrl+Z`.
- **Peligros:**
  - Al guardar un documento **sin nombre**, el nombre que se escribe **sobreescribe un archivo existente sin preguntar**.
  - No guarda sobre un enlace simbólico (lo rechaza, por seguridad).
  - Los saltos de línea `\r\n` se leen como `\n` y se guardan como `\n`: un archivo de Windows queda convertido a Unix.
- **Recomendaciones:** para documentos sin nombre use **`save-as`**, que pregunta antes de sobrescribir. Guarde con frecuencia; el editor mantiene una copia de recuperación, pero no sustituye a guardar.

### `save-as RUTA` · `guardar-como`

- **Sintaxis:** `save-as ~/notas/nuevo.txt` (sin ruta, la pregunta).
- **Para qué sirve:** guardar con otro nombre o en otra carpeta; el documento pasa a llamarse así.
- **Efecto:** expande `~`; si la ruta ya existe y es otro archivo, pide confirmación (`s/N`); después guarda como `save`. La barra y el lenguaje del resaltado se actualizan al nuevo nombre.
- **Deshacer:** no.
- **Peligros:** si responde `s` a la pregunta, el archivo existente se reemplaza. Falla con `Error al crear temporal` si el directorio no existe o no tiene permiso de escritura.
- **Recomendaciones:** use rutas completas o con `~`; el archivo original no se modifica, así que es una forma segura de hacer una copia de trabajo antes de un cambio grande.

### `undo` · `deshacer` y `redo` · `rehacer`

- **Para qué sirve:** retroceder o avanzar por el historial de cambios (`Ctrl+Z` / `Ctrl+Y`).
- **Efecto:** restauran el documento completo y la posición del cursor del paso anterior o siguiente. Cada pestaña tiene su propio historial.
- **Peligros:** al deshacer, el documento queda marcado como modificado aunque coincida con lo guardado. Tras escribir algo nuevo, el historial de «rehacer» se pierde. El historial tiene límite (200 pasos / 32 MB).
- **Recomendaciones:** si hizo muchos cambios pequeños y uno grande, deshaga con calma y vigile el contador `L:` de la barra. Para volver al estado guardado use `reload`.

### `tab RUTA` · `tab`

- **Sintaxis:** `tab ~/proyecto/main.pl`; `tab` solo cambia a la siguiente pestaña.
- **Para qué sirve:** abrir otro archivo sin cerrar el actual.
- **Efecto:** carga el archivo en una **pestaña nueva** (este comando siempre abre una pestaña nueva, aunque `open_in_tabs` esté en `no`). El estado de las demás pestañas se conserva, incluido su historial de deshacer, marcadores y pliegues. Si la ruta **no existe**, abre un documento vacío con ese nombre (se creará al guardar).
- **Peligros:** un error de escritura en la ruta crea un documento nuevo en vez de avisar; compruebe la barra (`TAB:2/2` y el nombre). Abrir archivos muy grandes consume memoria porque se cargan completos.
- **Recomendaciones:** use el panel (`files`) para ver qué hay en la carpeta antes de abrir.

### `next` · `siguiente` · `tab`

- **Para qué sirve:** pasar a la siguiente pestaña (la última vuelve a la primera).
- **Efecto:** guarda el estado de la pestaña actual y restaura el de la siguiente. Si solo hay una pestaña, avisa `No hay otras pestanas`.

### `files` · `archivos` · `panel`

- **Para qué sirve:** abrir el panel lateral de archivos (también con `Ctrl+V` por defecto, configurable con `panel_key`).
- **Efecto:** muestra a la izquierda el árbol de carpetas. Desde él se puede abrir (`Enter`), crear archivo o carpeta (`a` / `A`), renombrar (`m` o `F2`), **borrar** (`x` o `Supr`), buscar por nombre (`/`) o por contenido (`f`), copiar la ruta (`y`) y cambiar el orden o los archivos ocultos. `Esc` o `Tab` devuelven el foco al editor y `Ctrl+V` lo cierra.
- **Peligros:** crear, renombrar y borrar actúan sobre el **disco real**. Borrar pide confirmación y es **permanente** (solo borra archivos, enlaces y carpetas vacías). Esas tres acciones se bloquean en modo solo lectura. El panel se oculta solo si la terminal tiene menos de 70 columnas.
- **Recomendaciones:** si el panel se dibuja mal, pruebe el comando `pantalla` para ver el modo de dibujo. Los detalles completos están en la sección 62 del manual principal.

### `recientes`

- **Para qué sirve:** ver qué archivos abrió últimamente.
- **Efecto:** muestra en la barra los **tres** más recientes (el editor recuerda hasta 20 en su archivo de recientes).
- **Recomendaciones:** copie la ruta que le interese y ábrala con `tab RUTA`.

### `reload` · `recargar`

- **Sintaxis:** `reload`
- **Para qué sirve:** descartar los cambios y volver a leer el archivo desde disco (por ejemplo si otro programa lo modificó).
- **Efecto:** si hay cambios sin guardar, **pide confirmación** (`s/N`). Después guarda el estado actual en el historial de deshacer, carga el archivo del disco y deja el documento como sin cambios.
- **Deshacer:** **sí**. `Ctrl+Z` recupera la versión que tenía antes de recargar.
- **Peligros:** si hace `Ctrl+Z` el documento queda como «modificado». Fallará con `No existe el archivo en disco` si el documento aún no se ha guardado.
- **Recomendaciones:** úselo antes de editar un archivo que otras herramientas generan o modifican (registros, configuraciones).

### `insert RUTA` · `insertar`

- **Sintaxis:** `insert ~/plantillas/cabecera.txt`
- **Para qué sirve:** meter el contenido de otro archivo en la posición del cursor.
- **Efecto:** lee el archivo, lo decodifica como UTF-8, convierte los saltos de línea a `\n`, quita el salto final y lo inserta como si lo hubiera pegado (si hay selección, la reemplaza).
- **Deshacer:** sí.
- **Peligros:** rechaza directorios, archivos sin permiso de lectura, archivos de **más de 10 MB** y archivos **binarios** (con bytes nulos). Los bytes que no sean UTF-8 válido se sustituyen por un carácter de reemplazo. Si hay selección activa, se pierde.
- **Recomendaciones:** coloque el cursor al principio de una línea vacía antes de insertar un bloque.

---

## 5. Navegación

### `goto [N]` · `ir [N]`

- **Sintaxis:** `goto 120`, o `goto` y escribir el número. (Corregido: antes `goto 120` ignoraba el número y volvía a preguntarlo.)
- **Efecto:** mueve el cursor al inicio de la línea N (si N sobrepasa el final, va a la última).
- **Peligros:** ninguno. Con un valor no numérico muestra `Uso: goto N`.
- **Recomendaciones:** útil junto con los mensajes de error de otros programas (`archivo:120`).

### `top` · `inicio` y `bottom` · `fin`

- **Efecto:** `top` va al primer carácter del documento; `bottom` va al final de la última línea.
- **Recomendaciones:** más cómodos que `goto` en archivos cuyo número de líneas no conoce.

### `def` · `definicion`

- **Sintaxis:** `def` y después el nombre (por ejemplo `guardar`).
- **Para qué sirve:** saltar a la línea donde se define una función o clase.
- **Efecto:** busca desde el principio la primera línea que contenga `sub`, `def`, `function`, `class`, `func` o `fn` seguido del nombre exacto. Despliega el bloque si estaba plegado.
- **Peligros:** salta a **la primera** coincidencia; si el nombre se define varias veces (por ejemplo en dos clases) no ofrece las demás. No reconoce otros lenguajes (`proc`, `method`…).
- **Recomendaciones:** use el nombre completo; para ver todas las apariciones use la búsqueda (`Ctrl+F`, y `F3` / `F4` para avanzar o retroceder).

### `match` · `pareja` (y `Ctrl+]`)

- **Para qué sirve:** saltar al delimitador pareja de `( ) [ ] { }` que hay bajo el cursor o justo antes.
- **Efecto:** con el resaltado activo, **ignora los delimitadores dentro de cadenas y comentarios**; si no encuentra pareja con el analizador, usa el método sencillo anterior.
- **Peligros:** en un archivo con delimitadores desequilibrados puede saltar a una pareja que no es la esperada.
- **Recomendaciones:** si no salta, mire si el delimitador aparece en rojo (error de pareja).

---

## 6. Información y ayuda

### `info`

- **Efecto:** muestra en la barra la ruta completa, tamaño en bytes, permisos en octal, fecha de modificación, número de líneas, lenguaje del resaltado y si el documento tiene cambios. Para un documento que aún no existe en disco lo indica.
- **Recomendaciones:** compruebe aquí los permisos antes de guardar un script que debe ser ejecutable.

### `stats` · `estadisticas`

- **Efecto:** cuenta líneas, palabras y caracteres de todo el documento (y de la selección, si la hay). Equivale a `Ctrl+W`.
- **Recomendaciones:** los caracteres cuentan un salto de línea por línea, así que la cifra es la del archivo guardado.

### `pantalla` · `screen`

- **Efecto:** informa del modo de dibujo (Curses con UTF-8 ancho, dibujo directo o solo ASCII) y del locale.
- **Recomendaciones:** si se ven mal los acentos o los símbolos, el informe indica qué configuración se está usando; arranque con un locale UTF-8 (`LANG=es_ES.UTF-8`).

### `messages` · `mensajes`

- **Efecto:** muestra los **cinco** últimos mensajes de estado de la sesión.
- **Recomendaciones:** útil cuando un mensaje desapareció demasiado rápido.

### `help` · `ayuda` · `commands` · `comandos`

- **Efecto:** abre la pantalla de ayuda (la misma de `F1`), que incluye un resumen de todos los comandos de F5 con una línea cada uno. Se mueve con las flechas y se cierra con `Esc`.

---

## 7. Edición de líneas y texto

### `comment` · `comentar`

- **Para qué sirve:** comentar o descomentar la línea actual o las seleccionadas (`Ctrl+/`).
- **Efecto:** usa el comentario propio del lenguaje (`#`, `//`, `--`, `/* */`, `<!-- -->`…). Decide si comentar o descomentar mirando **la primera línea con texto del rango**. No comenta líneas vacías.
- **Deshacer:** sí.
- **Peligros:** en lenguajes sin comentarios (por ejemplo JSON estricto) inserta `//`, que hace inválido el archivo. Un rango que mezcla líneas comentadas y no comentadas se comenta o descomenta entero según la primera línea.
- **Recomendaciones:** confirme el lenguaje con `info` antes de comentar un bloque en archivos de extensión rara.

### `trim` · `quitar-espacios`

- **Efecto:** quita los espacios y tabuladores del final de **todas** las líneas del documento (aunque haya selección) y dice cuántas líneas cambió.
- **Deshacer:** sí.
- **Peligros:**
  - En **Markdown**, dos espacios al final de una línea son un salto de línea forzado: se pierden.
  - En archivos `diff` y `patch`, las líneas de contexto vacías (un solo espacio) quedan sin espacio y el parche puede dejar de aplicarse.
  - Cambia líneas que usted no tocó, lo que ensucia un control de versiones.
- **Recomendaciones:** actívelo solo en código propio; use `trailing on` antes para **ver** los espacios sobrantes.

### `upper` · `mayusculas` y `lower` · `minusculas`

- **Efecto:** convierte **solo la línea actual** (no la selección) a mayúsculas o minúsculas.
- **Deshacer:** sí.
- **Peligros:** estropea el código si la línea contiene nombres sensibles a mayúsculas (variables, rutas, URLs). Los caracteres especiales se transforman según Unicode.
- **Recomendaciones:** para varias líneas, haga la conversión una a una o cópielas a un archivo temporal.

### `title` · `capitalizar`

- **Efecto:** pone la primera letra de cada palabra en mayúscula y el resto en minúscula, en la línea actual o en todas las seleccionadas. Los apóstrofos no parten palabras (`don't` → `Don't`).
- **Deshacer:** sí.
- **Peligros:** las siglas y los nombres propios con mayúsculas intermedias se alteran (`NASA` → `Nasa`, `iPhone` → `Iphone`). En código cambia identificadores.
- **Recomendaciones:** úselo en títulos y listas de texto, no en código.

### `sort` · `ordenar`

- **Efecto:** ordena alfabéticamente (sin distinguir mayúsculas) las **líneas seleccionadas**. Sin selección actúa sobre una sola línea, es decir, no hace nada útil.
- **Deshacer:** sí.
- **Peligros:** el orden es por el texto completo de la línea (incluida la sangría). Mezclar bloques con sangrías distintas da un resultado inesperado.
- **Recomendaciones:** seleccione siempre el rango. Para orden inverso, numérico o sin duplicados use `sort-r`, `sort-n`, `sort-u`.

### `sort-r` · `ordenar-inverso`

- **Efecto:** orden alfabético inverso (Z-A, sin distinguir mayúsculas) de la selección o, **si no hay selección, de todo el documento**.
- **Deshacer:** sí.
- **Peligros:** sin selección reordena el archivo entero; en código eso lo rompe.

### `sort-n` · `ordenar-numerico`

- **Efecto:** ordena de menor a mayor por el **primer número** que contiene cada línea (admite negativos y decimales). Las líneas sin número cuentan como 0. En empate ordena alfabéticamente.
- **Deshacer:** sí.
- **Peligros:** solo mira el primer número: `v2.10` se interpreta como `2.10` (= 2,1) y queda antes que `v2.9`. Las fechas `2026-12-09` se leen como `2026`.
- **Recomendaciones:** para versiones o fechas conviene que el número a ordenar sea el primero de la línea.

### `sort-u` · `ordenar-unico`

- **Efecto:** ordena A-Z y **elimina las líneas duplicadas exactas** (distingue mayúsculas y espacios).
- **Deshacer:** sí.
- **Peligros:** pierde el orden original; las líneas vacías repetidas se reducen a una.

### `reverse` · `invertir`

- **Efecto:** invierte el orden de las líneas (la última pasa a ser la primera) en la selección o en todo el documento.
- **Deshacer:** sí.
- **Peligros:** sin selección da la vuelta al archivo entero.
- **Recomendaciones:** útil para registros con las entradas nuevas al final.

### `dedupe` · `sin-repetidas`

- **Efecto:** quita las líneas **iguales que la anterior** (como `uniq`): `a a b a` → `a b a`.
- **Deshacer:** sí.
- **Peligros:** no quita duplicados que no estén seguidos (para eso use `unique`).

### `unique` · `unicas`

- **Efecto:** quita **todas** las líneas repetidas dejando la primera aparición y conservando el orden.
- **Deshacer:** sí.
- **Peligros:** en código elimina líneas legítimamente repetidas (`}`, `end`, líneas vacías). Solo para listas.

### `delblank` · `quitar-vacias`

- **Efecto:** quita todas las líneas vacías o con solo espacios.
- **Deshacer:** sí.
- **Peligros:** destruye la separación entre párrafos y bloques de código. Sin selección actúa en todo el archivo.
- **Recomendaciones:** para dejar espacios decentes use `squeeze`.

### `squeeze` · `compactar`

- **Efecto:** sustituye varias líneas vacías seguidas por una sola.
- **Deshacer:** sí.
- **Recomendaciones:** ideal tras pegar texto de otras fuentes o tras `delblank` parcial.

### `dup` · `duplicar`

- **Efecto:** copia la línea actual (o las seleccionadas) justo debajo. Sin selección el cursor pasa a la copia.
- **Deshacer:** sí.
- **Peligros:** duplica también marcadores de contexto, como la línea de un `case` o un identificador único.

### `join` · `unir`

- **Efecto:** une la línea actual con la siguiente (o todas las seleccionadas) en una sola separada por un espacio. Se conserva la sangría de la primera y se quitan los espacios sobrantes de los extremos de las demás.
- **Deshacer:** sí.
- **Peligros:** si una línea termina en comentario (`# …`), lo que se une detrás **queda comentado**. En cadenas multilínea cambia el contenido.
- **Recomendaciones:** descomente o separe los comentarios antes de unir líneas de código.

### `fmt [N]` · `reformatear`

- **Sintaxis:** `fmt` (72 columnas) o `fmt 60`; N debe estar entre 20 y 400.
- **Para qué sirve:** reajustar el ancho de párrafos de texto.
- **Efecto:** sin selección actúa sobre el **párrafo actual** (hasta las líneas vacías); con selección, sobre todos sus párrafos. Rompe por palabras sin partirlas, respeta la sangría de la primera línea y conserva las líneas vacías entre párrafos.
- **Deshacer:** sí.
- **Peligros:**
  - **No lo use en código, tablas ni listas con formato**: une todas las líneas del párrafo y las vuelve a cortar.
  - La longitud se mide en caracteres (un tabulador cuenta como uno).
  - Una palabra más larga que N queda en su propia línea.
- **Recomendaciones:** ideal para texto plano, correos y Markdown de párrafos.

### `detab` · `expandir-tabs`

- **Efecto:** convierte los tabuladores en espacios según el ancho actual del tabulador (`tabwidth`). Respeta las columnas (alinea como lo haría el editor).
- **Deshacer:** sí.
- **Peligros:** **rompe los `Makefile`** (la receta exige tabulador) y otros formatos sensibles. Cambia también los tabuladores dentro de cadenas.
- **Recomendaciones:** compruebe `tabwidth` antes; si el archivo mezcla tabuladores y espacios, es el primer paso para unificarlo.

### `entab` · `tabular`

- **Efecto:** convierte cada grupo de N espacios iniciales (N = `tabwidth`) en un tabulador. Solo toca la sangría, nunca el interior de la línea. Los espacios que sobran se dejan como están.
- **Deshacer:** sí.
- **Peligros:** en lenguajes que usan sangría con espacios (Python, YAML) mezcla estilos o rompe el archivo; en Markdown cambia el significado de las listas.
- **Recomendaciones:** use solo en `Makefile`, Go y proyectos que lo exijan.

### `date` · `fecha`, `time` · `hora`, `datetime` · `fecha-hora`

- **Efecto:** insertan en el cursor la fecha (`2026-12-09`), la hora (`14:05:33`) o ambas (`2026-12-09 14:05:33`) del reloj del sistema. Si hay selección, la reemplazan.
- **Deshacer:** sí.
- **Peligros:** usan la hora **local** del equipo, sin zona horaria.
- **Recomendaciones:** para registros de cambios use `datetime`; el formato ISO ordena bien alfabéticamente.

---

## 8. Plegado y marcadores

El plegado oculta bloques de `{ ... }` para ver la estructura del archivo. **Es solo visual**: el texto plegado sigue en el archivo y se guarda.

### `fold` · `plegar`

- **Efecto:** pliega (o despliega, si ya estaba plegado) el bloque `{ }` más pequeño que contiene el cursor.
- **Peligros:** si no hay bloque, avisa. Una selección o un borrado que cruce un bloque plegado afecta también a las líneas ocultas.
- **Recomendaciones:** despliegue (`unfold`) antes de hacer cambios masivos.

### `unfold` · `desplegar`

- **Efecto:** despliega todos los bloques del documento.

### `fold-top` · `plegar-nivel-1`

- **Efecto:** pliega solo los bloques de primer nivel (los que no están dentro de otro), útil para ver la lista de funciones.

### `fold-all` · `plegar-todo`

- **Efecto:** pliega todos los bloques a la vez. En archivos grandes puede tardar y deja pocas líneas visibles.

### `mark` · `marcar` y `next-mark` · `siguiente-marca`

- **Para qué sirve:** dejar «chinchetas» en líneas a las que quiere volver.
- **Efecto:** `mark` pone o quita un marcador en la línea actual (aparece una marca en el margen). `next-mark` salta al siguiente marcador hacia abajo y, al final, vuelve al primero. Despliega el bloque si el marcador estaba oculto.
- **Peligros:** los marcadores se guardan **por número de línea**: si inserta o borra líneas por encima, quedan en el número antiguo, aunque el texto se haya movido. Se pierden al cerrar el editor o recargar la pestaña.
- **Recomendaciones:** póngalos al final, cuando ya no vaya a insertar líneas por encima.

---

## 9. Vista, pantalla e idioma

### `numbers [on|off]` · `numeros`

- **Efecto:** muestra u oculta la columna de números de línea (sin argumento alterna; también `Ctrl+N`).
- **Recomendaciones:** ocúltelos para copiar texto con el ratón sin los números.

### `tabwidth N` · `ancho-tab`

- **Sintaxis:** `tabwidth 8` (de 1 a 16).
- **Efecto:** cambia el ancho con el que se dibujan los tabuladores y se calculan las guías de sangría. **No modifica el archivo**.
- **Peligros:** afecta a `detab`, `entab` y a los márgenes de exportación. Un valor distinto al que usa el equipo hace que el código parezca alineado de otra forma.
- **Recomendaciones:** use el que corresponda al proyecto (8 en C y Makefile; 2 o 4 en muchos otros). Para fijarlo siempre use `tab_width` en la configuración.

### `wrap` · `soft-wrap`

- **Efecto:** alterna el ajuste visual de las líneas largas (se parten en pantalla, no en el archivo) y vuelve al inicio horizontal.
- **Peligros:** ninguno para el archivo. Con ajuste activo, la posición horizontal y el número de columnas de la barra se calculan sobre la línea completa.

### `guides [on|off|auto]` · `guias`

- **Efecto:** activa, desactiva o devuelve a su regla automática las guías de sangría **solo para el archivo actual**. Sin argumento muestra el estado y por qué (regla de la configuración o lista interna).
- **Recomendaciones:** desactívelas en texto corriente; actívelas en código con mucha anidación.

### `language [X]` · `idioma` · `lang`

- **Sintaxis:** `language` (abre una lista), `language en`, `language pt`, `language es`, `language auto`, `language list`, `language status`, `language reload`, `language template CÓDIGO [Nombre]`.
- **Para qué sirve:** cambiar el idioma de la interfaz: barra de ayuda, mensajes de estado, preguntas, pantalla de ayuda `F1` y panel de archivos. Incluye español, inglés y portugués; se pueden añadir más con paquetes `.lang`.
- **Efecto:** el cambio es inmediato y **se guarda** en el archivo `prefs` (`~/.config/perl-editor/prefs`, o `$XDG_CONFIG_HOME/perl-editor/prefs`), de modo que el idioma se mantiene la próxima vez. `auto` sigue el idioma del sistema (`LC_ALL`, `LC_MESSAGES` o `LANG`; si no hay paquete, inglés). Acepta el código o el nombre (`english`, `português`). En la lista, `Enter` elige, `Esc` cancela y `1`-`9` seleccionan por número.
- **Deshacer:** no hay `Ctrl+Z` para esto; vuelva a ejecutar el comando con el idioma anterior, o use `reset`.
- **Qué NO cambia:** los nombres de los comandos de `F5` (se aceptan siempre en inglés y español), las claves de la configuración, el texto de sus archivos ni los errores que genera el sistema operativo.
- **Peligros:**
  - Si no se puede escribir en `~/.config/perl-editor/`, el idioma vale solo para la sesión y el mensaje dice `solo esta sesion`.
  - Un `--lang CÓDIGO` en el lanzador **tiene prioridad** sobre lo guardado: en ese caso el idioma guardado no se aplica al arrancar.
  - Las preguntas de sí/no cambian de texto pero aceptan respuestas en cualquier idioma (`s`, `si`, `y`, `yes`, `sim`).
- **Recomendaciones:** para un idioma nuevo use `language template fr Français` (crea `lang/fr.lang` con todos los textos), traduzca a la derecha del separador `¦` y cargue con `language reload`. Lo que no esté traducido se muestra en inglés.

### `reset` · `restablecer`

- **Sintaxis:** `reset` (también `language reset`).
- **Para qué sirve:** volver a los valores de fábrica **solo de lo que el editor guarda por su cuenta** (hoy, el idioma).
- **Efecto:** muestra la advertencia *«se borrarán solo las preferencias guardadas por el editor (idioma); la configuración y lo demás no se tocan. ¿Continuar? (s/N)»*. Si se acepta, quita esas claves del archivo `prefs` (y borra el archivo si no queda nada más) y el idioma vuelve al valor de `language = ...` del archivo de configuración o, si no hay, al español. Si no hay nada guardado, lo avisa y no cambia nada.
- **Deshacer:** no. Para recuperar un idioma, elíjalo otra vez con `language`.
- **Qué NO toca:** el archivo de configuración, los temas, los interruptores de `F5` (autocierre, línea actual, palabra, espacios finales…), las sesiones, las copias de recuperación, las asociaciones de sintaxis ni los paquetes de idioma.
- **Peligros:** ninguno para los archivos que está editando; solo pierde la preferencia guardada. Si el archivo de configuración fija `language = ...`, ese valor se aplicará de nuevo al reiniciar.
- **Recomendaciones:** úselo si un idioma elegido por error le dejó la interfaz ilegible: `F5`, escriba `reset` (se entiende en cualquier idioma) y responda `s`/`y`.

### `readonly` · `solo lectura`

- **Efecto:** alterna el modo solo lectura de la pestaña: bloquea teclas y comandos que modifican el texto. La barra muestra `RO`.
- **Peligros:** no protege el archivo en disco (otro programa puede cambiarlo), solo el documento abierto.
- **Recomendaciones:** actívelo al revisar archivos importantes (registros, configuraciones del sistema).

---

## 10. Resaltado de sintaxis

El motor colorea según el lenguaje (Perl, Bash, Python, JavaScript, TypeScript, JSON, YAML, TOML, INI/configuración, HTML, XML, CSS, Markdown, C, C++, Java, Go, Rust, SQL, diff, Makefile y Dockerfile; más `plain` y `generic`).

### `syntax [X]` · `sintaxis`

- **Sintaxis:** `syntax` (estado), `syntax python`, `syntax auto`, `syntax on`, `syntax off`, `syntax list`.
- **Efecto:** fuerza el lenguaje **del archivo actual** (hasta cerrar el editor), vuelve a la detección automática, activa o desactiva todo el resaltado, o lista los lenguajes.
- **Peligros:** forzar un lenguaje equivocado colorea mal y marca falsos errores en rojo. `off` también quita las parejas coloreadas y la pareja resaltada.
- **Recomendaciones:** para que una extensión se reconozca siempre, use `syntax_assoc` en la configuración.

### `theme [X]` · `tema`

- **Sintaxis:** `theme` (muestra el actual y los disponibles), `theme light`, `theme default`, `theme mono`.
- **Efecto:** cambia la paleta: `default` para fondos oscuros, `light` para claros, `mono` sin colores (solo negrita, tenue y subrayado).
- **Recomendaciones:** si no distingue bien los colores o la terminal tiene pocos colores, `mono` es lo más legible.

### `brackets [depth|type]` · `parejas`

- **Efecto:** colorea las parejas `( ) [ ] { }` por nivel de anidamiento (`depth`) o con una paleta por tipo (`type`). Sin argumento alterna.
- **Recomendaciones:** use `type` para distinguir a primera vista paréntesis, corchetes y llaves.

### `cursorline [on|off]` · `linea-actual`

- **Efecto:** resalta con un fondo discreto la línea del cursor y el número de línea. Sin argumento alterna.

### `autopair [on|off]` · `autocierre`

- **Efecto:** al escribir `(`, `[`, `{`, `"`, `'` o `` ` `` inserta también el cierre; al escribir el cierre lo salta; `Backspace` entre una pareja vacía borra ambos y `Enter` entre `{}` abre un bloque con sangría.
- **Peligros:** al pegar texto o escribir rápido puede dejar un cierre de más. No actúa dentro de comentarios ni con selección.
- **Recomendaciones:** si trabaja con mucho texto prosa (con apóstrofos y comillas), desactívelo.

### `wordhl [on|off]` · `palabra`

- **Efecto:** subraya las demás apariciones de la palabra o variable sobre la que está el cursor, en las líneas visibles. Ignora palabras de 1 carácter y números.
- **Recomendaciones:** sirve para ver dónde se usa una variable; desactívelo si le distrae.

### `trailing [on|off]` · `espacios`

- **Efecto:** marca con un fondo rojo tenue los espacios y tabuladores del final de las líneas (excepto en la línea del cursor). Desactivado por defecto.
- **Recomendaciones:** combínelo con `trim` para limpiar un archivo conscientemente.

### `matchbrackets [on|off]` · `resaltar-pareja`

- **Efecto:** resalta el delimitador bajo el cursor y su pareja. Sin argumento alterna.

---

## 11. Portapapeles

### `system-paste` · `pegar-sistema`

- **Efecto:** lee el portapapeles del sistema (necesita `wl-paste`, `xclip` o `xsel`) y lo deja como contenido del portapapeles interno. **No pega**: después use `Ctrl+U`.
- **Peligros:** el texto del portapapeles puede venir de otra aplicación con contenido inesperado (saltos `\r\n`, caracteres de control).
- **Recomendaciones:** si falla, instale `wl-clipboard` (Wayland) o `xclip`/`xsel` (X11).

### `copy-all` · `copiar-todo`

- **Efecto:** copia **todo el documento** al portapapeles interno y, si hay un programa de portapapeles instalado, también al del sistema. Informa del número de líneas.
- **Peligros:** reemplaza lo que hubiera copiado antes.
- **Recomendaciones:** para copiar solo una parte, selecciónela y use `Ctrl+C`.

---

## 12. Exportar a otros formatos (incluido PDF)

### `export FORMATO [RUTA] [opciones]` · `exportar`

- **Sintaxis:**

```text
export pdf                         → informe.pl  →  informe.pdf (junto al original)
export html ~/web/codigo.html -n   → con números de línea
export pdf oscuro                  → PDF con fondo oscuro
export md salida/doc.md
export txt                         → solo la selección, si hay una
```

- **Formatos:** `txt`, `html`, `md` (también `markdown`), `rtf`, `ansi`, `json`, `pdf`. El comando `formats` los lista.
- **Opciones** (en cualquier orden, después del formato):

| Opción | Efecto |
|---|---|
| `-n`, `numeros` | Añade números de línea |
| `claro`, `light` | Paleta para papel blanco (por defecto) |
| `oscuro`, `dark`, `default` | Paleta del tema oscuro con fondo oscuro (solo HTML y PDF) |
| `mono` | Sin colores |

- **Ruta:** si no se indica, se usa el nombre del archivo con la extensión del formato (`.txt`, `.html`, `.md`, `.rtf`, `.ans`, `.json`, `.pdf`) en la misma carpeta; si el archivo ya tenía esa extensión se añade `.export` (`notas.export.md`); un documento sin nombre se exporta como `sin-titulo.ext`. `~` se expande.
- **Qué se exporta:** **la selección** (líneas completas) si hay una; si no, **todo el documento**. El mensaje final lo indica. Los colores son los del resaltado del lenguaje detectado.

#### Qué produce cada formato

| Formato | Contenido |
|---|---|
| `txt` | Texto plano UTF-8 (con números si se pide). Los tabuladores se conservan. |
| `html` | Página completa autónoma (sin archivos externos) con `<pre>`, colores por clase CSS y fondo según el tema. |
| `md` | Un título con el nombre del archivo y el código en un bloque con cercado y etiqueta del lenguaje (` ```perl `). Si el documento ya es Markdown, se copia tal cual. El cercado se alarga si el código contiene ` ``` `. |
| `rtf` | Documento para Word, LibreOffice y WordPad con fuente de ancho fijo y colores, siempre sobre papel blanco. Los caracteres no ASCII se escriben como Unicode. |
| `ansi` | Texto con secuencias de color ANSI, para verlo con `cat` o `less -R` en una terminal. Usa el tema actual del editor. |
| `json` | Un objeto con `file`, `language`, `line_count` y la lista `lines`. Sirve para procesar el texto con otros programas. |
| `pdf` | PDF listo para imprimir: A4, fuente Courier de 9 pt, unas 95 columnas, **colores del resaltado**, cabecera con el nombre del archivo y pie `Página X de N`, números de línea opcionales. Las líneas más largas que la página continúan en la fila siguiente. |

#### Detalles y límites del PDF

- Se genera con el propio editor, **sin programas externos**. Las fuentes (Courier, Courier-Bold, Courier-Oblique y Courier-BoldOblique) son las estándar de todos los lectores PDF; no se incrustan.
- **Solo se imprimen los caracteres de la codificación Windows-1252** (letras acentuadas, ñ, ¿, ¡, €…). Los demás (emojis, chino, cirílico, griego…) aparecen como `?`.
- No hay compresión: el archivo ocupa más que uno generado por otras herramientas, pero es válido (comprobado con `qpdf`) y se puede buscar texto en él.
- No interpreta Markdown ni HTML: exporta el **código fuente** con colores. Para un documento maquetado, abra la exportación `html` en un navegador e imprímala desde allí.

#### Seguridad al escribir el archivo

- Si el destino **ya existe**, pregunta `¿Sobrescribir? (s/N)`.
- **No exporta sobre el archivo abierto** (evita machacar el original).
- Rechaza directorios y enlaces simbólicos; avisa si la carpeta no existe.
- Escribe en un archivo temporal y lo renombra, así un fallo a mitad no deja un archivo corrupto.
- La exportación no modifica el documento ni su estado de «sin guardar».

- **Peligros:**
  - Con una selección activa **solo se exporta la selección**: compruebe el mensaje (`solo seleccion`) si esperaba el archivo entero.
  - Las exportaciones `html`, `rtf` y `pdf` contienen el texto íntegro: no las comparta si el archivo tiene contraseñas o claves.
  - En archivos de decenas de miles de líneas el PDF puede tardar unos segundos y generar muchas páginas.
- **Recomendaciones:** use `export html` para compartir por la web y `export pdf claro -n` para imprimir; en `md` y `json` no conviene usar `-n` si va a reutilizar el texto.

### `formats` · `formatos`

- **Efecto:** muestra en la barra los formatos de exportación y la sintaxis del comando.

---

## 13. Recetas y combinaciones útiles

| Objetivo | Pasos |
|---|---|
| Limpiar un archivo de texto | `trailing on` (ver) → `trim` → `squeeze` |
| Ordenar una lista sin repetidos | Seleccionar con `F8` → `sort-u` |
| Quitar duplicadas conservando el orden | Seleccionar → `unique` |
| Reajustar un párrafo | Cursor dentro del párrafo → `fmt 78` |
| Pasar un script a PDF para imprimir | `export pdf claro -n` |
| Compartir código con colores en la web | `export html -n` |
| Documentar un fragmento en Markdown | Seleccionar → `export md fragmento.md` |
| Comparar con lo que hay en disco | `info` → `reload` (con `Ctrl+Z` para volver) |
| Hacer una copia de trabajo | `save-as ~/copia/nombre.ext` |
| Revisar un archivo sin riesgo | `readonly` |
| Usar el editor en inglés o portugués | `language` (elegir en la lista) |
| Quitar el idioma guardado | `reset` |
| Añadir un idioma propio | `language template fr Français` → traducir → `language reload` |
| Poner una cabecera de registro | Cursor al principio → `datetime` |
| Unificar tabuladores | `tabwidth 4` → `detab` |

---

## 14. Errores y mensajes frecuentes

| Mensaje | Significado | Qué hacer |
|---|---|---|
| `Comando no reconocido` | El nombre no existe | Escriba `help` o revise la tabla de la sección 3 |
| `Solo lectura: comando 'X' bloqueado` | El documento está en solo lectura | Use `readonly` para desactivarlo |
| `Uso: ...` | Falta o sobra un argumento | Siga el ejemplo del mensaje |
| `Sin cambios (...)` | El comando no modificó nada | Es normal; el historial no cambia |
| `Error: no existe el archivo` | La ruta de `insert` no es válida | Compruebe la ruta y las mayúsculas |
| `Error: parece un archivo binario` | `insert` rechazó un archivo con bytes nulos | Use un archivo de texto |
| `Error: no se exporta sobre el archivo abierto` | El destino es el propio documento | Elija otra ruta |
| `Error: no existe el directorio` | La carpeta de destino no existe | Cree la carpeta antes |
| `Exportacion cancelada` | Respondió que no a sobrescribir | Elija otra ruta o responda `s` |
| `Error al crear temporal` | No se puede escribir en esa carpeta | Revise permisos y que la carpeta exista |
| `No se guarda sobre un enlace simbolico` | `save` rechazó un enlace | Guarde en la ruta real del archivo |
| `Lenguaje desconocido: X` | `syntax X` no existe | `syntax list` |
| `Tema desconocido: X` | `theme X` no existe | `theme` muestra los disponibles |
| `Formato desconocido: X` | `export X` no existe | `formats` |
| `Idioma desconocido: X` | `language X` no existe | `language list` |
| `Idioma cambiado a X (solo esta sesion: ...)` | No se pudo guardar la preferencia | Revise los permisos de `~/.config/perl-editor/` |
| `No hay preferencias guardadas que restablecer` | `reset` sin nada guardado | Es normal; no hace falta hacer nada |

---

Para el resto del editor (atajos de teclado, configuración, panel de archivos, recuperación de sesiones, resaltado de sintaxis), consulte el manual principal `README.md`.
