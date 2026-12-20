# Lastre — diseño de la UI

App de barra de menús para macOS: monitor del sistema más limpieza del «lastre» de desarrollo (simuladores, DerivedData, worktrees) y uso de la suscripción de Claude.

Referencias visuales en `docs/reference/`:
- `macgauge.png`: **la referencia principal** de estilo (popover de cristal, filas con gráfica a la derecha).
- `macpulse-1.png`, `macpulse-2.png`: fotogramas de otra app; solo se toman de ella ideas concretas (barras por núcleo, memoria apilada, top apps, cabecera). Su estilo oscuro y denso **no** es el objetivo.

## Plataforma y estructura

- macOS 14+, Swift 6, SwiftUI, Swift Charts, `@Observable`.
- Swift Package (sin `.xcodeproj`): target ejecutable `Lastre`. `scripts/bundle.sh` compila en release y empaqueta `Lastre.app` con un `Info.plist` que lleva `LSUIElement = true` (sin icono en el Dock). Sin sandbox.
- Targets: `Lastre` (app SwiftUI) y `LastreCore` (muestreadores, escáneres y cliente de Claude, sin SwiftUI, con `LastreCoreTests`). La UI solo lee modelos `@Observable`.
- **Un fichero por sección** en `Sources/Lastre/UI/Sections/` y componentes compartidos en `UI/Components/` (`MetricRow`, `SparklineChart`, `CleanupRow`, `SectionHeader`). `PopoverView` apila las secciones en el orden de abajo y no se toca al implementar una sección: así las tareas pueden ir en paralelo sin conflictos.

## Icono de la barra de menús

Símbolo `waveform.path.ecg` + % de CPU en monoespaciado (`32%`). Si el estado térmico es Serious o Critical, el símbolo pasa a naranja o rojo.

## Popover

- `MenuBarExtra` con `.menuBarExtraStyle(.window)`. Ancho fijo **360 pt**; alto según el contenido, con un máximo del 85 % de la pantalla y scroll a partir de ahí.
- Fondo `.ultraThinMaterial` (cristal, sigue el modo claro u oscuro del sistema). Esquinas del sistema.
- Márgenes laterales de 16 pt. Las secciones se separan con un `Divider` de opacidad baja, sin tarjetas ni recuadros.

### Anatomía de una fila de métrica (como en macgauge.png)

```
[icono color] Título                          ┌──────────────┐
Valor grande                                  │  gráfica     │
Subtítulo gris                                └──────────────┘
```
- Icono SF Symbol de 16 pt en el color de la sección + título `.headline`.
- Valor: `.system(size: 28, weight: .bold, design: .rounded)`, con `monospacedDigit()`.
- Subtítulo: `.subheadline`, `.secondary`.
- Gráfica a la derecha: unos 120×44 pt, los últimos 60 s, `LineMark` de 1,5 pt + `AreaMark` con degradado vertical del color de la sección (opacidad de 0,35 a 0). Sin ejes ni rejilla. Escala Y fija 0–100 en porcentajes y automática en red.

### Colores por sección

| Sección | Símbolo | Color |
|---|---|---|
| CPU | `cpu` | azul `.blue` |
| GPU | `cube` | rojo `.red` |
| Memoria | `memorychip` | morado `.purple` |
| Red | `network` | cian `.cyan` |
| Wi-Fi | `wifi` | verde `.green` |
| Almacenamiento | `internaldrive` | naranja `.orange` |
| Batería | `battery.100` (según el nivel) | verde, o rojo por debajo del 20 % |
| Temperatura | `thermometer.medium` | verde, amarillo, naranja o rojo según el estado |
| Simuladores | `iphone` | índigo `.indigo` |
| DerivedData | `hammer` | marrón `.brown` |
| Worktrees | `arrow.triangle.branch` | menta `.mint` |
| Claude | logotipo no; `sparkle` | naranja Claude `#D97757` |

### Orden de arriba abajo

1. **Cabecera**: `Lastre` en `.title3.bold` con el símbolo; debajo, en gris pequeño, `Apple M1 · 16 GB · up 3 d 4 h`. A la derecha, la pastilla de estado térmico (punto de color + texto: Nominal, Fair, Serious o Critical) y el botón de menú (`line.3.horizontal`) con Ajustes, Monitor de Actividad y Salir.
2. **CPU**: fila de métrica (valor «32 %», subtítulo «Carga 4,25 · 7,75 · 7,17»). Plegable (chevron a la derecha, como el Wi-Fi de macgauge): al abrir, barras por núcleo (rendimiento y eficiencia en dos grupos, como macpulse) y barras User/System.
3. **GPU**: fila de métrica («16 %», «Uso del dispositivo»).
4. **Memoria**: fila («69,2 / 96 GB», «Presión · Normal», con «Normal» en verde, «Aviso» en amarillo y «Crítica» en rojo). Plegable: barra apilada App, Wired y Compressed, más Swap y Cached (como macpulse).
5. **Red**: fila («↓ 129 KB/s», subtítulo «↑ 52 KB/s»). Gráfica con las dos series (bajada en cian sólido y subida en cian al 50 %).
6. **Wi-Fi**: fila compacta en una línea («Wi-Fi  −58 dBm / Bueno», gráfica y chevron). Al abrir: SSID, canal, ruido y velocidad de transmisión.
7. **Almacenamiento**: título a la izquierda y «608 GB libres» en negrita a la derecha; barra de progreso naranja de 8 pt con esquinas redondeadas; debajo, «1387 GB usados» a la izquierda y «1995 GB en total» a la derecha, en gris.
8. **Batería y temperatura**, en una línea: icono de batería + «100 %» + «Enchufado» en gris a la izquierda; termómetro + estado a la derecha.
9. **Top apps** (plegada por defecto): un selector segmentado (CPU | Memoria) y las 5 primeras con su icono, nombre y valor a la derecha.
10. **Energía y temperaturas** (plegada por defecto, idea de macpulse): media y máximo de chip y GPU, ventiladores si los hay, vatios por componente si se pueden leer. Lo que no se pueda leer no se muestra.
11. **Desarrollo** (ver abajo).
12. **Claude** (ver abajo).
13. **Pie**: «↗ Monitor de Actividad» a la izquierda y «Salir» a la derecha, `.secondary` y botones sin borde.

### Bloque Desarrollo

Encabezado de bloque: «DESARROLLO» en `.caption.weight(.semibold)`, `.secondary`, con el total recuperable a la derecha («23,4 GB recuperables») y un botón de refresco (`arrow.clockwise`; gira mientras se calcula).

Tres filas plegables con el mismo formato:

```
[icono] Simuladores                    12,3 GB  ›
        4,1 GB se pueden liberar sin riesgo
```
- Cerrada: tamaño total a la derecha y, debajo, lo que se puede liberar sin riesgo (las categorías marcadas por defecto en el script, ver abajo). Si nada se puede liberar: «Nada que limpiar» en gris.
- Mientras se calcula: `ProgressView` pequeño y «Calculando…»; se muestran los últimos valores en caché con opacidad reducida.
- Abierta: lista agrupada por categoría. Cabecera de categoría: nombre, total y un botón «Limpiar» (o «Limpiar seleccionados»). Cada elemento: casilla, nombre, detalle en gris (runtime, ruta, rama…) y tamaño alineado a la derecha. Las categorías seguras salen marcadas; las arriesgadas, desmarcadas y con un texto en gris que explique el coste (por ejemplo «El siguiente build será completo»).
- Elementos bloqueados (simulador arrancado, worktree con cambios, Xcode abierto): sin casilla, con un candado y el motivo en gris.

**Confirmación al borrar**: siempre un `.confirmationDialog` (o `NSAlert`) con el título «¿Borrar N elementos (X GB)?», la lista de lo que se borra (hasta 8 nombres y «y N más») y los botones «Borrar» (rol `.destructive`) y «Cancelar». Durante el borrado, la fila muestra el progreso; al acabar, un aviso breve en línea: «Liberados 4,1 GB».

Categorías, a partir de `~/kDrive/System/Tools/dev-disk-cleanup/dev-disk-cleanup.sh` (leerlo: es la fuente de verdad de rutas y comandos):

- **Simuladores**: datos de apps reinstaladas ✓, logs ✓, simuladores de previews de SwiftUI ✓, simuladores sin runtime ✓, borrar el contenido de los grandes ✗, runtimes antiguos ✗.
- **DerivedData**: huérfanas ✓, cachés compartidas ✓, vivas ✗ (mostrando «Último uso hace N días», según la fecha de modificación más reciente).
- **Worktrees**: fusionadas y limpias ✓, sin fusionar o con cambios ✗ (las que tienen cambios, bloqueadas). Detalle: `repo · rama · hace N días`.

✓ = marcada por defecto, ✗ = desmarcada.

### Bloque Claude

Encabezado «CLAUDE». Dos barras:

```
Sesión (5 h)     ████████░░░░  64 %   se reinicia en 1 h 20 min
Semana           ███░░░░░░░░░  23 %   se reinicia el lun. 09:00
```
Barra de 6 pt en color Claude, que pasa a amarillo por encima del 75 % y a rojo por encima del 90 %. Si no hay datos: «Sin datos de uso» y un enlace a Ajustes.

## Comportamiento

- Muestreo de métricas cada 1 s solo con el popover abierto; con él cerrado, solo la CPU para el icono (cada 2 s).
- Tamaños del bloque Desarrollo en segundo plano: al abrir el popover si la caché tiene más de 10 min, y con el botón de refresco. La caché se guarda en disco (`~/Library/Caches/Lastre`).
- Formatos: `ByteCountFormatter` (bytes en decimal, como Finder), números con la configuración regional del sistema.
- Animaciones: solo la de plegar y desplegar (`.snappy`) y la transición de los números (`.contentTransition(.numericText())`).

## Textos

UI en español (strings en un catálogo `Localizable.xcstrings`, con el español como idioma base). Tono corto y sin signos de exclamación.
