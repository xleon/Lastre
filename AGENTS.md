# Lastre — instrucciones para agentes

App de barra de menús para macOS (SwiftUI): monitor del sistema, limpieza de simuladores, DerivedData y worktrees, y uso de la suscripción de Claude.

- **Lee `docs/DESIGN.md` antes de tocar la UI.** Es la especificación: plataforma, estructura, orden de las secciones, colores, tipografía, textos y comportamiento. Las imágenes de `docs/reference/` son la referencia visual (`macgauge.png` es la principal).
- Las tareas están en nudo (`nudo ls --json` desde esta carpeta). Cada una dice qué datos leer y de dónde; el aspecto sale de `docs/DESIGN.md`.
- Rutas y comandos de limpieza: `~/kDrive/System/Tools/dev-disk-cleanup/dev-disk-cleanup.sh` es la fuente de verdad. Léelo, no lo modifiques.
- Compilar: `swift build`; app empaquetada: `scripts/bundle.sh` → `build/Lastre.app`.
- Todo borrado pasa por un diálogo de confirmación. Nunca borres simuladores arrancados, worktrees con cambios sin commitear ni nada fuera de las rutas del script y de `~/Projects`. Worktrees: solo con `git worktree remove`.
- Los tipos que leen métricas o escanean disco no dependen de SwiftUI y llevan tests (`swift test`).
- UI en español; código, commits y PRs en inglés.
